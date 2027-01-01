#import "LBAssets.h"
#import "Event+CoreDataClass.h"
#import "LBiOSApp.h"
#import "LBLabelsPhone.h"
#import "LBWorkOrdersPhone.h"
#import "LBFormRows.h"
#import "LBAreasPhone.h"
#import "LBPrinting.h"
#import "StockItem+CoreDataClass.h"
#import "LBWorkOrderSteps.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "Installation+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "LBMaintenance.h"
#import "LBTestCase.h"
#import "WorkRequest+CoreDataClass.h"
#import "LBJobLists.h"
#import "LBAssetDetails.h"
#import "LBWorkRequests.h"
#import "VehicleKind+CoreDataClass.h"
#import "LBRequestsPhone.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "LogbookValidation.h"
#import "FillUp+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"
#import "PlanTask+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "PurchaseOrder+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "Attachment+CoreDataClass.h"

/* The server of the test running: its own (LBiOSAppTests -setUp). */
static NSURL *LBRoot;

/* A check, said where it is (its commas its own: variadic). */
#define LBSay(...) LBSayAt(__FILE__, __LINE__, __VA_ARGS__)
static void LBSayAt(const char *file, int line, BOOL ok, NSString *what) {
    LBCheckAt(file, line, what, ok, nil);
}

/* The run loop let turn, as between a user's taps. */
static void LBSpin(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

/* A sync begun by the app (a switch, a save) run to its end. */
static void LBSettle(LBLocalStore *store) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:60];
    LBSpin(2.5);
    while (store.isSyncing && [until timeIntervalSinceNow] > 0) LBSpin(0.1);
}

static BOOL LBSync(LBLocalStore *store, NSString *what) {
    NSError *error = nil;
    BOOL ok = [store syncAndWait:&error];
    LBSay(ok, error ? [NSString stringWithFormat:@"%@: %@", what, error.localizedDescription] : what);
    return ok;
}

/* The server asked over HTTP, as any client: what it has. */
static NSInteger LBAsk(NSString *method, NSString *path, NSDictionary *body, id *json) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:path relativeToURL:LBRoot]];
    request.HTTPMethod = method;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (body) {
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    }
    __block NSInteger status = 0;
    __block NSData *answer = nil;
    __block BOOL done = NO;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        status = [(NSHTTPURLResponse *)response statusCode];
        answer = data;
        done = YES;
    }] resume];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done && [until timeIntervalSinceNow] > 0) LBSpin(0.05);
    if (json) *json = answer.length ? [NSJSONSerialization JSONObjectWithData:answer options:0 error:NULL] : nil;
    return status;
}

static NSDictionary *LBServerHas(NSString *path) {
    id json = nil;
    return LBAsk(@"GET", path, nil, &json) == 200 && [json isKindOfClass:[NSDictionary class]] ? json : nil;
}

static NSString *LBKey(NSUUID *uuid) {
    return uuid.UUIDString.lowercaseString;
}

/* Edm.Binary as OData's JSON writes it: base64url, unpadded. */
static NSData *LBDataOfBase64URL(NSString *text) {
    NSMutableString *base64 = [[[text stringByReplacingOccurrencesOfString:@"-" withString:@"+"]
                                   stringByReplacingOccurrencesOfString:@"_" withString:@"/"] mutableCopy];
    while (base64.length % 4) [base64 appendString:@"="];
    return [[NSData alloc] initWithBase64EncodedString:base64 options:0];
}

/* An object of the store by its id. */
static id LBFetchID(LBLocalStore *store, Class cls, NSUUID *uuid) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)), uuid];
    return [[store.context executeFetchRequest:fetch error:NULL] firstObject];
}

/* A phone's photo of a receipt, 3024 by 4032 (Tests/receipt-photo.jpg, a
   fixture of the bundle's). */
static UIImage *LBReceiptPhoto(void) {
    return [UIImage imageWithContentsOfFile:[LBTestCase fixture:@"receipt-photo.jpg"]];
}

/* Servers made to order (Tests/server-pool.py, LB_SERVER_POOL: this Mac's,
   which the simulator shares): one for each test, on a temporary store. */
static NSString *LBPrinterAddress; /* a queue the servers may print on (Tests/print_queue.py) */
static NSURL *LBNewServer(void) {
    NSString *pool = [NSProcessInfo processInfo].environment[@"LB_SERVER_POOL"];
    if (!pool.length) return nil;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"servers" relativeToURL:[NSURL URLWithString:pool]]];
    request.HTTPMethod = @"POST";
    __block NSDictionary *answer = nil;
    __block BOOL done = NO;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        answer = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        done = YES;
    }] resume];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:90];
    while (!done && [until timeIntervalSinceNow] > 0) LBSpin(0.05);
    NSString *root = [answer isKindOfClass:[NSDictionary class]] ? answer[@"root"] : nil;
    LBPrinterAddress = root ? answer[@"printer"] : nil;
    return root.length ? [NSURL URLWithString:root] : nil;
}

/* The simulator's screen taken, named so, by the pool on this Mac
   (Tests/ios-pictures.sh asks it to keep them). */
static BOOL LBTakePicture(NSString *name) {
    NSString *pool = [NSProcessInfo processInfo].environment[@"LB_SERVER_POOL"];
    if (!pool.length) return NO;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"pictures/" stringByAppendingString:name]
                                                                                relativeToURL:[NSURL URLWithString:pool]]];
    request.HTTPMethod = @"POST";
    __block NSInteger status = 0;
    __block BOOL done = NO;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        status = [(NSHTTPURLResponse *)response statusCode];
        done = YES;
    }] resume];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!done && [until timeIntervalSinceNow] > 0) LBSpin(0.05);
    return status == 200;
}

static void LBEndServer(NSURL *root) {
    NSString *pool = [NSProcessInfo processInfo].environment[@"LB_SERVER_POOL"];
    if (!pool.length || !root.port) return;
    NSString *path = [NSString stringWithFormat:@"servers/%@", root.port];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:path relativeToURL:[NSURL URLWithString:pool]]];
    request.HTTPMethod = @"DELETE";
    __block BOOL done = NO;
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        done = YES;
    }] resume];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done && [until timeIntervalSinceNow] > 0) LBSpin(0.05);
}

/* The iOS app's suites (XCTest's, Tests/LBTestCase.h), hosted in the app
   (Tests/ios-check.sh: xcodebuild test-without-building), which was opened
   keeping nothing (--keep-nothing): each test signed in afresh to a server
   of its own (LB_SERVER_POOL's), what it needs made first made as a user
   makes it; signed out after, the phone's logbook with it. */
@interface LBiOSTestCase : LBTestCase
@property (nonatomic, readonly) LBiOSAppDelegate *app;
/* The stock steps' bolt, shelf and catalog: the parts steps' too. */
@property (nonatomic, copy) NSUUID *boltID;
@property (nonatomic, copy) NSUUID *shelfID;
@property (nonatomic, copy) NSUUID *catalogID;
- (LBMainViewController *)signedIn;
- (LBMainViewController *)signInAs:(NSString *)email;
- (Vehicle *)addGolf;
- (FillUp *)logFillUp;
- (LBVehicleViewController *)vehicleTabOf:(LBMainViewController *)main;
- (nullable LBRecordFormViewController *)presentedFormOver:(UIViewController *)controller;
- (LBPendingConflict *)conflictOn:(FillUp *)fillUp field:(NSString *)title wire:(NSString *)wire mine:(NSString *)mine theirs:(NSString *)theirs
                          vehicle:(LBVehicleViewController *)vehicle;
- (void)stockSteps;
- (void)partsSteps;
- (void)signOutSteps:(FillUp *)fillUp;
- (void)picturesOfTheSample;
@end

@implementation LBiOSTestCase

- (LBiOSAppDelegate *)app {
    return (LBiOSAppDelegate *)[UIApplication sharedApplication].delegate;
}

- (void)setUp {
    [super setUp];
    if (self.app.mainController) [self.app signOut:nil];
    LBSpin(0.3);
    LBRoot = [self serverRoot];
    if (!LBRoot) [NSException raise:NSInternalInconsistencyException format:@"no server of the test's own (LB_SERVER_POOL): Tests/ios-check.sh starts the pool"];
}

/* The test's server: one of its own, from the pool. */
- (NSURL *)serverRoot {
    return LBNewServer();
}

- (void)endServer:(NSURL *)root {
    LBEndServer(root);
}

- (void)tearDown {
    [self.app.mainController dismissViewControllerAnimated:NO completion:nil];
    if (self.app.mainController) [self.app signOut:nil];
    LBSpin(0.3);
    [self endServer:LBRoot];
    LBRoot = nil;
    [super tearDown];
}

/* Signed in as Anna, as a user does: the logbook, synced. */
- (LBMainViewController *)signedIn {
    LBMainViewController *main = [self signInAs:@"Anna@Example.org"];
    if (!main) [NSException raise:NSInternalInconsistencyException format:@"not signed in: %@", self.app.signInController.status];
    return main;
}

/* The Golf, added as a user adds it (Add a Vehicle's form), chosen. */
- (Vehicle *)addGolf {
    LBMainViewController *main = self.app.mainController;
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    main.selectedIndex = 2;
    LBSpin(0.5);
    [vehicleTab addVehicle:nil];
    LBRecordFormViewController *form = [self presentedFormOver:vehicleTab];
    [form enter:@"Golf" intoField:@"Name"];
    [form enter:@"Volkswagen" intoField:@"Make"];
    [form enter:@"Golf VII" intoField:@"Model"];
    [form enter:@"2016" intoField:@"Year"];
    [form enter:@"Petrol" intoField:@"Fuel"];
    [form save:nil];
    LBSpin(1);
    LBSettle(self.app.store);
    Vehicle *golf = self.app.phone.vehicle;
    if (![golf.vehicleName isEqualToString:@"Golf"]) [NSException raise:NSInternalInconsistencyException format:@"no Golf to begin with"];
    return golf;
}

/* A fill-up of the Golf at 148000, logged as a user logs one, synced. */
- (FillUp *)logFillUp {
    LBMainViewController *main = self.app.mainController;
    main.selectedIndex = 0;
    LBRecordFormViewController *form = (LBRecordFormViewController *)[main logKind:@"FillUp"];
    LBSpin(0.8);
    [form enter:@"148000" intoField:@"Odometer"];
    [form enter:@"40.5" intoField:@"Volume"];
    [form enter:@"68.40" intoField:@"Cost"];
    [form enter:@"Shell" intoField:@"Station"];
    LBSay([[form hintOfField:@"Station"] isEqualToString:@"Where you filled up."] && [form hintOfField:@"Odometer"].length > 0,
          [NSString stringWithFormat:@"each field's hint under its title, from the model (%@)", [form hintOfField:@"Station"]]);
    [form save:nil];
    FillUp *fillUp = (FillUp *)form.object;
    /* Saved once it is in the store (a slow runner takes a while). */
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:15];
    while ((fillUp.isInserted || !fillUp.managedObjectContext) && [until timeIntervalSinceNow] > 0) LBSpin(0.2);
    LBSettle(self.app.store);
    if (fillUp.isInserted || !fillUp.managedObjectContext)
        [NSException raise:NSInternalInconsistencyException format:@"no fill-up to begin with: %@", [form.problems componentsJoinedByString:@"; "]];
    main.selectedIndex = 2;
    LBSpin(0.5);
    return fillUp;
}

/* Signed in by email to the test's server, as a user does: the
   logbook once it shows, synced. */
- (LBMainViewController *)signInAs:(NSString *)email {
    LBiOSAppDelegate *app = self.app;
    LBSignInViewController *signIn = app.signInController;
    signIn.serverText = LBRoot.absoluteString;
    signIn.emailText = email;
    [signIn connect:nil];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!app.mainController && [until timeIntervalSinceNow] > 0) LBSpin(0.1);
    if (app.mainController) {
        LBSettle(app.store);
        [app.store syncAndWait:NULL];
        app.mainController.selectedIndex = 2;
        LBSpin(0.5);
    }
    return app.mainController;
}

/* The README's pictures, over a server Tests/sample-logbook.py filled (as
   Tests/ios-pictures.sh runs this test, by name: LB_SERVICE_ROOT): signed
   in as its user, the Family Golf chosen, each tab shown and its picture
   taken by the simulator (the pool's /pictures); then the asset picker and
   New Work Order's form; then Stock's tabs, an item and an order. Nothing
   is changed. */
- (void)picturesOfTheSample {
    LBMainViewController *main = [self signInAs:@"alex@example.org"];
    LBSay(main != nil, @"signed in to the sample logbook");
    if (!main) return;
    LBPhone *phone = self.app.phone;
    for (Vehicle *vehicle in [phone vehicles]) {
        if ([vehicle.vehicleName isEqualToString:@"Family Golf"]) phone.vehicle = vehicle;
    }
    LBSay([phone.vehicle.vehicleName isEqualToString:@"Family Golf"], @"the Family Golf chosen");
    NSArray<NSString *> *names = @[ @"timeline", @"reminders", @"vehicle", @"work-orders", @"calendar" ];
    ((LBWorkOrdersViewController *)((UINavigationController *)main.viewControllers[3]).topViewController).state = 2;
    for (NSUInteger i = 0; i < names.count; i++) {
        main.selectedIndex = i;
        LBSpin(2);
        LBSay(LBTakePicture(names[i]), [NSString stringWithFormat:@"the %@ tab's picture taken", names[i]]);
    }
    /* Work Orders' Assets: the picker, the Golf and the generator ticked;
       Cancel. Then +: New Work Order's form, of the Golf; Cancel. */
    main.selectedIndex = 3;
    LBSpin(1);
    LBWorkOrdersViewController *orders = (LBWorkOrdersViewController *)((UINavigationController *)main.viewControllers[3]).topViewController;
    [orders chooseAssets:nil];
    LBSpin(1.5);
    LBAssetFilterViewController *picker =
        (LBAssetFilterViewController *)((UINavigationController *)orders.presentedViewController).topViewController;
    LBSay([picker isKindOfClass:[LBAssetFilterViewController class]], @"the asset picker shown");
    if ([picker isKindOfClass:[LBAssetFilterViewController class]]) {
        for (Vehicle *asset in [phone vehicles]) {
            if ([asset.vehicleName isEqualToString:@"Family Golf"] || [asset.vehicleName isEqualToString:@"Garage generator"]) [picker tick:asset];
        }
        LBSpin(1);
        LBSay(LBTakePicture(@"asset-picker"), @"the asset picker's picture taken");
        [picker cancel:nil];
        LBSpin(1.5);
    }
    [orders newWorkOrder:nil];
    LBSpin(1.5);
    UIViewController *form = ((UINavigationController *)orders.presentedViewController).topViewController;
    LBSay([form isKindOfClass:[LBNewWorkOrderViewController class]], @"New Work Order's form shown");
    if ([form isKindOfClass:[LBNewWorkOrderViewController class]]) {
        ((LBNewWorkOrderViewController *)form).workText = @"Coolant drips under the car";
        [((LBNewWorkOrderViewController *)form).tableView reloadData];
        LBSpin(1);
        LBSay(LBTakePicture(@"new-work-order"), @"New Work Order's picture taken");
        [orders dismissViewControllerAnimated:NO completion:nil];
        LBSpin(1);
    }
    /* Stock, its tabs in place of the logbook's: the items; the spark
       plugs' page; the orders, and the one partly received; the overview.
       Then the logbook again. */
    LBiOSAppDelegate *app = self.app;
    [app showStock:nil];
    LBStockTabBarController *stock = app.stockController;
    stock.phone.catalog = [stock.phone catalogs].firstObject;
    stock.selectedIndex = 0;
    LBSpin(2);
    LBSay(LBTakePicture(@"stock-items"), @"Stock's Items' picture taken");
    LBStockItemsViewController *items = [stock tabNamed:@"Items"];
    StockItem *plugs = nil;
    for (StockItem *item in [stock.phone itemsMatching:nil]) if ([item.itemName isEqualToString:@"Spark plug"]) plugs = item;
    LBSay(plugs != nil, @"the sample's spark plugs");
    if (plugs) {
        [items openItem:plugs];
        LBSpin(2);
        LBSay(LBTakePicture(@"stock-item"), @"an item's picture taken");
        [items.navigationController popToRootViewControllerAnimated:NO];
    }
    stock.selectedIndex = 1;
    LBSpin(2);
    LBStockOrdersViewController *stockOrders = [stock tabNamed:@"Orders"];
    PurchaseOrder *partly = nil;
    for (PurchaseOrder *order in [stock.phone purchaseOrders]) if (order.isPartlyReceived) partly = order;
    LBSay(partly != nil, @"the sample's order partly received");
    if (partly) {
        [stockOrders openOrder:partly];
        LBSpin(2);
        LBSay(LBTakePicture(@"stock-order"), @"an order's picture taken");
        [stockOrders.navigationController popToRootViewControllerAnimated:NO];
    }
    stock.selectedIndex = 2;
    LBSpin(2);
    LBSay(LBTakePicture(@"stock-overview"), @"Stock's Overview's picture taken");
    [app showLogbook:nil];
    LBSpin(1);
}

- (LBVehicleViewController *)vehicleTabOf:(LBMainViewController *)main {
    return (LBVehicleViewController *)((UINavigationController *)main.viewControllers[2]).topViewController;
}

/* Signing out with changes waiting: warned, how many said, conflicts
   among them; each button does what it says. */
- (void)signOutSteps:(FillUp *)fillUp {
    LBiOSAppDelegate *app = self.app;
    LBLocalStore *store = app.store;
    LBMainViewController *main = app.mainController;
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    main.selectedIndex = 2;
    LBSpin(0.5);
    [vehicleTab setSyncOn:NO];
    /* A sync already under way would send the change too: ended first. */
    LBSettle(store);
    fillUp.note = @"Before signing out";
    NSError *error = nil;
    LBSay([store save:&error], [NSString stringWithFormat:@"a change saved, sync off (%@)", error.localizedDescription]);
    [store.appState recordConflictOfEntity:NSStringFromClass([FillUp class]) key:@{ NSStringFromSelector(@selector(id)): fillUp.id }
                                properties:@[ NSStringFromSelector(@selector(station)) ]
                                      mine:@{ NSStringFromSelector(@selector(station)): @"Aral" }
                                    theirs:@{ NSStringFromSelector(@selector(station)): fillUp.station ?: @"" }
                              deletedThere:NO deletedHere:NO];
    UIAlertController *warning = [vehicleTab signOutWarning];
    NSArray *buttons = [warning.actions valueForKey:NSStringFromSelector(@selector(title))];
    LBSay([warning.message hasPrefix:@"1 change not sent to the server yet and 1 conflict not settled would be lost"]
              && [warning.title isEqualToString:@"2 Changes Would Be Lost"],
          [NSString stringWithFormat:@"the warning says what would be lost (%@: %@)", warning.title, warning.message]);
    LBSay([buttons isEqualToArray:(@[ @"Sync Now", @"Sign Out Anyway", @"Cancel" ])]
              && warning.actions[1].style == UIAlertActionStyleDestructive && warning.actions[2].style == UIAlertActionStyleCancel,
          [NSString stringWithFormat:@"its buttons: %@", [buttons componentsJoinedByString:@", "]]);
    [vehicleTab signOut:nil];
    LBSpin(0.8);
    LBSay([vehicleTab.presentedViewController isKindOfClass:[UIAlertController class]], @"Sign Out warns first");
    [vehicleTab dismissViewControllerAnimated:NO completion:nil];
    [vehicleTab signOutChoosing:LBSignOutCancel];
    LBSpin(0.5);
    LBSay(app.mainController == main && [store pendingCount] > 0, @"Cancel: still signed in, the change waiting");

    /* Sync Now: synced; the conflict is still to lose, so said again. */
    [vehicleTab signOutChoosing:LBSignOutSyncFirst];
    LBSettle(store);
    LBSpin(0.5);
    UIAlertController *again = (UIAlertController *)vehicleTab.presentedViewController;
    LBSay(app.mainController == main && [store pendingCount] == 0
              && [LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)])[@"Note"] isEqual:@"Before signing out"],
          @"Sync Now: synced, with sync off");
    LBSay([again isKindOfClass:[UIAlertController class]] && [again.message hasPrefix:@"1 conflict not settled"],
          [NSString stringWithFormat:@"the conflict left to lose: warned again (%@)",
                                     [again isKindOfClass:[UIAlertController class]] ? again.message : again]);
    [vehicleTab dismissViewControllerAnimated:NO completion:nil];
    [store keepTheirs:[store pendingConflicts].firstObject];
    fillUp.note = @"Synced, then signed out";
    LBSay([store save:&error] && [store changesLostOnSignOut] == 1, @"the conflict settled; another change waiting");
    [vehicleTab signOutChoosing:LBSignOutSyncFirst];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:60];
    while (app.mainController && [until timeIntervalSinceNow] > 0) LBSpin(0.1);
    LBSay(!app.mainController && app.signInController
              && [LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)])[@"Note"] isEqual:@"Synced, then signed out"],
          @"Sync Now: synced, then signed out");

    /* Nothing waiting: signed out at once. */
    main = [self signInAs:@"anna@example.org"];
    LBSay(main != nil && LBFetchID(app.store, [FillUp class], fillUp.id) != nil, @"signed in again: the logbook back from the server");
    if (!main) return;
    vehicleTab = [self vehicleTabOf:main];
    LBSay(![vehicleTab signOutWarning], @"nothing waiting: no warning");
    [vehicleTab signOut:nil];
    LBSpin(0.5);
    LBSay(!app.mainController && app.signInController, @"signed out at once");

    /* Sign Out Anyway: what waits is lost. */
    main = [self signInAs:@"anna@example.org"];
    if (!main) return;
    vehicleTab = [self vehicleTabOf:main];
    [vehicleTab setSyncOn:NO];
    FillUp *here = LBFetchID(app.store, [FillUp class], fillUp.id);
    here.note = @"Never sent";
    LBSay([app.store save:&error] && [vehicleTab signOutWarning] != nil, @"a change waiting: warned");
    [vehicleTab signOutChoosing:LBSignOutAnyway];
    LBSpin(0.5);
    LBSay(!app.mainController && app.signInController
              && [LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)])[@"Note"] isEqual:@"Synced, then signed out"],
          @"Sign Out Anyway: signed out, the change lost with the phone's logbook");
}

/* The form the + (or another) presented, once it shows. */
- (LBRecordFormViewController *)presentedFormOver:(UIViewController *)controller {
    LBSpin(0.8);
    UINavigationController *navigation = (UINavigationController *)controller.presentedViewController;
    id form = [navigation isKindOfClass:[UINavigationController class]] ? navigation.viewControllers.firstObject : nil;
    return [form isKindOfClass:[LBRecordFormViewController class]] ? form : nil;
}

/* A field of the fill-up changed here, with sync off, and another way at
   the server; sync on: the server's stands, this side's a pending
   conflict. */
- (LBPendingConflict *)conflictOn:(FillUp *)fillUp field:(NSString *)title wire:(NSString *)wire mine:(NSString *)mine theirs:(NSString *)theirs
                          vehicle:(LBVehicleViewController *)vehicle {
    LBiOSAppDelegate *app = self.app;
    [vehicle setSyncOn:NO];
    LBRecordFormViewController *form = [[LBRecordFormViewController alloc] initWithObject:fillUp phone:app.phone];
    [form enter:mine intoField:title];
    LBSay([form saveIgnoringWarnings:YES], [NSString stringWithFormat:@"%@ changed here, offline", title]);
    NSInteger status = LBAsk(@"PATCH", [NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)],
                             @{ @"@odata.type": @"#Default.FillUp", wire: theirs }, NULL);
    LBSay(status >= 200 && status < 300, [NSString stringWithFormat:@"and at the server (%ld)", (long)status]);
    [vehicle setSyncOn:YES];
    LBSettle(app.store);
    [app.store.context refreshObject:fillUp mergeChanges:YES];
    NSString *now = [fillUp valueForKey:wire.lowercaseString];
    LBSay([now isEqualToString:theirs], [NSString stringWithFormat:@"the server's %@ stands (%@)", title, now]);
    NSArray<LBPendingConflict *> *pending = [app.store pendingConflicts];
    LBSay(pending.count == 1, [NSString stringWithFormat:@"a pending conflict (%lu)", (unsigned long)pending.count]);
    LBSay([app.mainController.viewControllers[2].tabBarItem.badgeValue isEqualToString:@"1"], @"the Asset tab's badge says so");
    LBConflictsViewController *conflicts = [[LBConflictsViewController alloc] initWithPhone:app.phone];
    NSString *expected = [NSString stringWithFormat:@"Fill-up: %@ — mine %@, theirs %@", wire.lowercaseString, mine, theirs];
    LBSay([[conflicts shownRows] containsObject:expected],
          [NSString stringWithFormat:@"it shows mine and theirs (%@)", [[conflicts shownRows] componentsJoinedByString:@"; "]]);
    return pending.firstObject;
}

static BOOL LBSame(id number, NSString *value) {
    if (!number || number == [NSNull null]) return NO;
    return [[NSDecimalNumber decimalNumberWithString:[number description]] compare:[NSDecimalNumber decimalNumberWithString:value]] == NSOrderedSame;
}

/* A purchase, and a unit, on the phone: a draft's goods refused, confirmed
   there, received, its process told of each, so that the server closes it;
   the router received told by its serial and tag, found by a scan of
   either. */
- (void)purchaseAndUnitStepsOf:(Catalog *)catalog orders:(LBStockOrdersViewController *)orders items:(LBStockItemsViewController *)items {
    LBLocalStore *store = self.app.store;
    NSUUID *contact = [NSUUID UUID], *supplierID = [NSUUID UUID];
    NSString *ofCatalog = [NSString stringWithFormat:@"Catalogs(%@)", LBKey(catalog.id)];
    LBAsk(@"POST", @"Contacts", @{ @"Id": LBKey(contact), @"ContactName": @"Parts Ltd", @"IsACompany": @YES, @"Catalog@odata.bind": ofCatalog }, NULL);
    LBAsk(@"POST", @"Suppliers", @{ @"Id": LBKey(supplierID), @"Catalog@odata.bind": ofCatalog,
                                    @"Contact@odata.bind": [NSString stringWithFormat:@"Contacts(%@)", LBKey(contact)] }, NULL);
    LBSync(store, @"synced: the supplier comes down");
    NSArray *problems = nil;
    NSError *error = nil;
    StockItem *router = [catalog lb_newItemNamed:@"Router"];
    PurchaseOrder *purchase = [catalog lb_newPurchaseOrderFrom:LBFetchID(store, [Supplier class], supplierID) on:LBNow()];
    [purchase lb_addLineOf:router quantity:[NSDecimalNumber one] cost:[NSDecimalNumber one] currency:@"USD"];
    LBSay([store save:&error], [NSString stringWithFormat:@"a draft purchase of a router (%@)", error.localizedDescription]);
    /* The phone makes no orders: its drafts are the server's, their process
       started there as each was saved. */
    LBSync(store, @"synced: the server has the draft, its process started");
    LBStockOrderViewController *page = [orders openOrder:purchase];
    LBSay(page.mayConfirm && ![page moveAllProblems:&problems] && [[problems componentsJoinedByString:@" "] containsString:@"Only a confirmed order"]
              && purchase.receipts.count == 0,
          [NSString stringWithFormat:@"a draft received: refused, to be confirmed first (%@)", [problems componentsJoinedByString:@"; "]]);
    LBSay([page confirmProblems:&problems] && !problems.count && [purchase.orderState isEqualToString:LBOrderConfirmed] && !page.mayConfirm,
          [NSString stringWithFormat:@"confirmed on the phone, its process told (%@)", [problems componentsJoinedByString:@"; "] ?: purchase.orderState]);
    LBSay([page moveAllProblems:&problems] && !problems.count && [purchase.lbFilled isEqualToString:@"Received"],
          [NSString stringWithFormat:@"received, its process told (%@)", [problems componentsJoinedByString:@"; "] ?: purchase.lbFilled]);
    for (int i = 0; i < 10 && ![purchase.orderState isEqualToString:LBOrderClosed]; i++) {
        LBSpin(0.3);
        LBSync(store, @"synced");
        [store.context refreshObject:purchase mergeChanges:YES];
    }
    LBSay([purchase.orderState isEqualToString:LBOrderClosed],
          [NSString stringWithFormat:@"all of it received: closed by the server's process (%@)", purchase.orderState]);

    LBStockItemViewController *card = [items openItem:router];
    LBStockUnitViewController *unit = [card openUnit:nil];
    LBSay([unit enter:@" SN-0001 " intoField:@"Serial number"] && [unit enter:@"QR-77" intoField:@"Tag (QR)"] && [unit saveProblems:&problems],
          [NSString stringWithFormat:@"a unit of the router, its serial and tag (%@)", [problems componentsJoinedByString:@"; "]]);
    LBSay([[card unitRows].firstObject hasPrefix:@"SN-0001: "], [NSString stringWithFormat:@"its item's Units list it (%@)", [card unitRows]]);
    LBSay(unit.unit.location == router.holdings.anyObject.location && unit.unit.location && ![[unit shownRows] containsObject:@"Where: Not in stock"],
          [NSString stringWithFormat:@"of those received: it is where they are (%@)", [unit shownRows]]);
    for (NSString *code in @[ @"sn-0001", @"QR-77" ]) {
        LBStockUnitViewController *found = (LBStockUnitViewController *)[items scanned:code];
        LBSay([found isKindOfClass:[LBStockUnitViewController class]] && found.unit == unit.unit && [[found shownRows] containsObject:@"Item: Router"],
              [NSString stringWithFormat:@"%@ scanned: the router's unit shown (%@)", code, found]);
    }
    UIViewController *item = [items scanned:router.sku];
    LBSay([item isKindOfClass:[LBStockItemViewController class]] && ((LBStockItemViewController *)item).item == router, @"an item's SKU scanned: the item");
    LBSay(![items scanned:@"NOPE-9"] && [items.lastSaid containsString:@"NOPE-9"], items.lastSaid ?: @"no such code: said");
    LBSync(store, @"synced");
    LBSay(LBServerHas([NSString stringWithFormat:@"StockUnits(%@)", LBKey(unit.unit.id)]) != nil, @"the server has the unit");
    [self labelSteps:items unit:unit.unit];
    [items.navigationController popToRootViewControllerAnimated:NO];
}

/* A place's and an asset's labels, as a shelf's are: the yard's printed,
   given its code; its page by it, what is there; its
   label and the Golf's ticked off; then the yard's label moved to the
   Golf, by the server, which keeps who gave each. */
- (void)placeLabelSteps:(LBAreasViewController *)areas yard:(FunctionalLocation *)yard golf:(Vehicle *)golf store:(LBLocalStore *)store {
    LBPrinting *printing = [[LBPrinting alloc] initWithStore:store];
    NSError *error = nil;
    Printer *printer = [Printer lb_newNamed:@"Zebra" inContext:store.context];
    printer.printerAddress = LBPrinterAddress ?: @"";
    LBSay([store save:&error], [NSString stringWithFormat:@"a printer for the yard's labels (%@)", error.localizedDescription]);
    LBSay([printing printLabelsOf:@[ yard, golf.stockUnit ] on:printer error:&error] && [yard.assetTag hasPrefix:@"PL-"] && [golf.stockUnit.assetTag isEqual:@"GOLF-01"],
          [NSString stringWithFormat:@"the yard's label printed and the Golf's, its code kept (%@ %@)", yard.assetTag, error.localizedDescription]);
    NSString *code = [yard.assetTag copy];
    LBPlaceViewController *page = (LBPlaceViewController *)[areas scanned:code];
    LBSpin(0.5);
    NSArray *rows = [page isKindOfClass:[LBPlaceViewController class]] ? [page shownRows] : @[];
    LBSay([rows containsObject:@"Where: Leipzig yard"] && [rows containsObject:@"Label: To stick on"] && [rows containsObject:@"Golf"] && [rows containsObject:@"Oil service"],
          [NSString stringWithFormat:@"its label scanned: its page, the Golf there and its open work (%@)", [rows componentsJoinedByString:@"; "]]);
    LBStockLabelsViewController *labels = [[LBStockLabelsViewController alloc] initWithStore:store labels:^{ return [Label lb_toStickOnInContext:store.context]; }];
    LBSay([labels scanned:code] && [labels scanned:@"GOLF-01"] && ![labels shownRows].count, labels.lastSaid ?: @"both scanned: ticked off");
    NSManagedObject<LBLabelled> *had = nil;
    LBSay(![printing giveCode:code to:golf.stockUnit moving:NO usedBy:&had error:&error] && had == yard, @"the yard's code for the Golf: asked first");
    BOOL moved = [printing giveCode:code to:golf.stockUnit moving:YES usedBy:NULL error:&error];
    LBSay(moved && [golf.stockUnit.assetTag isEqual:code] && !yard.assetTag && !yard.label && !golf.stockUnit.label,
          [NSString stringWithFormat:@"moved: the Golf's, the yard with none (%@ %@ %@)", golf.stockUnit.assetTag, yard.assetTag, error.localizedDescription]);
    LBLabelViewController *its = [[LBLabelViewController alloc] initWithThing:golf.stockUnit store:store];
    LBSay([[its shownRows] containsObject:[@"Code: " stringByAppendingString:code]], [[its shownRows] componentsJoinedByString:@"; "]);
    NSArray *kept = [golf.stockUnit.tagAssignments.allObjects valueForKey:@"assetTag"];
    LBSay([kept containsObject:code] && [kept containsObject:@"GOLF-01"], [NSString stringWithFormat:@"each code it was given is kept (%@)", kept]);
}

/* Labels (docs/STOCK.md, Labels): a printer set up here as the desktop
   would; a location's and the unit's labels printed by the server, each
   given its code; the location found by it, and chosen by it where one is
   asked for; each label then ticked off by its code. */
- (void)labelSteps:(LBStockItemsViewController *)items unit:(StockUnit *)unit {
    LBStockPhone *phone = [items valueForKey:@"phone"];
    LBLocalStore *store = phone.store;
    Location *place = unit.location;
    NSArray *problems = nil;
    Printer *printer = [Printer lb_newNamed:@"Shop Zebra" inContext:store.context];
    printer.printerAddress = LBPrinterAddress ?: @"";
    LBSay([phone saveProblems:&problems], [NSString stringWithFormat:@"a printer set up (%@)", problems]);
    NSString *given = [unit.assetTag copy];
    LBSay([phone printLabelsOf:@[ place, unit ] on:printer problems:&problems], [NSString stringWithFormat:@"two labels printed by the server (%@)", problems]);
    LBSay([place.assetTag hasPrefix:@"LC-"] && [unit.assetTag isEqualToString:given],
          [NSString stringWithFormat:@"the location given a code, the unit's kept (%@, %@)", place.assetTag, unit.assetTag]);

    LBStockLocationViewController *page = (LBStockLocationViewController *)[items scanned:place.assetTag];
    LBSay([page isKindOfClass:[LBStockLocationViewController class]] && page.location == place
              && [[page shownRows] containsObject:@"Label: To stick on"] && [[[page heldRows] componentsJoinedByString:@"\n"] containsString:@"Router: "],
          [NSString stringWithFormat:@"its code scanned: its page, what it holds (%@ %@)", [page shownRows], [page heldRows]]);
    LBPrinting *printing = [[LBPrinting alloc] initWithStore:store];
    NSManagedObject<LBLabelled> *had = nil;
    NSError *refused = nil;
    LBSay(![printing giveCode:unit.assetTag to:place moving:NO usedBy:&had error:&refused] && had == unit && [place.assetTag hasPrefix:@"LC-"],
          [NSString stringWithFormat:@"the unit's code is not taken for it unasked (%@)", refused.localizedDescription]);
    LBCountPlace *count = [phone placeAmong:[phone countPlaces] coded:place.assetTag];
    LBSay([phone placeAmong:[phone locations] coded:place.assetTag] == place && count.location == place && ![phone placeAmong:[phone locations] coded:given],
          @"scanned where a location is asked for, or what to count: it is the one");

    LBStockLabelsViewController *labels = [[LBStockLabelsViewController alloc] initWithStockPhone:phone];
    LBSay([labels shownRows].count == 2, [NSString stringWithFormat:@"both to stick on (%@)", [labels shownRows]]);
    LBSay(![labels scanned:@"NOPE-9"] && [labels.lastSaid containsString:@"NOPE-9"], labels.lastSaid ?: @"no such label: said");
    LBSay([labels scanned:place.assetTag] && [labels scanned:given] && ![labels shownRows].count,
          [NSString stringWithFormat:@"each scanned: ticked off (%@)", [labels shownRows]]);
    LBSync(store, @"synced");
    id stuck = LBServerHas([NSString stringWithFormat:@"Labels(%@)", LBKey(place.label.id)])[@"StuckOnAt"];
    LBSay([stuck isKindOfClass:[NSString class]], [NSString stringWithFormat:@"the server knows (%@)", stuck]);
}

/* Stock on the phone (docs/STOCK.md): a catalog set up here as the desktop
   would (its warehouse Main and Default; Shelf A; a customer, Bob), and
   synced; then, in stock's tabs, as a user: an item added and priced, 20
   brought in, 5 moved to Shelf A; a sale of 3 shipped from Shelf A, a line
   then the rest; Default counted, one short; the overview. Synced: the
   server agrees. The logbook again. */
- (void)stockSteps {
    LBiOSAppDelegate *app = self.app;
    LBLocalStore *store = app.store;
    NSManagedObjectContext *context = store.context;
    NSError *error = nil;
    Catalog *catalog = [Catalog lb_newCatalogNamed:@"Phone Workshop" owner:store.user inContext:context];
    catalog.currency = @"USD";
    catalog.documentPrefix = @"PH";
    Warehouse *main = catalog.warehouses.anyObject;
    Location *defaultPlace = main.locations.anyObject;
    Location *shelf = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Location class]) inManagedObjectContext:context];
    shelf.id = [NSUUID UUID];
    shelf.locationName = @"Shelf A";
    shelf.warehouse = main;
    LBSay([store save:&error], [NSString stringWithFormat:@"a catalog set up, as the desktop would (%@)", error.localizedDescription]);
    LBSync(store, @"synced");
    LBSay(LBServerHas([NSString stringWithFormat:@"Catalogs(%@)", LBKey(catalog.id)]) != nil, @"the server has the catalog");
    /* Its customer, Bob, made at the server, as the desktop makes one: a
       contact and its customer, which refer to each other. */
    NSUUID *bobID = [NSUUID UUID], *customerID = [NSUUID UUID];
    NSString *ofCatalog = [NSString stringWithFormat:@"Catalogs(%@)", LBKey(catalog.id)];
    NSInteger made = LBAsk(@"POST", @"Contacts", @{ @"Id": LBKey(bobID), @"ContactName": @"Bob's Garage", @"IsACompany": @YES,
                                                    @"Catalog@odata.bind": ofCatalog }, NULL);
    NSInteger madeCustomer = LBAsk(@"POST", @"Customers", @{ @"Id": LBKey(customerID), @"Catalog@odata.bind": ofCatalog,
                                                             @"Contact@odata.bind": [NSString stringWithFormat:@"Contacts(%@)", LBKey(bobID)] }, NULL);
    LBSay(made == 201 && madeCustomer == 201, [NSString stringWithFormat:@"a customer, Bob, made at the server (%ld, %ld)", (long)made, (long)madeCustomer]);
    LBSync(store, @"synced: Bob comes down");
    Contact *bob = LBFetchID(store, [Contact class], bobID);
    LBSay(bob.customer != nil, @"the phone has Bob, a customer");

    [app showStock:nil];
    LBStockTabBarController *tabs = app.stockController;
    /* The workshop chosen, as in stock's Settings: the user's first
       catalog by name is "My assets", their vehicles' products'. */
    tabs.phone.catalog = catalog;
    NSArray *titles = [tabs.viewControllers valueForKeyPath:@"tabBarItem.title"];
    LBSay(tabs && app.window.rootViewController == tabs && [titles isEqualToArray:@[ @"Items", @"Orders", @"Overview", @"Settings" ]],
          [NSString stringWithFormat:@"stock shown in place of the logbook: %@", [titles componentsJoinedByString:@", "]]);
    LBSay([[[NSUserDefaults standardUserDefaults] stringForKey:LBModeDefaultsKey] isEqualToString:@"stock"], @"and kept so for the next launch");
    tabs.selectedIndex = 0;
    LBSpin(0.5);
    LBStockItemsViewController *items = [tabs tabNamed:@"Items"];
    LBStockItemViewController *card = [items addItem];
    LBSay([card.item.sku isEqualToString:@"PH-00001"], [NSString stringWithFormat:@"a new item, its SKU the catalog's next (%@)", card.item.sku]);
    [card enter:@"Bolt" intoField:@"Name"];
    [card enter:@"0.5" intoField:@"Price"];
    NSArray *problems = nil;
    LBSay([card saveProblems:&problems] && [card.item.priceCurrency isEqualToString:@"USD"],
          [NSString stringWithFormat:@"named, priced and saved, in the catalog's currency (%@)", [problems componentsJoinedByString:@"; "]]);
    StockItem *bolt = card.item;
    LBSay([card adjust:@"20" at:defaultPlace reason:@"Opening" problems:&problems] && [[card quantityRows].firstObject isEqualToString:@"On hand: 20"],
          [NSString stringWithFormat:@"20 brought in at Default (%@)", [problems componentsJoinedByString:@"; "] ?: [card quantityRows].firstObject]);
    LBSay([card transfer:@"5" from:defaultPlace to:shelf problems:&problems]
              && [[card holdingRows] isEqualToArray:@[ @"Main / Default: 15", @"Main / Shelf A: 5" ]],
          [NSString stringWithFormat:@"5 moved to Shelf A (%@)", [[card holdingRows] componentsJoinedByString:@"; "]]);
    LBSay(![card adjust:@"-30" at:defaultPlace reason:@"Lost" problems:&problems] && [[problems componentsJoinedByString:@" "] containsString:@"15"],
          [NSString stringWithFormat:@"30 lost of the 15 there: refused, in the procedure's words (%@)", [problems componentsJoinedByString:@"; "]]);
    /* Transfer's form: the hints of RequestTransfer's fields under them;
       no quantity given, said under Quantity instead. */
    LBStockMoveViewController *transfer = [[LBStockMoveViewController alloc] initWithItemController:card transfer:YES];
    [transfer loadViewIfNeeded];
    LBFormRows *moving = transfer.formRows;
    LBSay([moving hintOf:0].length && [moving hintOf:1].length && [moving hintOf:2].length && [[moving noteOf:0] isEqualToString:[moving hintOf:0]],
          [NSString stringWithFormat:@"Transfer: each field's hint under it (%@)", [moving noteOf:0]]);
    [transfer done:nil];
    LBSay([[moving noteOf:0] isEqualToString:@"Say how many: a number."], [NSString stringWithFormat:@"no quantity: said under Quantity (%@)", [moving noteOf:0]]);
    LBSpin(0.5);
    LBSay([[items shownRows] isEqualToArray:@[ @"PH-00001 Bolt: 20" ]], [NSString stringWithFormat:@"the items list it (%@)", [items shownRows]]);

    SaleOrder *sale = [catalog lb_newSaleOrderTo:bob.customer on:LBNow()];
    SaleLine *line = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([SaleLine class]) inManagedObjectContext:context];
    line.id = [NSUUID UUID];
    line.saleOrder = sale;
    line.stockItem = bolt;
    line.quantity = [NSDecimalNumber decimalNumberWithString:@"3"];
    line.linePriceAmount = bolt.priceAmount;
    line.linePriceCurrency = bolt.priceCurrency;
    LBSay([sale lb_confirm:&error] && [store save:&error], [NSString stringWithFormat:@"a sale of 3 bolts to Bob, confirmed (%@)", error.localizedDescription]);
    tabs.selectedIndex = 1;
    LBSpin(0.5);
    LBStockOrdersViewController *orders = [tabs tabNamed:@"Orders"];
    LBSay([[orders shownRows] containsObject:@"SO-PH-0001 Bob's Garage: Confirmed"], [NSString stringWithFormat:@"Orders lists it (%@)", [orders shownRows]]);
    LBStockOrderViewController *order = [orders openOrder:sale];
    order.moveAt = shelf;
    LBSay([order moveLine:order.lines.firstObject quantity:@"2" problems:&problems] && [[order lineRows].firstObject isEqualToString:@"Bolt: 3, shipped 2"],
          [NSString stringWithFormat:@"2 of its line shipped from Shelf A (%@)", [problems componentsJoinedByString:@"; "] ?: [order lineRows].firstObject]);
    LBSay([order moveAllProblems:&problems] && [sale.lbFilled isEqualToString:@"Shipped"] && sale.shipments.count == 2,
          [NSString stringWithFormat:@"the rest shipped: fully, in two shipments (%@)", [problems componentsJoinedByString:@"; "] ?: sale.lbFilled]);

    tabs.selectedIndex = 2;
    LBSpin(0.5);
    LBStockOverviewViewController *overview = [tabs tabNamed:@"Overview"];
    LBStockCountViewController *counting = [overview beginCount];
    for (LBCountPlace *place in [app.stockController.phone countPlaces]) {
        if (place.location == defaultPlace) counting.countPlace = place;
    }
    LBPhoneCountRow *row = counting.rows.firstObject;
    LBSay(counting.rows.count == 1 && row.item == bolt && LBSame(row.expected, @"15"),
          [NSString stringWithFormat:@"a count of Default: the bolts held there, 15 (%lu rows)", (unsigned long)counting.rows.count]);
    row.found = @"14";
    StockCount *count = [counting postProblems:&problems];
    LBSay(count && [count.lbNumber isEqualToString:@"CT-PH-0001"] && LBSame(bolt.totalQuantity, @"16"),
          [NSString stringWithFormat:@"posted, one short: CT-PH-0001, 16 on hand (%@)", [problems componentsJoinedByString:@"; "] ?: bolt.totalQuantity]);
    LBSpin(0.5);
    NSArray *figures = [overview figureRows];
    LBSay([figures containsObject:@"Items: 1"] && [figures containsObject:@"On hand: 16"] && [figures containsObject:@"Value at price: 8 USD"],
          [NSString stringWithFormat:@"the overview (%@)", [figures componentsJoinedByString:@"; "]]);

    /* The item's Held at and Moves open what they are: Shelf A's moves
       (the 5 in, the two shipments out); a shipment its sale; the
       transfer itself. */
    LBSpin(0.5);
    NSUInteger shelfRow = NSNotFound;
    NSArray *held = [card holdingRows];
    for (NSUInteger i = 0; i < held.count; i++) if ([held[i] hasPrefix:@"Main / Shelf A:"]) shelfRow = i;
    LBStockHoldingViewController *there = shelfRow == NSNotFound ? nil : (LBStockHoldingViewController *)[card openHoldingAt:shelfRow];
    LBSay([there isKindOfClass:[LBStockHoldingViewController class]] && there.moves.count == 3,
          [NSString stringWithFormat:@"Held at Shelf A opens its moves: the transfer in, two shipments out (%lu: %@)", (unsigned long)there.moves.count,
                                     [[there.moves valueForKey:@"lbWhat"] componentsJoinedByString:@"; "]]);
    Move *shipped = nil, *moved = nil;
    for (Move *each in there.moves) {
        if (each.shipment) shipped = each;
        if ([each.lbWhat isEqualToString:@"Transfer"]) moved = each;
    }
    UIViewController *ofShipment = shipped ? LBStockScreenOfMove(shipped, app.stockController.phone) : nil;
    LBSay([ofShipment isKindOfClass:[LBStockOrderViewController class]] && [(LBStockOrderViewController *)ofShipment order] == sale,
          [NSString stringWithFormat:@"a shipment's move opens its sale (%@)", ofShipment]);
    LBStockMoveDetailViewController *ofTransfer = moved ? (LBStockMoveDetailViewController *)LBStockScreenOfMove(moved, app.stockController.phone) : nil;
    NSArray *said = [ofTransfer isKindOfClass:[LBStockMoveDetailViewController class]] ? [ofTransfer detailRows] : @[];
    LBSay([said containsObject:@"What: Transfer"] && [said containsObject:@"Moved: 5"] && [said containsObject:@"From: Main / Default"]
              && [said containsObject:@"To: Main / Shelf A"] && !ofTransfer.order,
          [NSString stringWithFormat:@"the transfer's move opens itself: what, how many, from, to (%@)", [said componentsJoinedByString:@"; "]]);
    NSUInteger moveRow = [[card moveRows] count] ? 0 : NSNotFound;
    UIViewController *firstMove = moveRow == NSNotFound ? nil : [card openMoveAt:moveRow];
    LBSay(firstMove != nil, @"a row of the item's Moves opens a screen");

    LBSync(store, @"stock synced");
    NSDictionary *boltThere = LBServerHas([NSString stringWithFormat:@"StockItems(%@)", LBKey(bolt.id)]);
    NSDictionary *shipments = LBServerHas([NSString stringWithFormat:@"SaleOrders(%@)/Shipments", LBKey(sale.id)]);
    NSDictionary *counts = LBServerHas([NSString stringWithFormat:@"StockCounts(%@)", LBKey(count.id)]);
    LBSay(LBSame(boltThere[@"TotalQuantity"], @"16") && [shipments[@"value"] count] == 2 && counts != nil,
          [NSString stringWithFormat:@"the server has it all: 16 bolts, two shipments, the count (%@)", boltThere[@"TotalQuantity"]]);
    LBSay([store pendingCount] == 0 && store.issues.count == 0 && [store pendingConflicts].count == 0,
          [NSString stringWithFormat:@"nothing waits, nothing refused (%@)", [[store.issues valueForKey:@"message"] componentsJoinedByString:@"; "]]);

    [self purchaseAndUnitStepsOf:catalog orders:orders items:items];

    LBStockSettingsViewController *settings = [tabs tabNamed:@"Settings"];
    LBSay([[settings shownSections] containsObject:@"Logbook"], @"Settings offers the logbook");
    [app showLogbook:nil];
    LBSay(app.window.rootViewController == app.mainController && !app.stockController
              && ![[NSUserDefaults standardUserDefaults] stringForKey:LBModeDefaultsKey],
          @"the logbook again, and kept so");
    self.boltID = bolt.id;
    self.shelfID = shelf.id;
    self.catalogID = catalog.id;
}

/* Whether the sync sends two new objects that refer to each other: a
   service and the sale of its parts (ODataKit#61). Not yet: what the
   server has of them is checked once it does. */
static BOOL const LBSyncSendsCycles = NO;

/* A service's parts, on a phone of Anna's (a store of its own, so what it
   cannot send yet waits there): 2 bolts of the stock steps' Shelf A used,
   shipped as it is saved, to the Golf's owner; more than Shelf A holds,
   refused. Anna's contact in the catalog is made at the server, as the
   desktop would: one made on a phone with its customer is the same cycle. */
- (void)partsSteps {
    NSString *email = @"anna@example.org";
    NSString *ofCatalog = [NSString stringWithFormat:@"Catalogs(%@)", LBKey(_catalogID)];
    NSUUID *annaID = [NSUUID UUID];
    NSInteger made = LBAsk(@"POST", @"Contacts", @{ @"Id": LBKey(annaID), @"ContactName": @"Anna", @"Catalog@odata.bind": ofCatalog,
                                                    @"User@odata.bind": [NSString stringWithFormat:@"Users('%@')", email] }, NULL);
    NSInteger customer = LBAsk(@"POST", @"Customers", @{ @"Id": LBKey([NSUUID UUID]), @"Catalog@odata.bind": ofCatalog,
                                                         @"Contact@odata.bind": [NSString stringWithFormat:@"Contacts(%@)", LBKey(annaID)] }, NULL);
    LBSay(made == 201 && customer == 201, @"Anna a customer in the catalog, at the server");
    NSURL *other = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                                               [NSString stringWithFormat:@"lb-selftest-parts-%@", [NSProcessInfo processInfo].globallyUniqueString]]
                              isDirectory:YES];
    NSError *error = nil;
    LBLocalStore *phone = [[LBLocalStore alloc] initWithDirectory:other modelURL:nil error:&error];
    phone.email = email;
    phone.serviceRoot = LBRoot;
    LBSync(phone, @"her other phone syncs");
    LBPhone *hers = [[LBPhone alloc] initWithStore:phone];
    /* The Golf: not the generator, which comes first by name. */
    for (Vehicle *each in [hers vehicles]) {
        if ([each.vehicleName isEqualToString:@"Golf"]) hers.vehicle = each;
    }
    StockItem *bolts = LBFetchID(phone, [StockItem class], _boltID);
    Location *shelfA = LBFetchID(phone, [Location class], _shelfID);

    LBRecordFormViewController *form = [[LBRecordFormViewController alloc]
        initWithObject:[LBRecordFormViewController newRecordOfKind:@"Service" phone:hers] phone:hers];
    [form enter:@"Garage Müller" intoField:@"Garage"];
    [form enter:@"149000" intoField:@"Odometer"];
    form.partsLocation = shelfA;
    NSArray *problems = nil;
    LBSay([form usePart:bolts quantity:[NSDecimalNumber decimalNumberWithString:@"2"] problems:&problems]
              && [[form partRows] isEqualToArray:@[ @"2 × Bolt, from Main / Shelf A" ]],
          [NSString stringWithFormat:@"a service uses 2 bolts of Shelf A (%@)", [[form partRows] componentsJoinedByString:@"; "] ?: problems]);
    BOOL saved = [form saveIgnoringWarnings:YES];
    SaleOrder *sale = ((Service *)form.object).lb_partsSale;
    LBSay(saved && sale.shipments.count == 1 && LBSame(bolts.totalQuantity, @"14") && [sale.customer.contact.contactName isEqualToString:@"Anna"],
          [NSString stringWithFormat:@"saved: shipped as it was, to Anna; 14 bolts left (%@)", [form.problems componentsJoinedByString:@"; "]]);
    if (LBSyncSendsCycles) {
        LBSync(phone, @"synced");
        NSDictionary *shipments = LBServerHas([NSString stringWithFormat:@"SaleOrders(%@)/Shipments", LBKey(sale.id)]);
        NSDictionary *boltThere = LBServerHas([NSString stringWithFormat:@"StockItems(%@)", LBKey(_boltID)]);
        LBSay([shipments[@"value"] count] == 1 && LBSame(boltThere[@"TotalQuantity"], @"14") && [phone pendingCount] == 0 && phone.issues.count == 0,
              [NSString stringWithFormat:@"the server has the service's parts shipped: 14 bolts (%@; %@)", boltThere[@"TotalQuantity"],
                                         [[phone.issues valueForKey:@"message"] componentsJoinedByString:@"; "]]);
    }

    LBSay([form setUsed:[NSDecimalNumber one] ofPart:0 problems:&problems] && [[form partRows] isEqualToArray:@[ @"1 × Bolt, from Main / Shelf A" ]]
              && [form saveIgnoringWarnings:YES] && LBSame(bolts.totalQuantity, @"15")
              && [[sale.customerReturns.anyObject returnReason] isEqualToString:@"Not used"],
          [NSString stringWithFormat:@"1 used after all: saved, one back on the shelf, not used; 15 bolts (%@)",
                                     [(problems ?: form.problems) componentsJoinedByString:@"; "]]);

    form = [[LBRecordFormViewController alloc] initWithObject:[LBRecordFormViewController newRecordOfKind:@"Service" phone:hers] phone:hers];
    [form enter:@"Garage Müller" intoField:@"Garage"];
    [form enter:@"149500" intoField:@"Odometer"];
    form.partsLocation = shelfA;
    [form usePart:bolts quantity:[NSDecimalNumber decimalNumberWithString:@"5"] problems:&problems];
    LBSay(![form saveIgnoringWarnings:YES] && [[form.problems componentsJoinedByString:@" "] containsString:@"holds 1"],
          [NSString stringWithFormat:@"5 bolts of the one left on Shelf A: refused at saving (%@)", [form.problems componentsJoinedByString:@"; "]]);
    [phone.context rollback];
    [[NSFileManager defaultManager] removeItemAtURL:other error:NULL];
}

@end

/* The phone's logbook and stock, as its user works in them. */
@interface LBiOSAppTests : LBiOSTestCase
@end

@implementation LBiOSAppTests

/* Signed in, with no sign-in, as an email; the HIG's bars; the first sync. */
- (void)testSigningIn {
    LBiOSAppDelegate *app = self.app;
    /* Signed in: a server with no sign-in, as the user's email. */
    LBSignInViewController *signIn = app.signInController;
    LBSay(signIn != nil, @"the sign-in shows first");
    signIn.serverText = LBRoot.absoluteString;
    signIn.emailText = @"Anna@Example.org";
    [signIn connect:nil];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!app.mainController && [until timeIntervalSinceNow] > 0) LBSpin(0.1);
    LBMainViewController *main = app.mainController;
    LBSay(main != nil, [NSString stringWithFormat:@"signed in, with no sign-in, as an email (%@)", signIn.status]);
    if (!main) return;
    /* The HIG's: Log is the navigation bar's +, on each tab (no button
       floating over the tab bar); the lists' sync status is their refresh
       control's title, the prompt only for a failed sync. */
    BOOL plusOnEach = YES;
    for (UINavigationController *tab in [main.viewControllers subarrayWithRange:NSMakeRange(0, 3)]) {
        UIBarButtonItem *add = tab.viewControllers.firstObject.navigationItem.rightBarButtonItem;
        plusOnEach = plusOnEach && add && add.target == main && [NSStringFromSelector(add.action) isEqualToString:@"log:"];
    }
    UIViewController *ordersTab = ((UINavigationController *)main.viewControllers[3]).viewControllers.firstObject;
    [ordersTab loadViewIfNeeded];
    UIBarButtonItem *newOrder = ordersTab.navigationItem.rightBarButtonItem;
    BOOL floating = NO;
    for (UIView *view in main.view.subviews) floating = floating || ([view isKindOfClass:[UIButton class]] && !view.isHidden);
    LBSay(plusOnEach && !floating && [NSStringFromSelector(newOrder.action) isEqualToString:@"newWorkOrder:"],
          @"Log is the navigation bar's + on the asset's tabs, New Work Order Work Orders' +, nothing floating over the tab bar");
    LBLocalStore *store = app.store;
    LBSettle(store);
    LBSync(store, @"the first sync");
    LBSay([store.user.email isEqualToString:@"anna@example.org"], @"the user is the email's");
    NSFetchRequest *units = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([DistanceUnit class])];
    LBSay([store.context countForFetchRequest:units error:NULL] >= 2, @"the units came down");

}

/* A vehicle added, the rule it breaks said at its field; a generator, metered in hours. */
- (void)testAddingAssets {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    /* A vehicle added: the owner's. */
    LBVehicleViewController *vehicleTab = (LBVehicleViewController *)((UINavigationController *)main.viewControllers[2]).topViewController;
    main.selectedIndex = 2;
    LBSay(![[vehicleTab shownSections] containsObject:@"Sharing"], @"no vehicle: nothing to share");
    [vehicleTab addVehicle:nil];
    LBRecordFormViewController *form = [self presentedFormOver:vehicleTab];
    LBSay(form != nil, @"Add a Vehicle shows its form");
    [form enter:@"Golf" intoField:@"Name"];
    [form enter:@"Volkswagen" intoField:@"Make"];
    [form enter:@"Golf VII" intoField:@"Model"];
    [form enter:@"2016" intoField:@"Year"];
    /* A car of no fuel: the rule it breaks under its field, its title
       after a ✱ (LBRuleIssues: required while the rule holds). */
    [form enter:@"" intoField:@"Fuel"];
    LBSay([form issuesOfField:@"Fuel"].count > 0 && [[form shownTitleOf:@"Fuel"] isEqualToString:[NSString stringWithFormat:@"%C Fuel", (unichar)NSAttachmentCharacter]],
          [NSString stringWithFormat:@"no fuel: said under Fuel, its title after a ✱ (%@, %@)", [form shownTitleOf:@"Fuel"],
                                     [form issuesOfField:@"Fuel"]]);
    [form enter:@"Petrol" intoField:@"Fuel"];
    LBSay([form issuesOfField:@"Fuel"].count == 0 && [[form shownTitleOf:@"Fuel"] isEqualToString:@"Fuel"], @"given a fuel: nothing said");
    [form save:nil];
    LBSpin(1);
    Vehicle *golf = app.phone.vehicle;
    LBSay([golf.vehicleName isEqualToString:@"Golf"] && golf.owner == store.user && !vehicleTab.presentedViewController,
          @"saved, chosen, the user's");
    LBSay([vehicleTab showsSharing] && [[vehicleTab shownSections] containsObject:@"Sharing"], @"its owner is offered sharing");
    NSArray *golfRows = [vehicleTab shownAssetRows];
    LBSay([golfRows containsObject:@"Year: 2016"]
              && ([golfRows containsObject:@"Meter: km"] || [golfRows containsObject:@"Meter: mi"])
              && [golfRows.lastObject isEqualToString:@"Add an Asset…"],
          [NSString stringWithFormat:@"its page: its year, its meter a distance; Add an Asset… (%@)", [golfRows componentsJoinedByString:@" | "]]);

    /* An asset that is no vehicle: a generator, metered in hours. */
    [vehicleTab addOtherAsset:nil];
    form = [self presentedFormOver:vehicleTab];
    LBSay([[form fieldTitles] isEqualToArray:@[ @"Name", @"Make", @"Model", @"Class", @"Serial", @"Meter", @"Fuel" ]],
          [NSString stringWithFormat:@"Other Asset shows its form: class, serial, meter; no year (%@)", [[form fieldTitles] componentsJoinedByString:@", "]]);
    [form enter:@"Generator" intoField:@"Name"];
    [form enter:@"Honda" intoField:@"Make"];
    [form enter:@"EU22i" intoField:@"Model"];
    [form enter:@"EAJJ-1234567" intoField:@"Serial"];
    [form enter:@"Petrol" intoField:@"Fuel"];
    [form save:nil];
    LBSpin(1);
    Asset *generator = app.phone.vehicle;
    NSArray *generatorRows = [vehicleTab shownAssetRows];
    LBSay([generator.vehicleName isEqualToString:@"Generator"] && !generator.lb_isVehicle && [generatorRows containsObject:@"Meter: h"]
              && [generatorRows containsObject:@"Serial: EAJJ-1234567"] && ![[generatorRows componentsJoinedByString:@"|"] containsString:@"Year"],
          [NSString stringWithFormat:@"saved, chosen; its page: Serial, Meter h, no Year (%@)", [generatorRows componentsJoinedByString:@" | "]]);
    LBRecordFormViewController *failure = (LBRecordFormViewController *)[main logKind:@"Failure"];
    LBSpin(0.8);
    [failure enter:@"61" intoField:@"Reading"];
    LBSay([[failure fieldTitles] containsObject:@"Reading"] && ![[failure fieldTitles] containsObject:@"Odometer"]
              && [((Event *)failure.object).mileageDistanceUnit.code isEqualToString:@"h"],
          [NSString stringWithFormat:@"its failure's Reading, in h (%@)", [[failure fieldTitles] componentsJoinedByString:@", "]]);
    [failure cancel:nil];
    LBSpin(0.5);
    app.phone.vehicle = golf;
    /* The generator's save syncs: let that end, so that sync turned off
       next has nothing under way. */
    LBSettle(store);

}

/* A fill-up logged with sync off, sent once it is on. */
- (void)testFillUpOffline {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    /* A fill-up, offline: first and fastest. */
    LBSay([[LBMainViewController loggedKinds].firstObject isEqualToString:@"FillUp"], @"the + offers a fill-up first");
    [vehicleTab setSyncOn:NO];
    main.selectedIndex = 0;
    form = (LBRecordFormViewController *)[main logKind:@"FillUp"];
    LBSpin(0.8);
    LBSay([[form fieldTitles] isEqualToArray:@[ @"When", @"Odometer", @"Volume", @"Cost", @"Full tank", @"Station", @"Note" ]],
          [NSString stringWithFormat:@"its form: %@", [[form fieldTitles] componentsJoinedByString:@", "]]);
    [form enter:@"148000" intoField:@"Odometer"];
    [form enter:@"40.5" intoField:@"Volume"];
    [form enter:@"68.40" intoField:@"Cost"];
    [form enter:@"Shell" intoField:@"Station"];
    [form save:nil];
    LBSpin(1);
    FillUp *fillUp = (FillUp *)form.object;
    LBSay(!main.presentedViewController && !fillUp.isInserted && fillUp.managedObjectContext,
          [NSString stringWithFormat:@"saved, offline (%@)", [form.problems componentsJoinedByString:@"; "]]);
    LBSay(fillUp.mileageDistanceUnit && fillUp.mileageDistanceUnit == store.user.distanceUnit
              && fillUp.volumeVolumeUnit && fillUp.volumeVolumeUnit == store.user.volumeUnit
              && store.user.currency.length && [fillUp.totalCurrency isEqualToString:store.user.currency] && fillUp.driver == store.user,
          [NSString stringWithFormat:@"in the user's units and currency, the phone's taken at the first sync (%@), by the user, now",
                                     fillUp.totalCurrency]);
    LBTimelineViewController *timeline = (LBTimelineViewController *)((UINavigationController *)main.viewControllers[0]).topViewController;
    LBSay([[timeline shownRows].firstObject hasSuffix:@": Fill-up"], [NSString stringWithFormat:@"the timeline has it (%@)", [timeline shownRows]]);
    LBSay([store pendingCount] > 0 && [store.status hasPrefix:@"Sync is off"], [NSString stringWithFormat:@"it waits (%@)", store.status]);
    LBSay(!LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)]), @"the server has none of it yet");
    [vehicleTab setSyncOn:YES];
    LBSettle(store);
    NSDictionary *there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)]);
    LBSay([there[@"@odata.type"] hasSuffix:@"FillUp"] && [there[@"Station"] isEqual:@"Shell"] && [store pendingCount] == 0,
          [NSString stringWithFormat:@"sync on: it reached the server (%@, %lu waiting)", there[@"Station"], (unsigned long)[store pendingCount]]);

    (void)golf;
}

/* A service of a schedule's task closing its reminder here, the server agreeing; a reminder moved. */
- (void)testReminderClosedByAService {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    FillUp *fillUp = [self logFillUp];
    /* A schedule's reminder closed by a service: here, and the server agrees. */
    Schedule *oil = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Schedule class]) inManagedObjectContext:store.context];
    oil.vehicle = golf;
    oil.enteredBy = store.user;
    oil.task = @"Oil change";
    oil.intervalQuantity = [NSDecimalNumber decimalNumberWithString:@"15000"];
    oil.intervalDistanceUnit = fillUp.mileageDistanceUnit;
    oil.duration = 12;
    oil.id = [NSUUID UUID];
    NSError *error = nil;
    Reminder *first = [oil lb_startFrom:nil mileage:nil unit:nil by:store.user at:LBNow() error:&error];
    LBSay(first && [store save:&error], [NSString stringWithFormat:@"an oil change every 15000 km or 12 months (%@)", error.localizedDescription]);
    LBSync(store, @"synced");
    LBSpin(1);
    form = (LBRecordFormViewController *)[main logKind:@"Service"];
    LBSpin(0.8);
    [form enter:@"Garage Müller" intoField:@"Garage"];
    [form enter:@"148500" intoField:@"Odometer"];
    [form addItemTask:@"Oil change" cost:[NSDecimalNumber decimalNumberWithString:@"89.90"]];
    LBSay([form saveIgnoringWarnings:YES], [NSString stringWithFormat:@"a service of an oil change saved (%@)", [form.problems componentsJoinedByString:@"; "]]);
    [main dismissViewControllerAnimated:NO completion:nil];
    Service *service = (Service *)form.object;
    LBSay(first.event == service && first.doneAt, @"the reminder closed by it, on the phone");
    NSUUID *nextID = LBNamedUUID([@"next of " stringByAppendingString:LBKey(first.id)]);
    LBSay([first.lb_nextReminder.id isEqual:nextID] && first.lb_nextReminder.lb_isOpen, @"the next made, named by it");
    LBRemindersViewController *reminders = (LBRemindersViewController *)((UINavigationController *)main.viewControllers[1]).topViewController;
    main.selectedIndex = 1;
    LBSpin(0.5);
    NSArray *rows = [reminders shownRows];
    LBSay(rows.count == 2 && [rows[0] isEqual:@"Oil change — Open"] && [rows[1] hasPrefix:@"Oil change — Done"] && [rows[1] hasSuffix:@"by Service"],
          [NSString stringWithFormat:@"Reminders: the open first, the done by what (%@)", [rows componentsJoinedByString:@"; "]]);
    LBSync(store, @"synced");
    NSDictionary *closed = LBServerHas([NSString stringWithFormat:@"Records(%@)/Default.Reminder/Event", LBKey(first.id)]);
    LBSay([[closed[@"Id"] lowercaseString] isEqual:LBKey(service.id)], [NSString stringWithFormat:@"the server has it closed by the service (%@)", closed[@"Id"]]);
    NSDictionary *next = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(nextID)]);
    LBSay(next != nil && next[@"DoneAt"] == [NSNull null], @"and the same next reminder, open, by its id");
    LBSay([store pendingCount] == 0 && store.issues.count == 0 && [store pendingConflicts].count == 0,
          @"nothing waits, nothing refused, no conflict of what both made alike");

    /* Moved to another day. */
    NSArray *problems = nil;
    Reminder *open = [reminders shownReminders].firstObject;
    NSDate *later = [open.dueDate dateByAddingTimeInterval:30 * 86400];
    LBSay([reminders reschedule:open toDate:later mileage:nil note:@"away" ignoringWarnings:NO problems:&problems warnings:NULL] && [open.dueDate isEqual:later],
          [NSString stringWithFormat:@"a reminder moved (%@)", [problems componentsJoinedByString:@"; "]]);

    (void)vehicleTab;
}

/* A reminder of the maker's plan moved, then cancelled: warned of before it is saved (Go Back keeps it as it
   was), saved with Save Anyway. */
- (void)testPlanReminderWarned {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    PlanTask *check = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([PlanTask class]) inManagedObjectContext:store.context];
    check.id = [NSUUID UUID];
    check.stockItem = golf.stockUnit.stockItem;
    check.task = @"Brake check";
    check.duration = 6;
    NSError *error = nil;
    LBSay(check.stockItem && [store save:&error], [NSString stringWithFormat:@"the maker's plan: a brake check every 6 months (%@)", error.localizedDescription]);
    Reminder *due = nil;
    for (Schedule *schedule in check.schedules) {
        if (schedule.vehicle == golf && !schedule.endedOn) due = schedule.lb_openReminder;
    }
    LBSay(due != nil, @"the Golf follows it: its reminder open");
    LBRemindersViewController *reminders = (LBRemindersViewController *)((UINavigationController *)main.viewControllers[1]).topViewController;
    main.selectedIndex = 1;
    LBSpin(0.5);
    NSDate *was = due.dueDate;
    NSDate *later = [was dateByAddingTimeInterval:30 * 86400];
    NSArray *problems = nil, *warnings = nil;
    BOOL moved = [reminders reschedule:due toDate:later mileage:nil note:@"away" ignoringWarnings:NO problems:&problems warnings:&warnings];
    LBSay(!moved && warnings.count && !problems.count && [due.dueDate isEqual:was] && !store.context.hasChanges,
          [NSString stringWithFormat:@"moved: warned of first, nothing changed (%@)", [warnings componentsJoinedByString:@"; "]]);
    moved = [reminders reschedule:due toDate:later mileage:nil note:@"away" ignoringWarnings:YES problems:&problems warnings:NULL];
    LBSay(moved && [due.dueDate isEqual:later] && !store.context.hasChanges,
          [NSString stringWithFormat:@"Save Anyway: moved, saved (%@)", [problems componentsJoinedByString:@"; "]]);
    warnings = nil;
    BOOL cancelled = [reminders cancel:due ignoringWarnings:NO problems:&problems warnings:&warnings];
    LBSay(!cancelled && warnings.count && due.lb_isOpen, [NSString stringWithFormat:@"cancelled: warned of first, still open (%@)", [warnings componentsJoinedByString:@"; "]]);
    cancelled = [reminders cancel:due ignoringWarnings:YES problems:&problems warnings:NULL];
    LBSay(cancelled && !due.lb_isOpen, [NSString stringWithFormat:@"Save Anyway: cancelled (%@)", [problems componentsJoinedByString:@"; "]]);
}

/* Work orders on the phone: the Work Orders and Calendar tabs; one made of the Golf, planned for tomorrow and done
   at 30000 km with its task, each step submitted to its open task, the server's process going on to close it; on the
   calendar on its planned day while open; the Assets chosen narrowing both tabs. */
- (void)testWorkOrders {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    NSArray *titles = [main.viewControllers valueForKeyPath:@"tabBarItem.title"];
    LBSay([titles isEqualToArray:@[ @"Timeline", @"Reminders", @"Asset", @"Work Orders", @"Calendar" ]],
          [NSString stringWithFormat:@"the tabs, Work Orders and Calendar after the asset's (%@)", [titles componentsJoinedByString:@", "]]);
    LBWorkOrdersViewController *orders = (LBWorkOrdersViewController *)((UINavigationController *)main.viewControllers[3]).topViewController;
    LBMaintenanceCalendarViewController *calendar =
        (LBMaintenanceCalendarViewController *)((UINavigationController *)main.viewControllers[4]).topViewController;
    main.selectedIndex = 3;
    LBSpin(0.5);
    NSArray *problems = nil;
    Service *nothing = [orders createWorkOrderOfAsset:golf title:@"  " type:nil problems:&problems];
    LBSay(!nothing && [[problems componentsJoinedByString:@" "] containsString:@"Say what the work is for"],
          [NSString stringWithFormat:@"nothing said of the work: not made (%@)", [problems componentsJoinedByString:@"; "]]);
    /* New Work Order's form: each field's hint in the note under it; what
       the work is for left out, said there in its place, in red. */
    LBNewWorkOrderViewController *raise = [[LBNewWorkOrderViewController alloc] initWithPhone:self.app.phone asset:golf];
    [raise loadViewIfNeeded];
    LBFormRows *fields = raise.formRows;
    NSUInteger work = [fields.elements indexOfObject:@"title"];
    LBSay(work != NSNotFound && [fields hintOf:work].length && [[fields noteOf:work] isEqualToString:[fields hintOf:work]]
              && [fields rowOfField:work + 1] == [fields rowOfField:work] + 2,
          [NSString stringWithFormat:@"New Work Order: Work's hint under it (%@)", [fields noteOf:work]]);
    NSUInteger required = 0;
    for (NSUInteger field = 0; field < fields.elements.count; field++) {
        UITableViewCell *cell = LBValueCell(@"", nil);
        [fields styleTitleOf:cell field:field];
        NSAttributedString *title = cell.textLabel.attributedText;
        __block BOOL marked = NO;
        [title enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0, title.length) options:0
                       usingBlock:^(id value, NSRange range, BOOL *stop) { if (value && range.location == 0) marked = YES; }];
        if ([fields isRequired:field]) required++;
        LBSay(marked == [fields isRequired:field] && ![cell.textLabel.text containsString:@"*"],
              [NSString stringWithFormat:@"New Work Order: a ✱ before %@ exactly when it is required, no \" *\"", cell.textLabel.text]);
    }
    LBSay(required > 0, @"New Work Order: some field required");
    raise.workText = @"  ";
    [raise create:nil];
    LBSpin(0.3);
    LBSay([[fields noteOf:work] containsString:@"Say what the work is for"] && [fields issuesOf:work].count == 1,
          [NSString stringWithFormat:@"nothing said of the work: said under Work (%@)", [fields noteOf:work]]);
    Service *order = [orders createWorkOrderOfAsset:golf title:@"Wipers smear" type:nil problems:&problems];
    LBSay(order && [order.workState isEqual:LBWorkDraft] && [[orders shownRows].firstObject hasPrefix:@"Wipers smear — "],
          [NSString stringWithFormat:@"made, a draft, listed open (%@; %@)", [orders shownRows], [problems componentsJoinedByString:@"; "]]);
    if (!order) return;
    LBWorkOrderViewController *page = (LBWorkOrderViewController *)[orders showOrder:order];
    LBSpin(0.5);
    NSArray *rows = [page shownRows];
    LBSay([rows containsObject:@"State: Draft"] && [rows containsObject:@"Plan…"] && ![rows containsObject:@"Do the Work…"],
          [NSString stringWithFormat:@"its page: a draft, Plan… offered, not Do (%@)", rows]);
    LBPlanWorkOrderViewController *plan = (LBPlanWorkOrderViewController *)[page plan:nil];
    NSDate *tomorrow = LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], [NSTimeZone localTimeZone].name);
    plan.plannedDay = tomorrow;
    BOOL waiting = YES;
    LBSay([plan submitWithProblems:&problems waiting:&waiting] && !waiting,
          [NSString stringWithFormat:@"Plan the work submitted to its task (%@)", [problems componentsJoinedByString:@"; "]]);
    NSDictionary *there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(order.id)]);
    NSDateFormatter *iso = [[NSDateFormatter alloc] init];
    iso.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    iso.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    iso.dateFormat = @"yyyy-MM-dd";
    LBSay([there[@"WorkState"] isEqual:@"Planned"] && [there[@"PlannedDate"] hasPrefix:[iso stringFromDate:tomorrow]],
          [NSString stringWithFormat:@"the server has it planned for tomorrow (%@, %@)", there[@"WorkState"], there[@"PlannedDate"]]);
    calendar.month = tomorrow;
    LBSay([[calendar shownRows] containsObject:[NSString stringWithFormat:@"%@ %@: Wipers smear (Work order)", LBDayText(tomorrow), golf.lbTitle]],
          [NSString stringWithFormat:@"on the calendar on its planned day (%@)", [calendar shownRows]]);
    LBSay([[page shownRows] containsObject:@"Do the Work…"], [NSString stringWithFormat:@"planned: Do offered (%@)", [page shownRows]]);
    LBDoWorkOrderViewController *doing = (LBDoWorkOrderViewController *)[page doWork:nil];
    doing.reading = @"30000";
    doing.tasks = @[ @"New wiper blades" ];
    doing.costs = @[ @"25" ];
    LBSay([doing submitWithProblems:&problems waiting:&waiting] && !waiting,
          [NSString stringWithFormat:@"Do the work submitted to its task (%@)", [problems componentsJoinedByString:@"; "]]);
    for (int i = 0; i < 40; i++) {
        there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(order.id)]);
        if ([there[@"WorkState"] isEqual:@"Closed"]) break;
        LBSpin(0.25);
    }
    LBSay([there[@"WorkState"] isEqual:@"Closed"] && [[there[@"MileageQuantity"] description] hasPrefix:@"30000"],
          [NSString stringWithFormat:@"done at 30000: closed by its process, at the server (%@, %@)", there[@"WorkState"], there[@"MileageQuantity"]]);
    LBSettle(store);
    orders.state = 0;
    BOOL gone = ![orders.orders containsObject:order];
    orders.state = 1;
    LBSay(gone && [orders.orders containsObject:order], @"no longer open; listed as done");

    /* The assets chosen in the picker: searched, the Golf ticked, Choose. */
    LBAssetFilterViewController *picker = [[LBAssetFilterViewController alloc] initWithPhone:app.phone];
    [picker loadViewIfNeeded];
    [picker searchFor:@"gol"];
    BOOL listed = [picker.tableView numberOfRowsInSection:0] == 1;
    [picker tick:golf];
    [picker choose:nil];
    LBSay(listed && [app.phone.chosenAssets isEqualToArray:@[ golf ]] && [[app.phone shownAssets] isEqualToArray:@[ golf ]]
              && [orders.orders containsObject:order],
          @"the picker: searched, the Golf ticked, Choose: its work orders");
    picker = [[LBAssetFilterViewController alloc] initWithPhone:app.phone];
    [picker loadViewIfNeeded];
    BOOL ticked = [picker.ticked isEqualToArray:@[ golf ]];
    [picker clear:nil];
    [picker choose:nil];
    LBSay(ticked && !app.phone.chosenAssets && [app.phone shownAssets].count == [app.phone vehicles].count,
          @"the picker again: the Golf ticked; Clear, Choose: all again");
    (void)store;
}

/* A crew's work on the phone: a place of the user's (kept by them), the
   Golf installed at it and tagged; a job with an order of the Golf. The app
   opens on Areas: the place, its asset and open order, the job; the job's
   checklist; its label scanned there and from Areas, the order shown; a
   tag of no asset said; the place chosen, its assets' work orders. */
/* Work asked for: New Request's form (nothing said: said under What), the
   request listed, turned down, asked again, made a work order; then a unit
   of a job put off; an asset's details, by its class. */
- (void)testRequestsAndDetails {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBWorkOrdersViewController *orders = (LBWorkOrdersViewController *)((UINavigationController *)main.viewControllers[3]).topViewController;
    main.selectedIndex = 3;
    LBSpin(0.5);
    LBRequestsViewController *list = (LBRequestsViewController *)[orders showRequests:nil];
    LBSpin(0.5);
    LBNewRequestViewController *form = [[LBNewRequestViewController alloc] initWithPhone:app.phone asset:golf];
    [form loadViewIfNeeded];
    NSUInteger what = [form.formRows.elements indexOfObject:@"title"];
    form.what = @"  ";
    LBSay(![form ask:nil] && [form.formRows issuesOf:what].count == 1 && !store.context.hasChanges,
          [NSString stringWithFormat:@"asked for nothing: said under What (%@)", [form.formRows noteOf:what]]);
    form.what = @"Mirror cracked";
    form.note = @"The left one";
    /* What the form itself refuses: its reason, not only "Not saved.". */
    form.priority = @"Soon";
    NSArray *refused = nil;
    LBSay(![form askWithProblems:&refused] && refused.count && ![refused.firstObject isEqual:@"Not saved."] && !store.context.hasChanges
              && [form.formRows issuesOf:[form.formRows.elements indexOfObject:@"priority"]].count,
          [NSString stringWithFormat:@"no such priority: why, under Priority (%@)", [refused componentsJoinedByString:@"; "]]);
    form.priority = @"Urgent";
    refused = nil;
    WorkRequest *request = [form askWithProblems:&refused];
    LBSync(store, @"synced");
    LBSay(request && [[list shownRows] isEqualToArray:@[ @"Mirror cracked — Golf · Urgent · Open" ]],
          [NSString stringWithFormat:@"asked: listed open (%@; of %@; refused: %@)", [list shownRows], [[app.phone shownAssets] valueForKey:@"lbTitle"],
                                     [refused componentsJoinedByString:@"; "]]);
    if (!request) return;
    NSDictionary *there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(request.id)]);
    LBSay([there[@"Title"] isEqual:@"Mirror cracked"] && [there[@"Priority"] isEqual:@"Urgent"], [NSString stringWithFormat:@"the server has it (%@)", there[@"Title"]]);
    LBRequestViewController *page = (LBRequestViewController *)[list showRequest:request];
    LBSpin(0.5);
    LBSay([[page shownRows] containsObject:@"Make Work Order…"] && [[page shownRows] containsObject:@"Turn Down"] && [[page shownRows] containsObject:@"Note: The left one"],
          [NSString stringWithFormat:@"its page: the owner's to decide (%@)", [page shownRows]]);
    [page turnDown:nil];
    LBSay(request.turnedDownOn && [[page shownRows] containsObject:@"Ask Again"] && ![[page shownRows] containsObject:@"Turn Down"], @"turned down: to ask again only");
    [page askAgain:nil];
    LBWorkOrderViewController *made = (LBWorkOrderViewController *)[page makeWorkOrder:nil];
    LBSpin(0.8);
    LBSay(made && made.order == request.service && [made.order.title isEqual:@"Mirror cracked"] && [made.order.workState isEqual:LBWorkDraft]
              && [made.navigationController.topViewController isKindOfClass:[LBPlanWorkOrderViewController class]],
          [NSString stringWithFormat:@"made a work order, a draft, Plan over its page (%@, %@, %@; %@)", made.order.title, made.order.workState,
                                     made.order == request.service ? @"the request's" : @"not the request's", made.navigationController.viewControllers]);
    if (!made) return;
    LBSay(![[made shownRows] containsObject:@"Put Off…"], @"in no job: not put off");

    /* In a job, put off to ten days on. */
    Job *job = [Job lb_newEnteredBy:store.user inContext:store.context];
    job.title = @"Mirrors";
    made.order.job = job;
    NSError *error = nil;
    LBSay([store save:&error], [NSString stringWithFormat:@"in a job (%@)", error.localizedDescription]);
    LBSay([[made shownRows] containsObject:@"Put Off…"], [NSString stringWithFormat:@"in a job: Put Off… offered (%@)", [made shownRows]]);
    LBPutOffViewController *off = (LBPutOffViewController *)[made putOff:nil];
    off.day = LBDayIn([NSDate dateWithTimeIntervalSinceNow:10 * 86400], [NSTimeZone localTimeZone].name);
    NSArray *problems = nil;
    Service *again = [off putOffWithProblems:&problems];
    LBSync(store, @"synced");
    there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(made.order.id)]);
    NSDictionary *next = again ? LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(again.id)]) : nil;
    LBSay([there[@"WorkState"] isEqual:@"Cancelled"] && [next[@"WorkState"] isEqual:@"Planned"] && !again.job && request.service == again,
          [NSString stringWithFormat:@"put off: cancelled in the job, planned again on its own, the request's (%@, %@; %@)", there[@"WorkState"], next[@"WorkState"],
                                     [problems componentsJoinedByString:@"; "]]);

    /* Its class's details: a kind it is of. */
    if (!golf.lb_class) golf.lb_kind = @"Car";
    LBSay([golf.lb_class lb_addAttribute:@"Towing weight" unit:@"kg" error:&error] && [store save:&error],
          [NSString stringWithFormat:@"a detail of its class (%@)", error.localizedDescription]);
    LBVehicleViewController *asset = (LBVehicleViewController *)((UINavigationController *)main.viewControllers[2]).viewControllers.firstObject;
    [asset loadViewIfNeeded];
    LBSay([[asset shownAssetRows] containsObject:@"Towing weight: —"] && [[asset shownAssetRows] containsObject:@"Request Work…"],
          [NSString stringWithFormat:@"the Asset tab: it, with no value; work asked for there (%@)", [asset shownAssetRows]]);
    LBSay(![asset setDetail:@"Towing weight" to:@"lots" problems:&problems] && problems.count, @"not a number: refused");
    LBSay([asset setDetail:@"Towing weight" to:@"1500" problems:&problems] && golf.lb_details.firstObject.value.integerValue == 1500,
          [NSString stringWithFormat:@"1500 kg: saved (%@)", [asset shownAssetRows]]);
}

- (void)testAreasAndJobs {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    NSManagedObjectContext *context = store.context;
    User *user = store.user;
    LBSay(golf.stockUnit != nil, @"the Golf is a unit in stock");
    if (!golf.stockUnit) return;
    FunctionalLocation *yard = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([FunctionalLocation class])
                                                             inManagedObjectContext:context];
    yard.id = [NSUUID UUID];
    yard.placeName = @"Leipzig yard";
    yard.placeKind = @"Site";
    yard.keeper = user;
    Installation *installation = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Installation class])
                                                               inManagedObjectContext:context];
    installation.id = [NSUUID UUID];
    installation.vehicle = golf;
    installation.installedAt = yard;
    installation.timestamp = [NSDate dateWithTimeIntervalSinceNow:-60];
    installation.driver = user;
    installation.enteredBy = user;
    golf.stockUnit.assetTag = @"GOLF-01";
    Job *job = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Job class]) inManagedObjectContext:context];
    job.id = [NSUUID UUID];
    job.title = @"Oil service";
    job.enteredBy = user;
    job.maintenanceType = [MaintenanceType lb_defaultInContext:context];
    Service *order = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Service class]) inManagedObjectContext:context];
    order.id = [NSUUID UUID];
    order.vehicle = golf;
    order.job = job;
    order.title = @"Oil service";
    order.maintenanceType = job.maintenanceType;
    order.workState = LBWorkDraft;
    order.enteredBy = user;
    order.currency = @"EUR";
    NSError *error = nil;
    LBSay([store save:&error], [NSString stringWithFormat:@"the yard, the Golf installed and tagged, a job of it, saved (%@)", error.localizedDescription]);
    LBSync(store, @"synced");
    LBSay(golf.installedAt == yard && [golf.functionalLocations containsObject:yard], @"the Golf at the yard, and in it");

    /* Opened on them once the sync brought the yard (else now). */
    [main openOnAreas];
    UINavigationController *ordersTab = (UINavigationController *)main.viewControllers[3];
    LBAreasViewController *areas = (LBAreasViewController *)ordersTab.topViewController;
    LBSpin(0.5);
    LBSay(main.selectedIndex == 3 && [areas isKindOfClass:[LBAreasViewController class]] && ![main openOnAreas],
          [NSString stringWithFormat:@"the app on the user's areas, once: Work Orders, Areas over it (%@)", ordersTab.topViewController]);
    if (![areas isKindOfClass:[LBAreasViewController class]]) return;
    [areas reload];
    NSArray *rows = [areas shownRows];
    LBSay([rows containsObject:@"Leipzig yard — 1 asset · 1 open order"] && [rows containsObject:@"Job: Oil service — Not planned · 0 of 1 done"],
          [NSString stringWithFormat:@"Areas: the yard, its asset and open order; the job (%@)", rows]);
    LBJobViewController *page = (LBJobViewController *)[areas showJob:job];
    LBSpin(0.5);
    rows = [page shownRows];
    LBSay([rows containsObject:@"○ Golf — Leipzig yard · Draft"] && [rows containsObject:@"Done: 0 of 1 done"],
          [NSString stringWithFormat:@"the job: its unit not done yet, the yard (%@)", rows]);
    UIViewController *shown = [page scanned:@"GOLF-01"];
    LBSpin(0.8);
    LBSay([shown isKindOfClass:[LBWorkOrderViewController class]] && ordersTab.topViewController == shown,
          [NSString stringWithFormat:@"the Golf's label scanned in the job: its order shown (%@)", shown]);
    [ordersTab popViewControllerAnimated:NO];
    LBSay(![page scanned:@"NOPE-9"] && [page.lastSaid isEqual:@"No asset has the tag NOPE-9."], page.lastSaid ?: @"a tag of no asset: said");
    [ordersTab popToViewController:areas animated:NO];
    shown = [areas scanned:@"GOLF-01"];
    LBSpin(0.8);
    LBSay([shown isKindOfClass:[LBWorkOrderViewController class]] && ordersTab.topViewController == shown
              && [ordersTab.viewControllers[ordersTab.viewControllers.count - 2] isKindOfClass:[LBJobViewController class]],
          @"scanned from Areas: the order of its open job shown, over the job's page");
    [ordersTab popToViewController:areas animated:NO];
    LBSpin(0.3);
    [self placeLabelSteps:areas yard:yard golf:golf store:store];
    [ordersTab popToViewController:areas animated:NO];
    LBSpin(0.3);
    [areas choosePlace:yard];
    LBSpin(0.5);
    LBWorkOrdersViewController *orders = (LBWorkOrdersViewController *)ordersTab.viewControllers.firstObject;
    [orders reload];
    LBSay([app.phone.chosenAssets isEqualToArray:@[ golf ]] && [orders.orders containsObject:order] && ordersTab.topViewController == orders,
          [NSString stringWithFormat:@"the yard chosen: its asset chosen, its work orders shown (chosen %@, orders %@, top %@)",
                                     [[app.phone.chosenAssets valueForKey:@"vehicleName"] componentsJoinedByString:@", "],
                                     [[orders shownRows] componentsJoinedByString:@"; "], NSStringFromClass([ordersTab.topViewController class])]);

    /* Work at the yard, on no one asset: raised here, listed in Areas,
       planned, and done with no reading; closed by its process. */
    error = nil;
    Service *sweep = [LBWorkOrderSteps raiseWorkOrderAtPlace:yard title:@"Sweep the yard" type:nil store:store error:&error];
    LBSay(sweep && sweep.workPlace == yard && !sweep.vehicle, [NSString stringWithFormat:@"work at the yard raised (%@)", error.localizedDescription]);
    if (!sweep) return;
    LBSync(store, @"synced");
    areas = (LBAreasViewController *)[orders showAreas:nil];
    LBSpin(0.5);
    [areas reload];
    rows = [areas shownRows];
    LBSay([rows containsObject:@"Work: Sweep the yard — Leipzig yard · Draft"] && [rows containsObject:@"Leipzig yard — 1 asset · 2 open orders"],
          [NSString stringWithFormat:@"Areas: the yard's work, counted with its asset's (%@)", [rows componentsJoinedByString:@"; "]]);
    LBWorkOrderViewController *workPage = (LBWorkOrderViewController *)[areas showOrder:sweep];
    LBSpin(0.5);
    LBSay([[workPage shownRows] containsObject:@"At: Leipzig yard"] && [[workPage shownRows] containsObject:@"Plan…"],
          [NSString stringWithFormat:@"its page: at the yard, Plan… offered (%@)", [[workPage shownRows] componentsJoinedByString:@"; "]]);
    LBPlanWorkOrderViewController *plan = (LBPlanWorkOrderViewController *)[workPage plan:nil];
    plan.plannedDay = LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], [NSTimeZone localTimeZone].name);
    NSArray *problems = nil;
    BOOL waiting = YES;
    LBSay([plan submitWithProblems:&problems waiting:&waiting] && !waiting,
          [NSString stringWithFormat:@"its Plan the work submitted (%@)", [problems componentsJoinedByString:@"; "]]);
    NSDictionary *there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(sweep.id)]);
    LBSay([there[@"WorkState"] isEqual:@"Planned"], [NSString stringWithFormat:@"planned at the server (%@)", there[@"WorkState"]]);
    LBDoWorkOrderViewController *doing = (LBDoWorkOrderViewController *)[workPage doWork:nil];
    [doing loadViewIfNeeded];
    LBSay(doing.formRows.elements.count == 3 && ![doing.formRows.elements containsObject:@"mileageQuantity"],
          [NSString stringWithFormat:@"its Do the Work: no reading at a place (%@)", doing.formRows.elements]);
    doing.tasks = @[ @"Swept" ];
    doing.costs = @[ @"" ];
    LBSay([doing submitWithProblems:&problems waiting:&waiting] && !waiting,
          [NSString stringWithFormat:@"its Do the work submitted (%@)", [problems componentsJoinedByString:@"; "]]);
    for (int i = 0; i < 40; i++) {
        there = LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(sweep.id)]);
        if ([there[@"WorkState"] isEqual:@"Closed"]) break;
        LBSpin(0.25);
    }
    LBSay([there[@"WorkState"] isEqual:@"Closed"], [NSString stringWithFormat:@"done: closed by its process (%@)", there[@"WorkState"]]);
}

/* A record changed here and at the server, each way of settling the conflict. */
- (void)testConflicts {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    FillUp *fillUp = [self logFillUp];
    NSArray *problems = nil;
    /* Conflicts, each settled its way. */
    main.selectedIndex = 2;
    LBPendingConflict *conflict = [self conflictOn:fillUp field:@"Station" wire:@"Station" mine:@"Aral" theirs:@"Esso" vehicle:vehicleTab];
    LBConflictsViewController *conflicts = [[LBConflictsViewController alloc] initWithPhone:app.phone];
    [conflicts keepTheirs:conflict];
    LBSay([store pendingConflicts].count == 0 && [fillUp.station isEqualToString:@"Esso"], @"keep theirs: theirs it is");
    conflict = [self conflictOn:fillUp field:@"Note" wire:@"Note" mine:@"Tyres checked" theirs:@"Washed" vehicle:vehicleTab];
    LBSay([conflicts keepMine:conflict problems:&problems] && [fillUp.note isEqualToString:@"Tyres checked"],
          [NSString stringWithFormat:@"keep mine: mine written back (%@)", [problems componentsJoinedByString:@"; "]]);
    LBSettle(store);
    LBSay([LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)])[@"Note"] isEqual:@"Tyres checked"],
          @"and the server has mine");
    conflict = [self conflictOn:fillUp field:@"Station" wire:@"Station" mine:@"Aral" theirs:@"Total" vehicle:vehicleTab];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:conflicts];
    form = [conflicts editByHand:conflict];
    [form enter:@"Total, pump 4" intoField:@"Station"];
    LBSay([form saveIgnoringWarnings:YES] && [store pendingConflicts].count == 0, @"edited by hand: saved, settled");
    LBSettle(store);
    LBSay([LBServerHas([NSString stringWithFormat:@"Records(%@)", LBKey(fillUp.id)])[@"Station"] isEqual:@"Total, pump 4"],
          @"and the server has it");
    (void)navigation;

    (void)golf;
}

/* A receipt's photo, kept smaller, synced to the server. */
- (void)testReceiptPhoto {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    FillUp *fillUp = [self logFillUp];
    /* A receipt's photo, as one taken: kept smaller, synced with its record. */
    UIImage *photo = LBReceiptPhoto();
    LBSay(photo.size.width == 3024 && photo.size.height == 4032, @"a photo of a receipt, 3024 by 4032");
    form = [[LBRecordFormViewController alloc] initWithObject:fillUp phone:app.phone];
    [form imagePickerController:nil didFinishPickingMediaWithInfo:@{ UIImagePickerControllerOriginalImage: photo ?: [[UIImage alloc] init] }];
    LBSay([form saveIgnoringWarnings:YES], @"a receipt's photo attached");
    LBSettle(store);
    Attachment *receipt = fillUp.attachments.anyObject;
    UIImage *kept = receipt.content ? [UIImage imageWithData:receipt.content] : nil;
    LBSay(kept && MAX(kept.size.width * kept.scale, kept.size.height * kept.scale) == LBPhotoLongestSide
              && [receipt.fileName hasSuffix:@".jpg"],
          [NSString stringWithFormat:@"kept as a JPEG of %.0f by %.0f, %lu KB", kept.size.width * kept.scale, kept.size.height * kept.scale,
                                     (unsigned long)receipt.content.length / 1024]);
    NSDictionary *attached = LBServerHas([NSString stringWithFormat:@"Attachments(%@)", LBKey(receipt.id)]);
    NSData *served = [attached[@"Content"] isKindOfClass:[NSString class]] ? LBDataOfBase64URL(attached[@"Content"]) : nil;
    LBSay([served isEqualToData:receipt.content] && [store pendingCount] == 0,
          [NSString stringWithFormat:@"synced: the server has the photo (%lu bytes)", (unsigned long)served.length]);

    (void)golf; (void)vehicleTab;
}

/* The vehicle shared by its owner, its photo on the driver's phone; a driver offered no sharing. */
- (void)testSharing {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    FillUp *fillUp = [self logFillUp];
    NSError *error = nil;
    NSArray *problems = nil;
    /* A receipt's photo, as one taken: kept smaller, synced with its record. */
    UIImage *photo = LBReceiptPhoto();
    LBSay(photo.size.width == 3024 && photo.size.height == 4032, @"a photo of a receipt, 3024 by 4032");
    form = [[LBRecordFormViewController alloc] initWithObject:fillUp phone:app.phone];
    [form imagePickerController:nil didFinishPickingMediaWithInfo:@{ UIImagePickerControllerOriginalImage: photo ?: [[UIImage alloc] init] }];
    LBSay([form saveIgnoringWarnings:YES], @"a receipt's photo attached");
    LBSettle(store);
    Attachment *receipt = fillUp.attachments.anyObject;
    UIImage *kept = receipt.content ? [UIImage imageWithData:receipt.content] : nil;
    LBSay(kept && MAX(kept.size.width * kept.scale, kept.size.height * kept.scale) == LBPhotoLongestSide
              && [receipt.fileName hasSuffix:@".jpg"],
          [NSString stringWithFormat:@"kept as a JPEG of %.0f by %.0f, %lu KB", kept.size.width * kept.scale, kept.size.height * kept.scale,
                                     (unsigned long)receipt.content.length / 1024]);
    NSDictionary *attached = LBServerHas([NSString stringWithFormat:@"Attachments(%@)", LBKey(receipt.id)]);
    NSData *served = [attached[@"Content"] isKindOfClass:[NSString class]] ? LBDataOfBase64URL(attached[@"Content"]) : nil;
    LBSay([served isEqualToData:receipt.content] && [store pendingCount] == 0,
          [NSString stringWithFormat:@"synced: the server has the photo (%lu bytes)", (unsigned long)served.length]);

    /* Shared by its owner; a driver is offered no sharing. */
    LBSay([vehicleTab shareWithEmail:@"Ben@Example.org" problems:&problems],
          [NSString stringWithFormat:@"shared with Ben by email (%@)", [problems componentsJoinedByString:@"; "]]);
    LBSettle(store);
    NSDictionary *drivers = LBServerHas(@"VehicleDrivers?$expand=User");
    NSArray *value = drivers[@"value"];
    LBSay(value.count == 1 && [value.firstObject[@"User"][@"Email"] isEqual:@"ben@example.org"], @"the server has Ben driving it");
    NSURL *bens = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                                              [NSString stringWithFormat:@"lb-selftest-ben-%@", [NSProcessInfo processInfo].globallyUniqueString]]
                             isDirectory:YES];
    LBLocalStore *benStore = [[LBLocalStore alloc] initWithDirectory:bens modelURL:nil error:&error];
    benStore.email = @"ben@example.org";
    benStore.serviceRoot = LBRoot;
    LBSync(benStore, @"Ben's phone syncs");
    LBPhone *benPhone = [[LBPhone alloc] initWithStore:benStore];
    LBSay([[[benPhone vehicles] valueForKey:NSStringFromSelector(@selector(vehicleName))] containsObject:@"Golf"], @"Ben has the Golf, shared");
    Attachment *receiptThere = LBFetchID(benStore, [Attachment class], receipt.id);
    LBSay(receiptThere.content.length > 0 && [receiptThere.content isEqualToData:receipt.content], @"and the receipt's photo, on his phone");
    LBVehicleViewController *benVehicle = [[LBVehicleViewController alloc] initWithPhone:benPhone];
    LBSay(![benVehicle showsSharing] && ![[benVehicle shownSections] containsObject:@"Sharing"],
          [NSString stringWithFormat:@"a driver is offered no sharing (%@)", [[benVehicle shownSections] componentsJoinedByString:@", "]]);

    (void)golf;
}

/* What ought not to be, said before saving; what may not be, refused. */
- (void)testRulesBeforeSaving {
    LBiOSAppDelegate *app = self.app;
    LBMainViewController *main = [self signedIn];
    LBLocalStore *store = app.store;
    Vehicle *golf = [self addGolf];
    LBVehicleViewController *vehicleTab = [self vehicleTabOf:main];
    LBRecordFormViewController *form = nil;
    FillUp *fillUp = [self logFillUp];
    /* What ought not to be, said before saving; what may not be, refused. */
    form = [[LBRecordFormViewController alloc] initWithObject:[LBRecordFormViewController newRecordOfKind:@"FillUp" phone:app.phone] phone:app.phone];
    [form enter:@"1000" intoField:@"Odometer"];
    [form enter:@"30" intoField:@"Volume"];
    [form enter:@"50" intoField:@"Cost"];
    LBSay(![form saveIgnoringWarnings:NO] && form.warnings.count > 0 && !form.problems.count,
          [NSString stringWithFormat:@"the meter going down: said before saving (%@)", [form.warnings componentsJoinedByString:@"; "]]);
    [form enter:@"" intoField:@"Volume"];
    [form enter:@"148900" intoField:@"Odometer"];
    LBSay(![form saveIgnoringWarnings:YES] && form.problems.count > 0,
          [NSString stringWithFormat:@"a fill-up of no volume: refused, the rule said (%@)", [form.problems componentsJoinedByString:@"; "]]);
    [store.context rollback];

    (void)golf; (void)vehicleTab; (void)fillUp;
}

/* Stock on the phone, synced; the logbook again. */
- (void)testStock {
    [self signedIn];
    [self stockSteps];
}

/* Parts used by a service of the Golf, from stock set up first. */
- (void)testParts {
    [self signedIn];
    [self addGolf];
    [self logFillUp];
    [self stockSteps];
    [self partsSteps];
}

/* Signing out with changes waiting, warned; each button; with none, at once. */
- (void)testSigningOut {
    [self signedIn];
    [self addGolf];
    [self signOutSteps:[self logFillUp]];
}

@end

/* The README's pictures (Tests/ios-pictures.sh): not a suite of
   ios-check's, run by name, against the sample logbook's server. */
@interface LBiOSPictureTests : LBiOSTestCase
@end

@implementation LBiOSPictureTests

/* The sample logbook's, filled (LB_SERVICE_ROOT), kept. */
- (NSURL *)serverRoot {
    NSString *root = [NSProcessInfo processInfo].environment[@"LB_SERVICE_ROOT"];
    return root.length ? [NSURL URLWithString:root] : nil;
}

- (void)endServer:(NSURL *)root {
}

- (void)testPictures {
    [self picturesOfTheSample];
}

@end
