// logbook-server: Logbook's OData service, where every device's logbook
// meets. ODataKit's server (HTTPServerKit, ODataService), with ODataSync's
// part of it (deletions remembered, for the devices' delta links), and the
// model's rules kept as it writes: before it saves a request, or a change
// set at its end, the stored derivations are worked out and every rule
// checked for what the change reaches and for each object it changes
// (-lb_prepareForSave:, LBProcedures.h, over the generated
// build/Model/Constraints); a change that breaks one is refused (400), and
// nothing of it saved.
//
//   logbook-server -StoreURL logbook.sqlite -Port 8080 -Localhost NO
//   logbook-server -StoreURL Temporary -Port 0
//
// Settings (and LB_ variables: LB_PORT, LB_STORE_URL):
//
//   Model        the compiled model (default: Logbook.momd beside the server)
//   Plans        the model's tables (default: Logbook.ormplans beside it)
//   StoreType    SQLite (the default); PostgreSQL or MySQL: FreeCoreData's
//                SQL stores, loaded as lib<type> when not linked. A store
//                keeps persistent history (delta links are read from it):
//                FreeCoreData's SQL stores do on GNUstep, not Apple's
//   StoreURL     a SQLite file (default Logbook.sqlite here; Temporary: one
//                removed when the server stops), or the database's URL
//   ServiceRoot  the public URL the service is reached at (default
//                http://<host>:<Port>/odata/)
//   Port, Localhost, AccessLog, and every other HTTPServerKit setting
//                (HSApplication.h)
//   AllowAnonymous  NO: a request that names no one is refused (default
//                YES, for trying it out)
//   Workflow     the processes' store (LBWorkflow.h): a SQLite file
//                (default Workflow.sqlite beside a SQLite logbook;
//                Temporary with a temporary one), or a database's URL
//   WorkflowStoreType  its kind, as StoreType's (default a URL's by its
//                scheme, a file's SQLite, else the logbook's): with
//                the logbook on PostgreSQL or MySQL and Workflow not
//                given, the processes are kept in the logbook's database
//   WorkflowSchema  their schema there (default workflow; in MySQL a
//                database of that name), apart from the logbook's tables
//   Processes    the processes, as wf-build built them (default
//                Logbook.wfdeployment beside the server)
//   Printers     where labels may be printed (LBPrintQueue.h; LB_PRINTERS):
//                a print server's queues (ipp://192.168.1.5/printers/ZP888),
//                or its host for all of them, by commas; none, nothing is
//   LabelReport  what a label looks like (default Label.rdl beside the
//                server, LabelTall.rdl there for labels taller than wide)
//   Permissions  who may see and change the stock, as relations (default
//                Logbook.permissions.plist here; ODataKit's
//                docs/permissions.md): read once a sign-in is set, and one
//                that does not fit the model stops the server
//
// Once a sign-in is set (TrustedUserHeader, JWTIssuer or
// IntrospectionEndpoint), who may see and change what, and call which
// action, is the permissions file's (Permissions, above; LBPermissions.h):
// a user sees the vehicles they drive, and only a vehicle's owner changes
// what is recorded of it.
//
// The procedures on schedules and reminders are its actions (LBActions.h):
// started, closed, moved, cancelled, discarded, each saved whole. An event
// saved, whoever sent it, closes the reminders it does the work of
// (automatic completion, LBProcedures.h), in the same save.

#import <ODataService/ODataServer.h>
#import <ODataKit/ODataError.h>
#import <ODataSync/ODataSyncService.h>
#import "LogbookValidation.h"
#import "LBPermissions.h"
#import "LBActions.h"
#import "LBProcedures.h"
#import "LBStockProcedures.h"
#import "LBPlaces.h"
#import "LBWorkflow.h"
#import "LBPrintActions.h"
#include <dlfcn.h>
#include <stdlib.h>

@interface LBServerConfiguration : HSConfiguration
/* Signed in, who is asking with their roles (LBWorkflow's): the server
   sets it before the authenticator is made. */
@property (nonatomic, strong, nullable) LBWorkflow *workflow;
@end

@implementation LBServerConfiguration
+ (NSString *)environmentPrefix { return @"LB_"; }
+ (NSArray<NSString *> *)knownSettings {
    return [[super knownSettings] arrayByAddingObjectsFromArray:@[ @"Model", @"Plans", @"StoreType", @"StoreURL", @"ServiceRoot",
                                                                   @"AllowAnonymous", @"Permissions", @"Workflow", @"WorkflowStoreType",
                                                                   @"WorkflowSchema", @"Processes", @"Printers", @"LabelReport" ]];
}

- (id<HSAuthenticator>)authenticatorWithError:(NSError **)error {
    id<HSAuthenticator> authenticator = [super authenticatorWithError:error];
    return authenticator && _workflow ? [_workflow rolesAuthenticatorOver:authenticator] : authenticator;
}
@end

@interface LBServer : HSApplication
@property (nonatomic, strong) ODataService *service;
@property (nonatomic, strong) ODataSyncService *histories;
@property (nonatomic, strong) LBWorkflow *workflow;
@property (nonatomic, strong) ODataService *workflowService;
// The crews' memberships stood again each hour, as days pass (LBPlaces.h).
@property (nonatomic, strong) NSTimer *standings;
@end

@implementation LBServer

+ (Class)configurationClass { return [LBServerConfiguration class]; }

static NSString *LBTemporaryStore;

static void LBRemoveTemporaryStore(void) {
    for (NSString *suffix in @[ @"", @"-wal", @"-shm" ])
        [[NSFileManager defaultManager] removeItemAtPath:[LBTemporaryStore stringByAppendingString:suffix] error:NULL];
}

static NSError *LBError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:@{ NSLocalizedDescriptionKey: message }];
}

#ifndef LB_STORE_LIBRARY_FORMAT
#if defined(__APPLE__)
#define LB_STORE_LIBRARY_FORMAT @"lib%@.dylib"
#else
#define LB_STORE_LIBRARY_FORMAT @"lib%@.so"
#endif
#endif

/* A store type by its short name; one nothing registered, its library
   loaded by name (libCDPostgreSQLStore), which registers it as it loads. */
NSString *LBStoreType(NSString *name) {
    NSDictionary *known = @{ @"SQLite": NSSQLiteStoreType, @"PostgreSQL": @"CDPostgreSQLStore", @"MySQL": @"CDMySQLStore",
                             @"MariaDB": @"CDMySQLStore" };
    NSString *type = known[name ?: @"SQLite"] ?: name;
    if (![NSPersistentStoreCoordinator registeredStoreTypes][type] &&
        [type rangeOfCharacterFromSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]].location == NSNotFound) {
        NSString *library = [NSString stringWithFormat:LB_STORE_LIBRARY_FORMAT, type];
        /* By its UTF-8 name: -fileSystemRepresentation is UTF-16 on Windows. */
        dlopen(library.UTF8String, RTLD_NOW | RTLD_GLOBAL);
    }
    return type;
}

/* A save's failure, each of its errors said: Core Data's own message
   names none. */
static void LBFlatten(NSError *error, NSMutableArray *into) {
    NSArray *each = error.userInfo[NSDetailedErrorsKey];
    if (!each.count) {
        [into addObject:error];
        return;
    }
    for (NSError *e in each) LBFlatten(e, into);
}

static NSError *LBDetailed(NSError *error, NSString *what) {
    NSMutableArray *each = [NSMutableArray array];
    LBFlatten(error, each);
    NSMutableArray *said = [NSMutableArray array];
    for (NSError *e in each) {
        NSManagedObject *object = e.userInfo[NSValidationObjectErrorKey];
        NSString *key = e.userInfo[NSValidationKeyErrorKey];
        [said addObject:[NSString stringWithFormat:@"%@%@%@: %@", object.entity.name ?: @"", key ? @"." : @"", key ?: @"",
                                                   e.localizedDescription]];
    }
    return LBError(error.code, [NSString stringWithFormat:@"%@: %@", what, [said componentsJoinedByString:@"; "]]);
}

static NSURL *LBURL(id value) {
    if (![value isKindOfClass:[NSString class]] || ![value length]) return nil;
    NSURL *url = [NSURL URLWithString:value];
    return url.scheme ? url : [NSURL fileURLWithPath:value];
}

/* A file beside the server, unless the setting names one. */
static NSURL *LBBeside(HSConfiguration *c, NSString *setting, NSString *name) {
    NSString *executable = [NSBundle mainBundle].executablePath.stringByDeletingLastPathComponent;
    return LBURL([c setting:setting]) ?: [NSURL fileURLWithPath:[executable stringByAppendingPathComponent:name]];
}

- (BOOL)makeService:(NSError **)error {
    HSConfiguration *c = self.configuration;
    NSURL *modelURL = LBBeside(c, @"Model", @"Logbook.momd");
    /* Read from its file with the service's part of ODataSync added
       (tombstones), before the store opens: a model Apple's Core Data
       loads takes no more entities. */
    NSError *unread = nil;
    NSManagedObjectModel *model = [ODataSyncService modelWithBookkeepingAtURL:modelURL configuration:nil error:&unread];
    if (!model.entities.count) {
        if (error) *error = LBDetailed(unread ?: LBError(NSFileReadNoSuchFileError, @""),
                                       [NSString stringWithFormat:@"no model at %@ (-Model)", modelURL.path]);
        return NO;
    }
    /* The model's tables, as the generated code asks for them by name. */
    NSURL *plansURL = LBBeside(c, @"Plans", @"Logbook.ormplans");
    NSData *plans = [NSData dataWithContentsOfURL:plansURL];
    id list = plans ? [NSPropertyListSerialization propertyListWithData:plans options:0 format:NULL error:error] : nil;
    ORMTables *tables = list ? [ORMTables tablesWithPropertyList:list error:error] : nil;
    if (!tables) {
        if (error && !plans) *error = LBError(NSFileReadNoSuchFileError, [NSString stringWithFormat:@"no tables at %@ (-Plans)", plansURL.path]);
        return NO;
    }
    [ORMTables registerTables:tables named:@"Logbook"];
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
    NSString *type = LBStoreType([c setting:@"StoreType"]);
    BOOL sqlite = [type isEqual:NSSQLiteStoreType];
    NSString *where = [c setting:@"StoreURL"];
    NSURL *url = LBURL(where) ?: (sqlite ? [NSURL fileURLWithPath:@"Logbook.sqlite"] : nil);
    /* A store in memory keeps no history (Apple's): a temporary SQLite one
       instead, gone when the server stops. */
    if (sqlite && [where isEqual:@"Temporary"]) {
        LBTemporaryStore = [NSTemporaryDirectory() stringByAppendingPathComponent:
                               [NSString stringWithFormat:@"logbook-%@.sqlite", [NSProcessInfo processInfo].globallyUniqueString]];
        url = [NSURL fileURLWithPath:LBTemporaryStore];
        atexit(LBRemoveTemporaryStore);
    }
    NSMutableDictionary *options = [@{ NSPersistentHistoryTrackingKey: @YES } mutableCopy];
    /* A store of the model before this one (a fact made optional, a new
       one): migrated as it opens, as the devices' are. */
    if (sqlite) {
        options[NSMigratePersistentStoresAutomaticallyOption] = @YES;
        options[NSInferMappingModelAutomaticallyOption] = @YES;
    }
    if (!sqlite) {
        options[@"CDSQLStoreMigrateSchema"] = @YES;
        options[NSIgnorePersistentStoreVersioningOption] = @YES;
    }
    __block NSError *failure = nil;
    /* A store from before assets (v0.7): its vehicles made assets, units of
       their products, once, before it opens (LBAssets.h). */
    if (url && !LBMigrateStoreBeforeAssets(type, url, model, options, &failure)) {
        if (error) *error = LBError(NSPersistentStoreOpenError, [NSString stringWithFormat:@"the %@ store at %@, from before assets, is not migrated: %@",
                                                                                         type, url, failure.localizedDescription]);
        return NO;
    }
    if (![coordinator addPersistentStoreWithType:type configuration:nil URL:url options:options error:&failure]) {
        if (error) *error = LBError(NSPersistentStoreOpenError, [NSString stringWithFormat:@"the %@ store at %@ does not open: %@",
                                                                                         type, url ?: @"(none)", failure.localizedDescription]);
        return NO;
    }
    /* The units every store starts with, the app's own, and where codes
       come from (LBTags.h). */
    NSManagedObjectContext *seeding = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
    seeding.persistentStoreCoordinator = coordinator;
    __block BOOL seeded = NO;
    [seeding performBlockAndWait:^{
        NSError *e = nil;
        seeded = [LogbookReferenceData seedContext:seeding error:&e];
        if (seeded) [CodePool lb_makeMissingInContext:seeding];
        seeded = seeded && (!seeding.hasChanges || [seeding save:&e]);
        if (!seeded) failure = e;
    }];
    if (!seeded) {
        if (error) *error = LBDetailed(failure, @"the reference data was not seeded");
        return NO;
    }
    NSURL *root = LBURL([c setting:@"ServiceRoot"])
        ?: [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%lu/odata/", c.bindToLocalhost ? @"127.0.0.1" : [NSProcessInfo processInfo].hostName,
                                                            (unsigned long)c.port]];
    _service = [[ODataService alloc] initWithPersistentStoreCoordinator:coordinator serviceRoot:root];
    /* The processes (LBWorkflow.h), beside the store; their API beside the
       logbook's, at workflow/. */
    _workflow = [[LBWorkflow alloc] initWithConfiguration:c coordinator:coordinator
                                           temporaryStore:LBTemporaryStore != nil || [[c setting:@"Workflow"] isEqual:@"Temporary"]
                                                    error:error];
    if (!_workflow) return NO;
    _workflowService = [_workflow serviceAtRoot:[root URLByAppendingPathComponent:@"../workflow/"].absoluteURL.standardizedURL
                                       signedIn:[c setting:@"TrustedUserHeader"] || [c setting:@"JWTIssuer"]
                                                || [c setting:@"IntrospectionEndpoint"]];
    _service.allowsAnonymousRequests = [c flag:@"AllowAnonymous" otherwise:YES];
    _service.allowsAnonymousMetadata = YES;
    /* Before each save of what clients write: the crews' memberships
       stood (LBPlaces.h); the reminders the events in it do the work of
       closed (automatic completion, LBProcedures.h), whichever device sent
       them; then the model's rules. */
    _service.willSave = ^BOOL(NSManagedObjectContext *context, NSError **refused) {
        NSError *why = nil;
        [context lb_standChangedMemberships];
        if (![context lb_completeRemindersOfChangedEvents:&why] || ![context lb_shipPartsOfChangedEvents:&why]
            || ![context lb_confirmChangedOrders:&why] || ![context lb_completeShippedMoves:&why] || ![context lb_postChangedCounts:&why] || ![context lb_moveChangedTransfers:&why] || ![context lb_returnChangedReturns:&why] || ![context lb_holdMovedItems:&why]) {
            /* A procedure's refusal, as its action answers it: the
               client's to change (400), in its words. */
            if (refused) {
                *refused = [why.domain isEqualToString:LBProceduresErrorDomain] ? ODataServiceError(400, why.localizedDescription ?: @"Refused")
                                                                                : why;
            }
            return NO;
        }
        /* Each code given, by whom (LBTags.h). */
        [context lb_keepChangedTagsBy:LBWriterIn(context) at:[NSDate date]];
        if ([context lb_prepareForSave:&why]) return YES;
        if ([why.domain isEqualToString:LBProceduresErrorDomain]) why = ODataServiceError(400, why.localizedDescription ?: @"Refused");
        /* Each violation said, for whoever runs it: a batch's answer has
           the message alone. */
        NSLog(@"a change refused: %@", LBDetailed(why, @"broken").localizedDescription);
        if (refused) *refused = why;
        return NO;
    };
    /* Who may see and change what, once someone is signed in: before
       ODataSync's, which keeps the handlers (they are its kind). */
    if ([c setting:@"TrustedUserHeader"] || [c setting:@"JWTIssuer"] || [c setting:@"IntrospectionEndpoint"]) {
        /* The stock's as relations (Logbook.permissions.plist): one that
           does not fit the model serves no one. */
        NSURL *permissionsURL = LBBeside(c, @"Permissions", @"Logbook.permissions.plist");
        NSError *unreadable = nil;
        ODataPermissions *permissions = [ODataPermissions permissionsWithContentsOfURL:permissionsURL error:&unreadable];
        NSArray *problems = permissions ? [permissions problemsWithModel:model] : nil;
        if (!permissions || problems.count) {
            if (error) *error = LBError(NSFileReadCorruptFileError, [NSString stringWithFormat:@"%@ (-Permissions): %@", permissionsURL.path,
                                                                                               unreadable.localizedDescription
                                                                                                   ?: [problems componentsJoinedByString:@"; "]]);
            return NO;
        }
        _service.permissions = permissions;
        LBServePermissions(_service);
    }
    /* What labels are printed with, and where (LBPrintActions.h). */
    NSMutableArray<NSURL *> *reports = [NSMutableArray arrayWithObject:LBBeside(c, @"LabelReport", @"Label.rdl")];
    if (![c setting:@"LabelReport"]) [reports addObject:[[reports[0] URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"LabelTall.rdl"]];
    LBSetUpPrinting([[LBLabelReport alloc] initWithURLs:reports],
                    [[LBPrintAllowance alloc] initWithSetting:[c setting:@"Printers"]]);
    _histories = [[ODataSyncService alloc] initWithService:_service];
    /* The procedures, as actions (LBActions.h): each declared, or the
       server does not start. */
    if (_service.operationProblems.count) {
        if (error) *error = LBError(NSFeatureUnsupportedError, [NSString stringWithFormat:@"actions not declared: %@",
                                                                                         [_service.operationProblems componentsJoinedByString:@"; "]]);
        return NO;
    }
    return YES;
}

- (BOOL)prepare:(NSError **)error {
    if (!_service && ![self makeService:error]) return NO;
    /* A membership starts on its first day and ends after its last: each
       hour, and now, those whose day has come stood again and saved, so
       that the crews' places are seen as the days say. */
    NSPersistentStoreCoordinator *coordinator = _service.coordinator;
    void (^restand)(NSTimer *) = ^(NSTimer *timer) {
        NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
        context.persistentStoreCoordinator = coordinator;
        [context performBlockAndWait:^{
            NSError *failure = nil;
            if ([context lb_restandMembershipsAsOf:[NSDate date]] && ![context save:&failure])
                NSLog(@"the crews' memberships not stood again: %@", failure.localizedDescription);
        }];
    };
    restand(nil);
    self.standings = [NSTimer scheduledTimerWithTimeInterval:3600 repeats:YES block:restand];
    /* Signed in: who is asking, with their roles as the logbook's
       permissions make them, for the processes' tasks (LBWorkflow.h). */
    ((LBServerConfiguration *)self.configuration).workflow = _workflow;
    return [super prepare:error];
}

- (void)configureModules:(NSMutableArray<id<HSModule>> *)modules {
    [super configureModules:modules];
    [modules addObject:[[ODataServiceModule alloc] initWithService:_service]];
    [modules addObject:[[ODataServiceModule alloc] initWithService:_workflowService]];
}

@end

int main(int argc, const char *argv[]) {
    return HSMain(argc, argv, [LBServer class]);
}
