// The offline store (Shared/LBLocalStore.h) checked against a server:
// devices, each a store of its own in a temporary directory, syncing with
// the server at the root given, signed in as their users (LB_TOKENS; an
// expense kind of a user's seeded: Tests/sync-check.sh), so that what
// they send is kept to the permissions. Anna's phone and her tablet, then
// Ben's phone. An XCTest suite (Tests/LBTestCase.h), each test from
// devices and a vehicle of its own.
//
//   Tests/sync-check.sh build/logbook-server xcrun xctest -XCTest LBSyncTests build/LogbookTests.xctest
//
// - the reference data comes down (the units, the kinds of cost the
//   model's, the service kinds among them); a vehicle made on one device
//   reaches the other;
// - a fill-up saved with sync off waits, and goes once it is on;
// - a service with an item of a schedule's task closes its reminder as it
//   is saved, the next made, named by it: the other device has the same
//   reminders, of the same ids, as the server settled them;
// - a record changed on both devices: the server's version stands, the
//   other side's kept as a pending conflict, and each way of settling it:
//   keep theirs, keep mine (written back, and synced), edited by hand;
// - a receipt's photo (the fixture receipt-photo.jpg): its Attachment synced
//   with its content, through the server to the other device;
// - a change a rule refuses is not saved, each rule said;
// - shared: Ben sees no vehicle of Anna's until she shares it with him;
//   then he has it and its records, adds a fill-up of it, entered by him;
//   a change of his to her record the server refuses, kept as an issue.

#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#import "LBTestCase.h"
#import "LogbookValidation.h"
#import "LBLocalStore.h"
#import "LBProcedures.h"
#import "LBVehicleSummary.h"
#import "LBDisplay.h"
#import "Vehicle+CoreDataClass.h"
#import "FillUp+CoreDataClass.h"
#import "MeterReading+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "CostKind+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "VolumeUnit+CoreDataClass.h"
#import "Attachment+CoreDataClass.h"
#import "VehicleDriver+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "LBStockProcedures.h"



static NSURL *LBRoot, *LBModelURL;

/* LB_DEBUG: what a device sends, said. */
@interface LBLoggingTransport : NSObject <ODataTransport>
@property (nonatomic, copy) NSString *who;
@end

@implementation LBLoggingTransport
- (void)startExchange:(ODataExchange *)exchange {
    NSString *body = exchange.request.HTTPBody ? [[NSString alloc] initWithData:exchange.request.HTTPBody encoding:NSUTF8StringEncoding] : @"";
    if (![exchange.request.HTTPMethod isEqual:@"GET"]) printf("debug %s: %s %s %s\n", self.who.UTF8String, exchange.request.HTTPMethod.UTF8String,
                                                          exchange.request.URL.absoluteString.UTF8String, body.UTF8String);
    [ODataDefaultTransport() startExchange:exchange];
}
@end

/* Secrets kept nowhere: a check's sign-in keeps none. */
@interface LBNoSecrets : NSObject <ODataSecretStoring>
@end

@implementation LBNoSecrets
- (NSDictionary<NSString *, id> *)secretsForAccount:(NSString *)account { return nil; }
- (BOOL)setSecrets:(NSDictionary<NSString *, id> *)secrets forAccount:(NSString *)account { return YES; }
@end

/* Signed in as a user already: the access token the issuer gave them
   (sync-check.sh), sent with every request, as a sign-in's tokens are. */
@interface LBTokenSignIn : ODataSignIn
@property (nonatomic, copy) NSString *signedInEmail;
@property (nonatomic, copy) NSString *token;
@end

@implementation LBTokenSignIn

+ (instancetype)signInAs:(NSString *)email token:(NSString *)token {
    LBTokenSignIn *signIn = [[self alloc] initWithServiceRoot:LBRoot secrets:[[LBNoSecrets alloc] init]];
    signIn.signedInEmail = email;
    signIn.token = token;
    return signIn;
}

- (BOOL)isSignedIn { return YES; }
- (NSString *)userName { return _signedInEmail; }
- (NSString *)email { return _signedInEmail; }

- (ODataConfiguration *)configuration {
    ODataConfiguration *c = [[ODataConfiguration alloc] initWithURL:LBRoot options:nil];
    c.accessToken = _token;
    return c;
}

@end

/* The users' access tokens, when the server asks who is asking
   (LB_TOKENS: the issuer's file, sync-check.sh). */
static NSDictionary<NSString *, NSString *> *LBTokens(void) {
    const char *path = getenv("LB_TOKENS");
    NSData *data = path ? [NSData dataWithContentsOfFile:@(path)] : nil;
    NSDictionary *read = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return [read isKindOfClass:[NSDictionary class]] ? read[@"tokens"] : nil;
}

static LBLocalStore *LBDevice(NSString *email) {
    NSURL *directory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                                                   [NSString stringWithFormat:@"lb-sync-%@", [NSProcessInfo processInfo].globallyUniqueString]]
                                  isDirectory:YES];
    NSError *error = nil;
    LBLocalStore *store = [[LBLocalStore alloc] initWithDirectory:directory modelURL:LBModelURL error:&error];
    if (!store) {
        [NSException raise:NSInternalInconsistencyException format:@"no store of %@'s: %@", email, error.localizedDescription];
    }
    store.email = email;
    NSString *token = LBTokens()[email];
    if (token) store.signIn = [LBTokenSignIn signInAs:email token:token];
    store.serviceRoot = LBRoot;
    if (getenv("LB_DEBUG")) {
        LBLoggingTransport *logging = [[LBLoggingTransport alloc] init];
        logging.who = email;
        store.engine.remotes.firstObject.transport = logging;
    }
    return store;
}

static BOOL LBSync(LBLocalStore *store, NSString *what) {
    NSError *error = nil;
    BOOL ok = [store syncAndWait:&error];
    LBCheck(what, ok, error.localizedDescription);
    return ok;
}

/* A sync the store began of itself (some seconds after a save) let end,
   before sync is turned off: one running then still sends what is saved
   meanwhile. */
static void LBSyncEnded(LBLocalStore *store) {
    for (int i = 0; i < 300 && store.isSyncing; i++) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
}

static BOOL LBSave(LBLocalStore *store, NSString *what) {
    NSError *error = nil;
    BOOL ok = [store save:&error];
    LBCheck(what, ok, [[LBLocalStore sentencesOfError:error] componentsJoinedByString:@"; "]);
    return ok;
}

static id LBInsert(Class cls, LBLocalStore *store) {
    return [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass(cls) inManagedObjectContext:store.context];
}

static id LBFetch(Class cls, SEL key, id value, LBLocalStore *store) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(key), value];
    return [[store.context executeFetchRequest:fetch error:NULL] firstObject];
}

/* What the server refused, said: each change and why. */
static NSString *LBIssues(LBLocalStore *store) {
    NSMutableArray *said = [NSMutableArray array];
    for (ODataSyncIssue *issue in store.issues) {
        [said addObject:[NSString stringWithFormat:@"%@ %@ op %ld %@: %ld %@", issue.entityName, issue.key, (long)issue.operation,
                                                   issue.properties ?: @"(all)", (long)issue.status, issue.message]];
    }
    return [said componentsJoinedByString:@"; "];
}

static NSDecimalNumber *LBNumber(NSString *text) {
    return [NSDecimalNumber decimalNumberWithString:text];
}

/* A fill-up of the vehicle, now, as the phone's form makes one. */
static FillUp *LBFillUp(LBLocalStore *store, Vehicle *vehicle, NSString *km) {
    FillUp *fillUp = LBInsert([FillUp class], store);
    fillUp.vehicle = vehicle;
    fillUp.enteredBy = store.user;
    fillUp.driver = store.user;
    fillUp.timestamp = LBNow();
    fillUp.mileageQuantity = LBNumber(km);
    fillUp.mileageDistanceUnit = LBFetch([DistanceUnit class], @selector(code), @"km", store);
    fillUp.volumeQuantity = LBNumber(@"40.5");
    fillUp.volumeVolumeUnit = LBFetch([VolumeUnit class], @selector(code), @"L", store);
    fillUp.totalAmount = LBNumber(@"68.40");
    fillUp.totalCurrency = @"EUR";
    fillUp.filledTheTank = YES;
    fillUp.fuel = vehicle.fuel;
    fillUp.station = @"Shell";
    return fillUp;
}

/* The same object on the other device, read afresh. */
static id LBThere(LBLocalStore *store, Class cls, NSUUID *uuid) {
    id object = LBFetch(cls, @selector(id), uuid, store);
    if (object) [store.context refreshObject:object mergeChanges:NO];
    return object;
}

/* What the server has at the path, as the user reads it (their token):
   read afresh, as GNUstep's plain read keeps an http answer in a cache. */
static NSData *LBServerRead(NSString *path, NSString *email) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:path relativeToURL:LBRoot]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    NSString *token = LBTokens()[email];
    if (token) [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    __block NSData *read = nil;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        read = data;
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    return read;
}

/* A field of a fill-up changed on both devices, the tablet's synced first: Anna's
   sync takes the tablet's, and keeps hers as a pending conflict. */
static LBPendingConflict *LBConflict(LBLocalStore *anna, LBLocalStore *tablet, NSUUID *fillUpID, SEL field, NSString *hers,
                                     NSString *his) {
    FillUp *there = LBThere(tablet, [FillUp class], fillUpID);
    [there setValue:his forKey:NSStringFromSelector(field)];
    LBSave(tablet, @"the tablet's change saved");
    if (getenv("LB_DEBUG")) {
        for (ODataSyncChange *change in tablet.engine.pendingChanges)
            printf("debug: the tablet waits %s %ld %s; versions %s\n", change.entityName.UTF8String, (long)change.operation,
                   change.properties.description.UTF8String, [[there valueForKey:@"syncVersions"] description].UTF8String);
    }
    LBSync(tablet, @"and synced");
    LBCheck(@"the tablet's went", [tablet pendingCount] == 0 && !tablet.issues.count, LBIssues(tablet));
    NSData *row = LBServerRead([NSString stringWithFormat:@"Records(%@)", fillUpID.UUIDString], @"anna@example.org");
    NSDictionary *json = row ? [NSJSONSerialization JSONObjectWithData:row options:0 error:NULL] : nil;
    NSString *wire = [NSStringFromSelector(field) capitalizedString];
    LBCheck(@"the server has the tablet's", [json[wire] isEqual:his], json);
    anna.syncEnabled = NO;
    FillUp *here = LBThere(anna, [FillUp class], fillUpID);
    [here setValue:hers forKey:NSStringFromSelector(field)];
    LBSave(anna, @"Anna's saved, offline");
    anna.syncEnabled = YES;
    LBSync(anna, @"Anna syncs");
    here = LBThere(anna, [FillUp class], fillUpID);
    NSString *now = [here valueForKey:NSStringFromSelector(field)];
    LBCheck(@"the server's version stands", [now isEqualToString:his], now);
    NSArray<LBPendingConflict *> *pending = [anna pendingConflicts];
    LBPendingConflict *conflict = pending.firstObject;
    LBCheck(@"Anna's kept as a pending conflict, of the fill-up and the field",
            pending.count == 1 && [conflict.objectEntityName isEqualToString:NSStringFromClass([FillUp class])]
                && [conflict.properties isEqualToArray:@[ NSStringFromSelector(field) ]]
                && [conflict.mine[NSStringFromSelector(field)] isEqual:hers] && [conflict.theirs[NSStringFromSelector(field)] isEqual:his]
                && [anna objectOfConflict:conflict] == here,
            pending.count ? [NSString stringWithFormat:@"%@ %@ mine %@ theirs %@", conflict.objectEntityName, conflict.properties, conflict.mine,
                                                       conflict.theirs]
                          : @"none");
    return conflict;
}

/* Each test from devices of its own, against the server Tests/sync-check.sh
   started (LB_SERVICE_ROOT): Anna's phone and her tablet, a Golf of hers
   made on the phone and a fill-up of it, both synced to the tablet. Its
   ids are new, so what another test makes is never this one's. */
@interface LBSyncTests : LBTestCase
@end

@implementation LBSyncTests {
    LBLocalStore *_anna, *_tablet;
    Vehicle *_golf, *_golfThere;
    FillUp *_fillUp;
}

- (void)setUp {
    [super setUp];
    LBRoot = [LBTestCase serviceRoot];
    LBModelURL = [LBTestCase modelURL];
    if (!LBRoot) [NSException raise:NSInternalInconsistencyException format:@"no server to sync with (LB_SERVICE_ROOT): Tests/sync-check.sh starts one"];
    _anna = LBDevice(@"anna@example.org");
    _tablet = LBDevice(@"anna@example.org");
    LBSync(_anna, @"Anna's device syncs");
    _golf = LBMakeAsset([Vehicle class], _anna.user, @"Volkswagen", @"Golf VII", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    _golf.vehicleName = @"Golf";
    _golf.manufactureYear = 2016;
    _golf.fuel = @"Petrol";
    LBSave(_anna, @"a vehicle saved");
    _fillUp = LBFillUp(_anna, _golf, @"148000");
    LBSave(_anna, @"a fill-up saved");
    LBSync(_anna, @"and synced");
    LBCheck(@"nothing waits", [_anna pendingCount] == 0, @([_anna pendingCount]));
    LBSync(_tablet, @"her tablet syncs");
    _golfThere = LBThere(_tablet, [Vehicle class], _golf.id);
    LBCheck(@"the tablet has the vehicle, Anna's", [_golfThere.owner.email isEqualToString:@"anna@example.org"], _golfThere.owner.email);
    FillUp *fillUpThere = LBThere(_tablet, [FillUp class], _fillUp.id);
    LBCheck(@"the tablet has the fill-up, its reading in its unit", fillUpThere && [fillUpThere.mileageDistanceUnit.code isEqualToString:@"km"],
            [NSString stringWithFormat:@"%@ %@", fillUpThere.mileageQuantity, fillUpThere.mileageDistanceUnit.code]);
}

- (void)tearDown {
    _anna = _tablet = nil;
    _golf = _golfThere = nil;
    _fillUp = nil;
    [super tearDown];
}

/* The reference data comes down: the units, the model's kinds of cost,
   the kinds of service among them. */
- (void)testReferenceData {
    LBCheck(@"the units came down", LBFetch([DistanceUnit class], @selector(code), @"km", _anna) != nil, nil);
    NSFetchRequest *kinds = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([CostKind class])];
    NSArray *names = [[_anna.context executeFetchRequest:kinds error:NULL] valueForKey:NSStringFromSelector(@selector(name))];
    BOOL allKinds = YES;
    for (NSString *name in @[ @"Fuel", @"Maintenance", @"Repair", @"Tyres", @"Documents" ]) allKinds = allKinds && [names containsObject:name];
    LBCheck(@"and the model's kinds of cost", allKinds, names);
    NSArray *serviceKinds = [[CostKind lbServiceKindsInContext:_anna.context] valueForKey:NSStringFromSelector(@selector(name))];
    LBCheck(@"the kinds of service, as the model's rule finds them", [serviceKinds isEqualToArray:(@[ @"Maintenance", @"Repair" ])],
            serviceKinds);
}

/* A fill-up saved with sync off waits, and goes once it is on. */
- (void)testOffline {
    LBSyncEnded(_anna);
    _anna.syncEnabled = NO;
    FillUp *fillUp = LBFillUp(_anna, _golf, @"148100");
    LBSave(_anna, @"a fill-up saved, sync off");
    LBCheck(@"it waits", [_anna pendingCount] > 0 && [_anna.status hasPrefix:@"Sync is off"], _anna.status);
    _anna.syncEnabled = YES;
    LBSync(_anna, @"sync on");
    LBCheck(@"it went", [_anna pendingCount] == 0, @([_anna pendingCount]));
    LBSync(_tablet, @"the tablet syncs");
    LBCheck(@"the tablet has the fill-up", LBThere(_tablet, [FillUp class], fillUp.id) != nil, nil);
}

/* More fill-ups than a page holds (the sync reads 100 at a time): the
   tablet's delta and a new device's first read each come in pages, every
   page after the first read after the last key sent. */
- (void)testMoreThanAPage {
    LBSyncEnded(_anna);
    _anna.syncEnabled = NO;
    NSMutableArray<FillUp *> *saved = [NSMutableArray arrayWithObject:_fillUp];
    for (int i = 1; i <= 230; i++) {
        [saved addObject:LBFillUp(_anna, _golf, [NSString stringWithFormat:@"%d", 148000 + i * 10])];
    }
    LBSave(_anna, @"230 fill-ups saved, sync off");
    NSArray<NSUUID *> *ids = [saved valueForKey:@"id"];
    _anna.syncEnabled = YES;
    LBSync(_anna, @"and synced");
    LBCheck(@"they went", [_anna pendingCount] == 0 && !_anna.issues.count, LBIssues(_anna));
    NSFetchRequest *fillUps = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([FillUp class])];
    fillUps.predicate = [NSPredicate predicateWithFormat:@"vehicle.id == %@", _golf.id];
    LBSync(_tablet, @"the tablet's delta, in pages");
    NSArray *there = [[_tablet.context executeFetchRequest:fillUps error:NULL] valueForKey:@"id"];
    LBCheck(@"the tablet has every fill-up", [[NSSet setWithArray:there] isEqualToSet:[NSSet setWithArray:ids]], @(there.count));
    LBLocalStore *phone = LBDevice(@"anna@example.org");
    LBSync(phone, @"a new device's first read, in pages");
    NSArray *read = [[phone.context executeFetchRequest:fillUps error:NULL] valueForKey:@"id"];
    LBCheck(@"it has every fill-up", [[NSSet setWithArray:read] isEqualToSet:[NSSet setWithArray:ids]], @(read.count));
}

/* A reading the other way, as another device enters one: its unit comes
   down with it, a vehicle metered in miles read in km. */
- (void)testReadingFromTheOtherDevice {
    _golf.meterUnit = LBFetch([DistanceUnit class], @selector(code), @"mi", _anna);
    LBSave(_anna, @"the vehicle metered in miles");
    LBSync(_anna, @"and synced");
    LBSync(_tablet, @"the tablet syncs");
    MeterReading *read = LBInsert([MeterReading class], _tablet);
    read.vehicle = _golfThere;
    read.enteredBy = _tablet.user;
    read.driver = _tablet.user;
    read.timestamp = [NSDate date];
    read.mileageQuantity = LBNumber(@"148500");
    read.mileageDistanceUnit = LBFetch([DistanceUnit class], @selector(code), @"km", _tablet);
    LBSave(_tablet, @"a meter reading saved on the tablet");
    LBSync(_tablet, @"and synced");
    LBSync(_anna, @"Anna's phone syncs");
    MeterReading *readHere = LBThere(_anna, [MeterReading class], read.id);
    LBCheck(@"the phone has the reading, in km", readHere && [readHere.mileageQuantity isEqual:LBNumber(@"148500")]
                && [readHere.mileageDistanceUnit.code isEqualToString:@"km"],
            [NSString stringWithFormat:@"%@ %@ %@", readHere, readHere.mileageQuantity, readHere.mileageDistanceUnit.code]);
    /* Changed there, not its unit: the change comes down, the unit kept. */
    read.note = @"Read at the garage";
    LBSave(_tablet, @"its note changed on the tablet");
    LBSync(_tablet, @"and synced");
    LBSync(_anna, @"Anna's phone syncs");
    readHere = LBThere(_anna, [MeterReading class], read.id);
    LBCheck(@"the phone has the change, the reading still in km", [readHere.note isEqualToString:@"Read at the garage"]
                && [readHere.mileageDistanceUnit.code isEqualToString:@"km"],
            [NSString stringWithFormat:@"%@ %@ %@", readHere.note, readHere.mileageQuantity, readHere.mileageDistanceUnit.code]);
}

/* A schedule's reminder closed by a service, here and there alike: the
   next made, named by it; the other device has the same reminders, of the
   same ids, as the server settled them. */
- (void)testReminderClosedByAService {
    NSError *error = nil;
    Schedule *oil = LBInsert([Schedule class], _anna);
    oil.vehicle = _golf;
    oil.enteredBy = _anna.user;
    oil.task = @"Oil change";
    oil.intervalQuantity = LBNumber(@"15000");
    oil.intervalDistanceUnit = LBFetch([DistanceUnit class], @selector(code), @"km", _anna);
    oil.duration = 12;
    oil.id = [NSUUID UUID];
    Reminder *first = [oil lb_startFrom:nil mileage:nil unit:nil by:_anna.user at:LBNow() error:&error];
    LBCheck(@"a schedule started", first != nil, error.localizedDescription);
    LBSave(_anna, @"saved");
    LBSync(_anna, @"synced");
    Service *service = LBInsert([Service class], _anna);
    service.vehicle = _golf;
    service.enteredBy = _anna.user;
    service.driver = _anna.user;
    service.timestamp = [LBNow() dateByAddingTimeInterval:60];
    service.mileageQuantity = LBNumber(@"148500");
    service.mileageDistanceUnit = LBFetch([DistanceUnit class], @selector(code), @"km", _anna);
    service.garage = @"Garage Müller";
    service.maintenanceType = [MaintenanceType lb_named:LBPreventivePredetermined inContext:_anna.context];
    service.workState = LBWorkDone;
    service.currency = @"EUR";
    ServiceItem *item = LBInsert([ServiceItem class], _anna);
    item.service = service;
    item.task = @"Oil change";
    item.costAmount = LBNumber(@"89.90");
    item.costCurrency = @"EUR";
    LBSave(_anna, @"a service of an oil change saved");
    LBCheck(@"the reminder closed by it, here", first.event == service && first.doneAt != nil, first.doneAt);
    NSUUID *nextID = LBNamedUUID([@"next of " stringByAppendingString:first.id.UUIDString.lowercaseString]);
    LBCheck(@"the next made, named by it", first.lb_nextReminder && [first.lb_nextReminder.id isEqual:nextID],
            first.lb_nextReminder.id);
    LBSync(_anna, @"synced");
    LBCheck(@"nothing waits, nothing refused", [_anna pendingCount] == 0 && _anna.issues.count == 0,
            [NSString stringWithFormat:@"%lu waiting, refused: %@", (unsigned long)[_anna pendingCount], LBIssues(_anna)]);
    LBCheck(@"no conflict of what the server settled alike", [_anna pendingConflicts].count == 0,
            [[_anna pendingConflicts] valueForKey:NSStringFromSelector(@selector(properties))]);
    LBSync(_tablet, @"the tablet syncs");
    Reminder *firstThere = LBThere(_tablet, [Reminder class], first.id);
    LBCheck(@"the tablet has the reminder done by the service", [firstThere.event.id isEqual:service.id] && firstThere.doneAt,
            firstThere.event.id);
    Reminder *nextThere = LBThere(_tablet, [Reminder class], nextID);
    LBCheck(@"and the same next, open", nextThere && nextThere.lb_isOpen && [nextThere.schedule.id isEqual:oil.id], nextThere);
    NSUInteger reminders = 0;
    for (Record *record in _golfThere.records) reminders += [record isKindOfClass:[Reminder class]] ? 1 : 0;
    LBCheck(@"and no other", reminders == 2, @(reminders));
    LBVehicleSummary *summary = [[LBVehicleSummary alloc] initWithVehicle:_golf];
    LBCheck(@"the summary's next due is the next", [[summary nextDue] hasPrefix:@"Oil change: "], [summary nextDue]);
    LBCheck(@"its timeline has the service and the fill-up", [[summary months].firstObject.records count] == 2,
            [summary months].firstObject.records);
}

/* A record changed on both devices: the server's version stands, the
   other side's kept as a pending conflict, and each way of settling it. */
- (void)testConflicts {
    NSError *error = nil;
    NSUUID *fillUp = _fillUp.id;
    LBPendingConflict *conflict = LBConflict(_anna, _tablet, fillUp, @selector(note), @"Anna's note", @"the tablet's note");
    [_anna keepTheirs:conflict];
    LBCheck(@"keep theirs: settled, theirs kept", [_anna pendingConflicts].count == 0
                && [((FillUp *)LBThere(_anna, [FillUp class], fillUp)).note isEqualToString:@"the tablet's note"], nil);

    conflict = LBConflict(_anna, _tablet, fillUp, @selector(station), @"Aral", @"Esso");
    BOOL kept = [_anna keepMine:conflict error:&error];
    LBCheck(@"keep mine: written back", kept && [_anna pendingConflicts].count == 0
                && [((FillUp *)LBThere(_anna, [FillUp class], fillUp)).station isEqualToString:@"Aral"], error);
    LBSync(_anna, @"synced");
    LBSync(_tablet, @"the tablet syncs");
    LBCheck(@"the tablet has Anna's", [((FillUp *)LBThere(_tablet, [FillUp class], fillUp)).station isEqualToString:@"Aral"],
            ((FillUp *)LBThere(_tablet, [FillUp class], fillUp)).station);

    conflict = LBConflict(_anna, _tablet, fillUp, @selector(note), @"Tyres checked", @"Washed");
    FillUp *here = (FillUp *)[_anna objectOfConflict:conflict];
    here.note = @"Washed, tyres checked";
    LBSave(_anna, @"edited by hand, saved");
    [_anna settleConflict:conflict];
    LBSync(_anna, @"synced");
    LBSync(_tablet, @"the tablet syncs");
    LBCheck(@"settled by hand: the tablet has it", [_anna pendingConflicts].count == 0
                && [((FillUp *)LBThere(_tablet, [FillUp class], fillUp)).note isEqualToString:@"Washed, tyres checked"],
            ((FillUp *)LBThere(_tablet, [FillUp class], fillUp)).note);
}

/* A receipt's photo (the fixture receipt-photo.jpg): its Attachment synced
   with its content, through the server to the other device. */
- (void)testReceiptPhoto {
    NSData *jpeg = [NSData dataWithContentsOfFile:[LBTestCase fixture:@"receipt-photo.jpg"]];
    LBCheck(@"a photo of a receipt", jpeg.length > 0, nil);
    if (!jpeg.length) return;
    Attachment *receipt = [_fillUp lb_attach:jpeg named:nil];
    LBSave(_anna, @"a receipt attached");
    LBSync(_anna, @"synced");
    LBCheck(@"it went", [_anna pendingCount] == 0 && _anna.issues.count == 0, LBIssues(_anna));
    LBSync(_tablet, @"the tablet syncs");
    Attachment *receiptThere = LBThere(_tablet, [Attachment class], receipt.id);
    LBCheck(@"the tablet has the attachment, of the fill-up", [receiptThere.record.id isEqual:_fillUp.id]
                && [receiptThere.fileName isEqualToString:receipt.fileName], receiptThere);
    LBCheck(@"and the photo, byte for byte", [receiptThere.content isEqualToData:jpeg],
            [NSString stringWithFormat:@"%lu bytes of %lu", (unsigned long)receiptThere.content.length, (unsigned long)jpeg.length]);
}

/* A change a rule refuses is not saved, each rule said. */
- (void)testRuleRefuses {
    NSError *error = nil;
    FillUp *half = LBFillUp(_anna, _golf, @"149000");
    half.volumeVolumeUnit = nil;
    BOOL saved = [_anna save:&error];
    NSArray *sentences = [LBLocalStore sentencesOfError:error];
    LBCheck(@"a fill-up of a volume without its unit is refused, the rule said", !saved && sentences.count > 0, sentences);
    [_anna.context rollback];
}

/* Shared: Ben sees no vehicle of Anna's until she shares it with him; then
   he has it and its records, adds a fill-up of it, entered by him; a
   change of his to her record the server refuses, kept as an issue. */
- (void)testShared {
    LBLocalStore *ben = LBDevice(@"ben@example.org");
    LBSync(ben, @"Ben's phone syncs");
    LBCheck(@"he has no vehicle of Anna's: not shared", LBThere(ben, [Vehicle class], _golf.id) == nil, nil);
    User *benUser = LBFetch([User class], @selector(email), @"ben@example.org", _anna);
    if (!benUser) {
        benUser = (User *)[NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([User class]) inManagedObjectContext:_anna.context];
        benUser.email = @"ben@example.org";
    }
    VehicleDriver *sharing = LBInsert([VehicleDriver class], _anna);
    sharing.vehicle = _golf;
    sharing.user = benUser;
    LBSave(_anna, @"Anna shares the Golf with Ben");
    LBSync(_anna, @"synced");
    LBCheck(@"it went", [_anna pendingCount] == 0 && _anna.issues.count == 0, LBIssues(_anna));
    LBSync(ben, @"Ben's phone syncs");
    Vehicle *shared = LBThere(ben, [Vehicle class], _golf.id);
    LBCheck(@"he has the Golf now, and its fill-up", shared && LBThere(ben, [FillUp class], _fillUp.id), nil);
    FillUp *his = LBFillUp(ben, shared, @"149500");
    LBSave(ben, @"he adds a fill-up of it");
    LBSync(ben, @"synced");
    LBCheck(@"it went: whoever drives a vehicle adds records to it", [ben pendingCount] == 0 && ben.issues.count == 0, LBIssues(ben));
    LBSync(_anna, @"Anna syncs");
    FillUp *hisThere = LBThere(_anna, [FillUp class], his.id);
    LBCheck(@"Anna has it, entered by Ben", [hisThere.enteredBy.email isEqualToString:@"ben@example.org"], hisThere.enteredBy.email);
    FillUp *hers = LBThere(ben, [FillUp class], _fillUp.id);
    hers.note = @"Ben's note";
    LBSave(ben, @"he changes Anna's fill-up");
    [ben syncAndWait:NULL];
    LBCheck(@"the server refuses it: only a vehicle's owner changes its records; kept as an issue", ben.issues.count > 0, LBIssues(ben));
    LBSync(_anna, @"Anna syncs");
    LBCheck(@"hers stands", ![((FillUp *)LBThere(_anna, [FillUp class], _fillUp.id)).note isEqualToString:@"Ben's note"], nil);
}

@end
