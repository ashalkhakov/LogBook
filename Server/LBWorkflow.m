#import "LBWorkflow.h"
#import "LBProcedures.h"
#import "Service+CoreDataClass.h"
#import "Asset+CoreDataClass.h"
#import <WorkflowKitOData/WFODataService.h>
#import "LogbookValidation.h"
#import "LBStockProcedures.h"
#import "Catalog+CoreDataClass.h"
#import "Warehouse+CoreDataClass.h"
#import "WarehouseStaff+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "FunctionalLocation+CoreDataClass.h"

static NSError *LBWorkflowError(NSString *message) {
    return [NSError errorWithDomain:@"LBWorkflow" code:1 userInfo:@{ NSLocalizedDescriptionKey : message }];
}

/* A service task over the logbook's store: the order the process is of
   (its variable purchaseOrder, saleOrder), in a context of its own, done
   with by the block, and saved as the server saves (its rules first). */
@interface LBOrderTask : NSObject <WFActivityDelegate>
@property (nonatomic, strong) NSPersistentStoreCoordinator *coordinator;
@property (nonatomic) Class orderClass;
// The process's variable naming it; nil: an order's (saleOrder,
// purchaseOrder).
@property (nonatomic, copy) NSString *variable;
@property (nonatomic, copy) BOOL (^work)(id order, WFDelegateExecution *execution, NSError **error);
@end

@implementation LBOrderTask

- (BOOL)executeWithExecution:(WFDelegateExecution *)execution error:(NSError **)error {
    BOOL sale = _orderClass == [SaleOrder class];
    NSString *variable = _variable ?: (sale ? @"saleOrder" : @"purchaseOrder");
    NSUUID *orderId = [[NSUUID alloc] initWithUUIDString:[[execution variableNamed:variable] description] ?: @""];
    if (!orderId) {
        if (error) *error = LBWorkflowError([NSString stringWithFormat:@"The process names no %@.", variable]);
        return NO;
    }
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
    context.persistentStoreCoordinator = self.coordinator;
    __block BOOL done = NO;
    __block NSError *failure = nil;
    [context performBlockAndWait:^{
        NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(self.orderClass)];
        fetch.predicate = [NSPredicate predicateWithFormat:@"id == %@", orderId];
        NSManagedObject *order = [[context executeFetchRequest:fetch error:&failure] firstObject];
        if (!order) {
            failure = failure ?: LBWorkflowError([NSString stringWithFormat:@"There is no %@ %@.", variable, orderId.UUIDString]);
            return;
        }
        done = self.work(order, execution, &failure)
            && (!context.hasChanges || ([context orm_prepareForSave:&failure] && [context save:&failure]));
    }];
    if (!done && error) *error = failure;
    return done;
}

@end

/* With no sign-in (the logbook tried out), everyone is a trial user who
   may work every task: as open as the logbook is then. */
@interface LBTrialAuthenticator : NSObject <HSAuthenticator>
@end

@implementation LBTrialAuthenticator
- (void)authenticateRequest:(HSRequest *)request reply:(HSAuthenticationReply *)reply {
    NSString *scopes = [@[ WFODataScopeWork, WFODataScopeReadAllTasks, WFODataScopeAssignTasks, WFODataScopeOperationsRead,
                           WFODataScopeReadAllDefinitions, WFODataScopeStartAny ] componentsJoinedByString:@" "];
    [reply finishWithPrincipal:[[HSPrincipal alloc] initWithSubject:@"trial" claims:@{ @"scope" : scopes }]];
}
@end

/* Signed in: who is asking, as the server's authenticator says, with what
   the logbook's permissions make them (Logbook.permissions.plist): the
   catalogs they manage (its owner, or a Manager of one of its warehouses)
   and those they keep (a manager, or a Keeper of one of its warehouses),
   their claims manager and keeper, which the processes' candidate groups
   name (manager:<catalog>); and the warehouses they keep (its Keeper or
   Manager, or its catalog's owner), keeperAt (keeperAt:<warehouse>); the
   assets they own, owner (owner:<asset>), the work orders assigned to
   them, assignee (assignee:<service>), the jobs they raised, planner
   (planner:<job>), and the places they keep and what is within them,
   placeKeeper (placeKeeper:<place>). The task list is the logbook's to give:
   whoever is signed in may work theirs (Tasks.Work); which tasks are
   theirs, the claims say. */
@interface LBRolesAuthenticator : NSObject <HSAuthenticator>
- (instancetype)initWithAuthenticator:(id<HSAuthenticator>)inner coordinator:(NSPersistentStoreCoordinator *)coordinator;
@end

@implementation LBRolesAuthenticator {
    id<HSAuthenticator> _inner;
    NSPersistentStoreCoordinator *_coordinator;
}

- (instancetype)initWithAuthenticator:(id<HSAuthenticator>)inner coordinator:(NSPersistentStoreCoordinator *)coordinator {
    if ((self = [super init])) {
        _inner = inner;
        _coordinator = coordinator;
    }
    return self;
}

- (void)authenticateRequest:(HSRequest *)request reply:(HSAuthenticationReply *)reply {
    HSAuthenticationReply *asked = [[HSAuthenticationReply alloc] initWithTarget:self action:@selector(answered:)];
    asked.context = reply;
    [_inner authenticateRequest:request reply:asked];
}

- (NSString *)challengeForRequest:(HSRequest *)request {
    return [_inner respondsToSelector:@selector(challengeForRequest:)] ? [_inner challengeForRequest:request] : @"Bearer";
}

- (NSDictionary<NSString *, id> *)authorizationDescription {
    return [_inner respondsToSelector:@selector(authorizationDescription)] ? [_inner authorizationDescription] : nil;
}

- (void)answered:(HSAuthenticationReply *)asked {
    HSAuthenticationReply *reply = asked.context;
    if (asked.error) {
        [reply failWithError:asked.error];
        return;
    }
    HSPrincipal *principal = asked.principal;
    if (!principal) {
        [reply finishWithPrincipal:nil];
        return;
    }
    id email = principal.claims[@"email"];
    NSString *who = [email isKindOfClass:[NSString class]] && [email length] ? email : principal.subject;
    NSMutableOrderedSet *managed = [NSMutableOrderedSet orderedSet], *kept = [NSMutableOrderedSet orderedSet];
    NSMutableOrderedSet *keptAt = [NSMutableOrderedSet orderedSet];
    NSMutableOrderedSet *assetsOwned = [NSMutableOrderedSet orderedSet], *assigned = [NSMutableOrderedSet orderedSet];
    NSMutableOrderedSet *planned = [NSMutableOrderedSet orderedSet], *placesKept = [NSMutableOrderedSet orderedSet];
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
    context.persistentStoreCoordinator = _coordinator;
    [context performBlockAndWait:^{
        NSFetchRequest *owned = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Catalog class])];
        owned.predicate = [NSPredicate predicateWithFormat:@"catalogOwner.email == %@", who];
        for (Catalog *catalog in [context executeFetchRequest:owned error:NULL]) {
            if (catalog.id) [managed addObject:catalog.id.UUIDString];
            for (Warehouse *warehouse in catalog.warehouses) {
                if (warehouse.id) [keptAt addObject:warehouse.id.UUIDString];
            }
        }
        /* The assets they own (owner:<asset>), the work orders assigned to
           them (assignee:<service>): a maintenance order's tasks. */
        NSFetchRequest *assets = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Asset class])];
        assets.predicate = [NSPredicate predicateWithFormat:@"owner.email == %@", who];
        for (Asset *asset in [context executeFetchRequest:assets error:NULL]) {
            if (asset.id) [assetsOwned addObject:asset.id.UUIDString];
        }
        NSFetchRequest *orders = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Service class])];
        orders.predicate = [NSPredicate predicateWithFormat:@"assignee.email == %@", who];
        for (Service *order in [context executeFetchRequest:orders error:NULL]) {
            if (order.id) [assigned addObject:order.id.UUIDString];
        }
        NSFetchRequest *jobs = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Job class])];
        jobs.predicate = [NSPredicate predicateWithFormat:@"enteredBy.email == %@", who];
        for (Job *job in [context executeFetchRequest:jobs error:NULL]) {
            if (job.id) [planned addObject:job.id.UUIDString];
        }
        NSFetchRequest *places = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([FunctionalLocation class])];
        for (FunctionalLocation *place in [context executeFetchRequest:places error:NULL]) {
            for (FunctionalLocation *up = place; up; up = up.container) {
                if (![up.keeper.email isEqualToString:who]) continue;
                if (place.id) [placesKept addObject:place.id.UUIDString];
                break;
            }
        }
        NSFetchRequest *staff = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([WarehouseStaff class])];
        staff.predicate = [NSPredicate predicateWithFormat:@"user.email == %@", who];
        for (WarehouseStaff *member in [context executeFetchRequest:staff error:NULL]) {
            NSUUID *catalog = member.warehouse.catalog.id;
            if (!catalog) continue;
            if (member.warehouse.id && member.staffRole.length) [keptAt addObject:member.warehouse.id.UUIDString];
            if ([member.staffRole isEqualToString:@"Manager"]) [managed addObject:catalog.UUIDString];
            else if ([member.staffRole isEqualToString:@"Keeper"]) [kept addObject:catalog.UUIDString];
        }
    }];
    [kept unionOrderedSet:managed];
    NSMutableDictionary *claims = [principal.claims mutableCopy] ?: [NSMutableDictionary dictionary];
    claims[@"manager"] = managed.array;
    claims[@"keeper"] = kept.array;
    claims[@"keeperAt"] = keptAt.array;
    claims[@"owner"] = assetsOwned.array;
    claims[@"assignee"] = assigned.array;
    claims[@"planner"] = planned.array;
    claims[@"placeKeeper"] = placesKept.array;
    NSMutableSet *scopes = [principal.scopes mutableCopy];
    [scopes addObject:WFODataScopeWork];
    [claims removeObjectForKey:@"scp"];
    claims[@"scope"] = [scopes.allObjects componentsJoinedByString:@" "];
    [reply finishWithPrincipal:[[HSPrincipal alloc] initWithSubject:principal.subject claims:claims]];
}

@end

NSNotificationName const LBWorkflowDidSettleNotification = @"LBWorkflowDidSettle";

@implementation LBWorkflow {
    NSPersistentStoreCoordinator *_coordinator;
    /* The engine's work after the logbook's saves, one at a time. */
    dispatch_queue_t _queue;
}

/* A setting's file, beside the logbook's store or the server. */
static NSURL *LBWorkflowURL(HSConfiguration *c, NSString *setting, NSURL *beside, NSString *name) {
    id value = [c setting:setting];
    if ([value isKindOfClass:[NSString class]] && [value length]) {
        return [value containsString:@"://"] ? [NSURL URLWithString:value] : [NSURL fileURLWithPath:value];
    }
    return [beside URLByAppendingPathComponent:name];
}

/* The engine's store, by the settings (LBWorkflow.h): a SQLite file, or a
   database server's -- the logbook's own when nothing names another, in a
   schema of its own (in MySQL, a database of its own) so that neither
   model's tables meet the other's. */
static WFStore *LBWorkflowStore(HSConfiguration *c, NSPersistentStore *logbook, NSURL *beside, NSError **error) {
    id where = [c setting:@"Workflow"];
    BOOL named = [where isKindOfClass:[NSString class]] && [where length];
    BOOL server = named && [where containsString:@"://"] && ![where hasPrefix:@"file:"];
    NSString *typeName = [c setting:@"WorkflowStoreType"];
    /* Its kind: the setting's; a URL's, by its scheme; a file's, SQLite;
       given neither, the logbook's. */
    NSDictionary *schemes = @{ @"postgresql": @"PostgreSQL", @"postgres": @"PostgreSQL", @"mysql": @"MySQL", @"mariadb": @"MySQL" };
    NSString *type;
    if (typeName) type = LBStoreType(typeName);
    else if (server) type = LBStoreType(schemes[[NSURL URLWithString:where].scheme.lowercaseString] ?: @"");
    else type = named ? NSSQLiteStoreType : logbook.type;
    if (!type.length) {
        if (error) *error = LBWorkflowError([NSString stringWithFormat:@"The processes' store %@ (-Workflow) is a database's URL "
                                                                       @"of no kind known; -WorkflowStoreType names it.", where]);
        return nil;
    }
    if ([type isEqual:NSSQLiteStoreType]) {
        if (server) {
            if (error) *error = LBWorkflowError([NSString stringWithFormat:@"The processes' store %@ (-Workflow) is a database's URL, "
                                                                           @"not a SQLite file.", where]);
            return nil;
        }
        return [WFStore SQLiteStoreAtURL:LBWorkflowURL(c, @"Workflow", beside, @"Workflow.sqlite") error:error];
    }
    NSURL *url = named ? [NSURL URLWithString:where] : ([type isEqual:logbook.type] ? logbook.URL : nil);
    if (!url.scheme || url.isFileURL) {
        if (error) *error = LBWorkflowError(@"The processes' store on a database server needs the database's URL (-Workflow).");
        return nil;
    }
    id schema = [c setting:@"WorkflowSchema"];
    NSDictionary *options = @{ @"CDSQLStoreMigrateSchema": @YES, NSIgnorePersistentStoreVersioningOption: @YES,
                               @"CDSQLStoreSchemaName": [schema length] ? schema : @"workflow" };
    NSError *failure = nil;
    WFStore *store = [[WFStore alloc] initWithStoreType:type URL:url options:options error:&failure];
    if (!store && error) {
        *error = LBWorkflowError([NSString stringWithFormat:@"The processes' %@ store (schema %@) does not open: %@", type,
                                                            options[@"CDSQLStoreSchemaName"], failure.localizedDescription ?: @"no reason given"]);
    }
    return store;
}

- (instancetype)initWithConfiguration:(HSConfiguration *)c
                          coordinator:(NSPersistentStoreCoordinator *)coordinator
                       temporaryStore:(BOOL)temporary
                                error:(NSError **)error {
    if (!(self = [super init])) return nil;
    _coordinator = coordinator;
    _queue = dispatch_queue_create("logbook.workflow", DISPATCH_QUEUE_SERIAL);
    NSPersistentStore *logbook = coordinator.persistentStores.firstObject;
    NSURL *storeURL = logbook.URL;
    NSURL *beside = storeURL.isFileURL ? [storeURL URLByDeletingLastPathComponent]
                                       : [NSURL fileURLWithPath:[NSFileManager defaultManager].currentDirectoryPath];
    BOOL inMemory = temporary || [[c setting:@"Workflow"] isEqual:@"Temporary"];
    WFStore *store = inMemory ? [WFStore inMemoryStore:error] : LBWorkflowStore(c, logbook, beside, error);
    if (!store) return nil;
    _engine = [[WFProcessEngine alloc] initWithStore:store];
    [self registerTasks];
    if (![_engine openWithError:error]) return nil;
    NSURL *serverDirectory = [[NSURL fileURLWithPath:[NSProcessInfo processInfo].arguments.firstObject] URLByDeletingLastPathComponent];
    NSURL *processes = LBWorkflowURL(c, @"Processes", serverDirectory, @"Logbook.wfdeployment");
    WFBuiltDeployment *deployment = [WFBuiltDeployment deploymentWithContentsOfURL:processes error:error];
    if (!deployment || ![_engine.repositoryService deployBuiltDeployment:deployment error:error]) {
        if (error && !*error) *error = LBWorkflowError([NSString stringWithFormat:@"The processes at %@ are not deployed.", processes.path]);
        return nil;
    }
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(logbookDidSave:)
                                                 name:NSManagedObjectContextDidSaveNotification object:nil];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* A save of the logbook's, done: a purchase order made a draft starts
   procure to receipt, a sale order made a draft order to cash (not a
   service's sale of its parts, shipped as it is saved), whoever saved it.
   Their people's tasks are done with their flows' forms (Purchasing,
   Selling): their submissions complete them (WorkflowKit's SubmitForm),
   not the facts they save. In the saving context's queue, as the
   notification is, what changed is read; the engine's work is done on its
   own queue, after the save. */
- (void)logbookDidSave:(NSNotification *)notification {
    NSManagedObjectContext *context = notification.object;
    if (context.persistentStoreCoordinator != _coordinator) return;
    NSMutableArray<NSArray<NSString *> *> *drafted = [NSMutableArray array];
    for (NSManagedObject *object in notification.userInfo[NSInsertedObjectsKey]) {
        /* A return asked for: received back, or sent back, by a keeper of
           its order's catalog. */
        if ([object isKindOfClass:[CustomerReturn class]] || [object isKindOfClass:[SupplierReturn class]]) {
            BOOL customer = [object isKindOfClass:[CustomerReturn class]];
            NSUUID *backId = [object valueForKey:@"id"];
            NSManagedObject *order = [object valueForKey:customer ? @"saleOrder" : @"purchaseOrder"];
            NSUUID *catalog = [[order valueForKey:@"catalog"] valueForKey:@"id"];
            if (backId && [[object valueForKey:@"returnState"] isEqual:@"Requested"]) {
                [drafted addObject:@[ customer ? @"customerReturn" : @"supplierReturn", customer ? @"customerReturn" : @"supplierReturn",
                                      backId.UUIDString, catalog.UUIDString ?: @"" ]];
            }
            continue;
        }
        /* A transfer asked for: moved by a keeper of where it goes from. */
        if ([object isKindOfClass:[StockTransfer class]]) {
            StockTransfer *transfer = (StockTransfer *)object;
            if (transfer.id && [transfer.transferState isEqualToString:@"Requested"]) {
                [drafted addObject:@[ @"transferStock", @"stockTransfer", transfer.id.UUIDString,
                                      transfer.transferFrom.warehouse.id.UUIDString ?: @"", @"fromWarehouse" ]];
            }
            continue;
        }
        /* A count taken: its review, by its catalog's managers. */
        if ([object isKindOfClass:[StockCount class]]) {
            StockCount *count = (StockCount *)object;
            if (count.id && [count.countState isEqualToString:@"Counted"]) {
                [drafted addObject:@[ @"countReview", @"stockCount", count.id.UUIDString, count.warehouse.catalog.id.UUIDString ?: @"" ]];
            }
            continue;
        }
        /* A job raised, not planned yet: planned by whoever raised it. */
        if ([object isKindOfClass:[Job class]]) {
            Job *job = (Job *)object;
            if (job.id && !job.plannedDate) [drafted addObject:@[ @"maintenanceJob", @"job", job.id.UUIDString ]];
            continue;
        }
        /* A work order not done yet (a draft, planned): planned by the
           asset's owner, done by them or whoever it is assigned to. One
           entered done (after the fact) has no process. */
        if ([object isKindOfClass:[Service class]]) {
            Service *order = (Service *)object;
            BOOL open = [order.workState isEqualToString:LBWorkDraft] || [order.workState isEqualToString:LBWorkPlanned];
            if (order.id && open && order.workPlace) {
                [drafted addObject:@[ @"placeWorkOrder", @"service", order.id.UUIDString, order.workPlace.id.UUIDString ?: @"", @"place" ]];
            } else if (order.id && open) {
                [drafted addObject:@[ @"maintenanceOrder", @"service", order.id.UUIDString, order.vehicle.id.UUIDString ?: @"", @"asset" ]];
            }
            continue;
        }
        BOOL sale = [object isKindOfClass:[SaleOrder class]];
        if (!sale && ![object isKindOfClass:[PurchaseOrder class]]) continue;
        if (sale && (((SaleOrder *)object).serviceAsPartsSale || ((SaleOrder *)object).tyreChangeAsPartsSale)) continue;
        NSUUID *orderId = [object valueForKey:@"id"];
        NSString *state = [object valueForKey:@"orderState"];
        NSUUID *catalog = [[object valueForKey:@"catalog"] valueForKey:@"id"];
        if (orderId && (!state.length || [state isEqualToString:@"Draft"])) {
            [drafted addObject:@[ sale ? @"orderToCash" : @"procureToReceipt", sale ? @"saleOrder" : @"purchaseOrder", orderId.UUIDString,
                                  catalog.UUIDString ?: @"" ]];
        }
    }
    if (!drafted.count) return;
    dispatch_async(_queue, ^{
        for (NSArray<NSString *> *each in drafted) {
            NSString *orderId = each[2];
            NSError *error = nil;
            /* Its catalog, whose managers and keepers its tasks are offered to. */
            if (![self->_engine.runtimeService startProcessInstanceByKey:each[0] businessKey:orderId
                                                               variables:each.count > 3 ? @{ each[1] : orderId, (each.count > 4 ? each[4] : @"catalog") : each[3] }
                                                                                        : @{ each[1] : orderId }
                                                                   error:&error]) {
                NSLog(@"Logbook: %@ not started for %@: %@", each[0], orderId, error.localizedDescription);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:LBWorkflowDidSettleNotification object:self];
        });
    });
}

/* The orders' Plan the work done, planned, on the engine's queue once the
   step that planned them is over. */
- (void)planOrders:(NSArray<NSString *> *)orders {
    dispatch_async(_queue, ^{
        for (NSString *order in orders) {
            WFTaskQuery *query = [[[WFTaskQuery query] businessKey:order] taskDefinitionKey:@"plan"];
            NSError *error = nil;
            for (WFWorkItem *task in [self->_engine.taskService tasksMatching:query first:0 max:NSUIntegerMax error:&error]) {
                if (![self->_engine.taskService completeTask:task.taskId variables:@{ @"workState" : LBWorkPlanned } error:&error]) {
                    NSLog(@"Logbook: %@'s Plan the work not done with its job: %@", order, error.localizedDescription);
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:LBWorkflowDidSettleNotification object:self];
        });
    });
}

- (void)registerTasks {
    LBOrderTask *received = [[LBOrderTask alloc] init];
    received.coordinator = _coordinator;
    received.orderClass = [PurchaseOrder class];
    received.work = ^BOOL(PurchaseOrder *order, WFDelegateExecution *execution, NSError **error) {
        return [execution setVariable:@"fullyReceived" value:@(order.isFullyReceived) error:error];
    };
    [_engine registerDelegate:received forName:@"orderReceived"];
    LBOrderTask *close = [[LBOrderTask alloc] init];
    close.coordinator = _coordinator;
    close.orderClass = [PurchaseOrder class];
    close.work = ^BOOL(PurchaseOrder *order, WFDelegateExecution *execution, NSError **error) {
        return [order lb_close:error];
    };
    [_engine registerDelegate:close forName:@"closeOrder"];
    LBOrderTask *shipped = [[LBOrderTask alloc] init];
    shipped.coordinator = _coordinator;
    shipped.orderClass = [SaleOrder class];
    shipped.work = ^BOOL(SaleOrder *order, WFDelegateExecution *execution, NSError **error) {
        return [execution setVariable:@"fullyShipped" value:@(order.isFullyShipped) error:error];
    };
    [_engine registerDelegate:shipped forName:@"orderShipped"];
    LBOrderTask *closeSale = [[LBOrderTask alloc] init];
    closeSale.coordinator = _coordinator;
    closeSale.orderClass = [SaleOrder class];
    closeSale.work = ^BOOL(SaleOrder *order, WFDelegateExecution *execution, NSError **error) {
        return [order lb_close:error];
    };
    [_engine registerDelegate:closeSale forName:@"closeSaleOrder"];
    LBOrderTask *closeWork = [[LBOrderTask alloc] init];
    closeWork.coordinator = _coordinator;
    closeWork.orderClass = [Service class];
    closeWork.variable = @"service";
    closeWork.work = ^BOOL(Service *order, WFDelegateExecution *execution, NSError **error) {
        order.workState = LBWorkClosed;
        return YES;
    };
    [_engine registerDelegate:closeWork forName:@"closeWorkOrder"];
    /* A job planned: its date, crew, person and type each of its orders'
       not planned yet, which are planned; then, after this step, their own
       Plan the work done, as their planner would. */
    LBOrderTask *planJob = [[LBOrderTask alloc] init];
    planJob.coordinator = _coordinator;
    planJob.orderClass = [Job class];
    planJob.variable = @"job";
    __weak LBWorkflow *weakSelf = self;
    planJob.work = ^BOOL(Job *job, WFDelegateExecution *execution, NSError **error) {
        NSMutableArray<NSString *> *orders = [NSMutableArray array];
        for (Service *order in job.services) {
            if (![order.workState isEqualToString:LBWorkDraft]) continue;
            order.plannedDate = job.plannedDate;
            order.crew = job.crew;
            order.assignee = job.assignee;
            order.maintenanceType = job.maintenanceType;
            order.workState = LBWorkPlanned;
            if (order.id) [orders addObject:order.id.UUIDString];
        }
        if (orders.count) [weakSelf planOrders:orders];
        return YES;
    };
    [_engine registerDelegate:planJob forName:@"planJobOrders"];
}

- (ODataService *)serviceAtRoot:(NSURL *)root signedIn:(BOOL)signedIn {
    ODataService *service = [WFODataService serviceForEngine:_engine serviceRoot:root];
    if (!signedIn) service.authenticator = [[LBTrialAuthenticator alloc] init];
    return service;
}

- (id<HSAuthenticator>)rolesAuthenticatorOver:(id<HSAuthenticator>)authenticator {
    return [[LBRolesAuthenticator alloc] initWithAuthenticator:authenticator coordinator:_coordinator];
}


@end
