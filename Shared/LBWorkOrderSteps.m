#import "LBWorkOrderSteps.h"
#import "LBPlaces.h"
#import "LBPlaceLists.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "CrewCoverage+CoreDataClass.h"
#import "CrewMembership+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "LBTasks.h"
#import "LBConflicts.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "LBMaintenance.h"
#import "Asset+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "VehicleDriver+CoreDataClass.h"
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>
#import <ORMRuntime/ORMFlowSession.h>
#import "MaintenanceType+CoreDataClass.h"

NSString * const LBPlanWorkOrderForm = @"PlanWorkOrder";
NSString * const LBDoWorkOrderForm = @"DoWorkOrder";
NSString * const LBPlanPlaceWorkOrderForm = @"PlanPlaceWorkOrder";
NSString * const LBDoPlaceWorkOrderForm = @"DoPlaceWorkOrder";
NSString * const LBRaisePlaceWorkOrderForm = @"RaisePlaceWorkOrder";
NSString * const LBRaiseWorkOrderForm = @"RaiseWorkOrder";

/* The same, said of the form's element (as a rule names its keys). */
static BOOL LBRefusedAt(NSError **error, NSString *element, NSString *why) {
    if (error) *error = [NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                                        userInfo:@{ NSLocalizedDescriptionKey: why, @"ORMKeys": @[ element ] }];
    return NO;
}

@implementation LBWorkOrderSteps

+ (BOOL)submitStep:(NSString *)formName ofOrder:(Service *)order store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    NSString *key = order.id.UUIDString;
    if (!key) return LBFail(error, @"The work order has no id.");
    if (store.context.hasChanges && ![store save:error]) return NO;
    /* No server: nothing to go on with. */
    if (!store.serviceRoot) return YES;
    ORMForm *form = [ORMForm formNamed:formName error:error];
    if (!form) return NO;
    ORMFormSession *session = [[ORMFormSession alloc] initWithForm:form given:@{}];
    [session useContext:store.context saving:^BOOL(NSManagedObjectContext *context, NSError **failure) {
        return [store save:failure];
    }];
    session.key = key;
    if (![session open:error]) return NO;
    NSString *instance = [LBTasks instanceOf:session];
    /* The facts at the server before its task is told: offline, the step
       waits. */
    NSError *failure = nil;
    if (![store syncAndWait:&failure]) return [self keep:formName about:key instance:instance in:store waiting:waiting];
    LBTasks *tasks = [[LBTasks alloc] initWithServiceRoot:store.serviceRoot signIn:store.signIn];
    /* A draft just synced: its process may take a moment to start. */
    LBTask *task = nil;
    for (int asked = 0; asked < 10; asked++) {
        failure = nil;
        task = [tasks openTaskOfForm:formName about:key error:&failure];
        if (task || failure) break;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    }
    if (!task && [LBTasks isUnreachable:failure]) return [self keep:formName about:key instance:instance in:store waiting:waiting];
    if (!task) {
        if (failure) {
            if (error) *error = failure;
            return NO;
        }
        return LBFail(error, [NSString stringWithFormat:@"“%@” has no step of %@ open for you: it was saved, and nothing more was done.",
                                                           order.lbOrderTitle,
                                                           [formName hasPrefix:@"Plan"] ? @"planning" : @"work"]);
    }
    if (![tasks submitInstance:instance toTask:task error:&failure]) {
        if ([LBTasks isUnreachable:failure]) return [self keep:formName about:key instance:instance in:store waiting:waiting];
        if (error) *error = failure;
        return NO;
    }
    for (LBPendingSubmission *kept in [store.appState pendingSubmissions]) {
        if ([kept.formName isEqualToString:formName] && [kept.businessKey isEqualToString:key]) [store.appState removeSubmission:kept];
    }
    [store statusChanged];
    return YES;
}

+ (Service *)raiseWorkOrderAtPlace:(FunctionalLocation *)place title:(NSString *)title type:(MaintenanceType *)type store:(LBLocalStore *)store
                              error:(NSError **)error {
    NSError *refused = nil;
    Service *order = [LBMaintenance newWorkOrderAtPlace:place title:title type:type by:store.user error:&refused];
    if (!order) {
        if (error) *error = refused;
        return nil;
    }
    ORMFlowSession *flow = [ORMFlowSession flowNamed:@"PlaceWork" error:error];
    ORMFlowStep *step = [flow beginAt:@"Raise" key:nil error:error];
    ORMForm *form = [step.formName isEqualToString:LBRaisePlaceWorkOrderForm] ? [ORMForm formNamed:step.formName error:error] : nil;
    if (!form) {
        if (error && !*error) LBFail(error, @"The flow PlaceWork has no Raise.");
        [store.context rollback];
        return nil;
    }
    NSDictionary *given = @{ @"workPlace": place.id.UUIDString ?: @"", @"workState": LBWorkDraft, @"enteredBy": store.user.email ?: @"",
                             @"currency": order.currency ?: @"" };
    ORMFormSession *session = [[ORMFormSession alloc] initWithForm:form given:given];
    [session useContext:store.context saving:^BOOL(NSManagedObjectContext *saving, NSError **failure) {
        return [store save:failure];
    }];
    session.key = order.id.UUIDString;
    if (![session open:error] || ![session save:error]) {
        [store.context rollback];
        return nil;
    }
    ORMFlowWay *done = [flow wayOn:@"SubmitDone" control:nil];
    if (done) [flow take:done row:nil result:session.savedKey ?: order.id.UUIDString values:session.values];
    return order;
}

+ (Service *)raiseWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(MaintenanceType *)type store:(LBLocalStore *)store
                              error:(NSError **)error {
    NSString *what = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!asset || !what.length) {
        if (asset) LBRefusedAt(error, @"title", @"Say what the work is for.");
        else LBRefusedAt(error, @"vehicle", @"Choose the asset the work is on.");
        return nil;
    }
    ORMFlowSession *flow = [ORMFlowSession flowNamed:@"Maintenance" error:error];
    ORMFlowStep *step = [flow beginAt:@"WorkOrders" key:nil error:error];
    ORMFlowWay *way = step ? [flow wayOn:@"Trigger" control:@"newWorkOrder"] : nil;
    step = way ? [flow take:way row:nil result:nil values:@{}] : nil;
    if (![step.formName isEqualToString:LBRaiseWorkOrderForm]) {
        if (error && !*error) LBFail(error, @"The flow Maintenance has no New Work Order.");
        return nil;
    }
    ORMForm *form = [ORMForm formNamed:step.formName error:error];
    if (!form) return nil;
    NSManagedObjectContext *context = store.context;
    User *user = store.user;
    Service *order = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Service class]) inManagedObjectContext:context];
    order.id = [NSUUID UUID];
    order.vehicle = (Vehicle *)asset;
    order.enteredBy = user;
    order.currency = asset.owner.lbCurrency ?: user.lbCurrency;
    order.workState = LBWorkDraft;
    order.title = what;
    order.maintenanceType = type ?: [LBMaintenance defaultTypeInContext:context];
    NSMutableDictionary *given = [@{ @"workState": LBWorkDraft, @"enteredBy": user.email ?: @"", @"currency": order.currency ?: @"" } mutableCopy];
    [given addEntriesFromDictionary:step.given];
    ORMFormSession *session = [[ORMFormSession alloc] initWithForm:form given:given];
    [session useContext:context saving:^BOOL(NSManagedObjectContext *saving, NSError **failure) {
        return [store save:failure];
    }];
    session.key = order.id.UUIDString;
    if (![session open:error] || ![session save:error]) {
        [context rollback];
        return nil;
    }
    ORMFlowWay *done = [flow wayOn:@"SubmitDone" control:nil];
    if (done) [flow take:done row:nil result:session.savedKey ?: order.id.UUIDString values:session.values];
    return order;
}

+ (BOOL)keep:(NSString *)formName about:(NSString *)key instance:(NSString *)instance in:(LBLocalStore *)store waiting:(BOOL *)waiting {
    [store.appState keepSubmissionOfForm:formName about:key taskName:nil instance:instance];
    [store statusChanged];
    if (waiting) *waiting = YES;
    return YES;
}

+ (NSString *)flowOfOrder:(Service *)order {
    return order.workPlace ? @"PlaceWork" : @"Maintenance";
}

+ (NSString *)planFormOfOrder:(Service *)order {
    return order.workPlace ? LBPlanPlaceWorkOrderForm : LBPlanWorkOrderForm;
}

+ (NSString *)doFormOfOrder:(Service *)order {
    return order.workPlace ? LBDoPlaceWorkOrderForm : LBDoWorkOrderForm;
}

+ (NSArray<User *> *)assigneesAtPlace:(FunctionalLocation *)place {
    NSMutableArray<User *> *keepers = [NSMutableArray array];
    NSMutableArray<User *> *members = [NSMutableArray array];
    for (FunctionalLocation *up = place; up; up = up.container) {
        if (up.keeper && ![keepers containsObject:up.keeper]) [keepers addObject:up.keeper];
        for (CrewCoverage *coverage in up.crewCoverages) {
            for (CrewMembership *membership in coverage.crew.crewMemberships) {
                User *member = membership.member;
                if (!membership.isDeleted && member && [membership.standing isEqualToString:LBStandingMember] && ![members containsObject:member])
                    [members addObject:member];
            }
        }
    }
    [members removeObjectsInArray:keepers];
    NSComparator byName = ^NSComparisonResult(User *a, User *b) { return [a.lbTitle localizedCaseInsensitiveCompare:b.lbTitle]; };
    [keepers sortUsingComparator:byName];
    [members sortUsingComparator:byName];
    return [keepers arrayByAddingObjectsFromArray:members];
}

+ (NSArray<User *> *)assigneesOfOrder:(Service *)order {
    if (order.workPlace) return [self assigneesAtPlace:order.workPlace];
    Asset *asset = order.vehicle;
    NSMutableArray<User *> *users = [NSMutableArray array];
    if (asset.owner) [users addObject:asset.owner];
    NSMutableArray<User *> *drivers = [NSMutableArray array];
    for (VehicleDriver *driver in asset.vehicleDrivers) {
        if (!driver.isDeleted && driver.user && ![users containsObject:driver.user] && ![drivers containsObject:driver.user])
            [drivers addObject:driver.user];
    }
    [drivers sortUsingComparator:^NSComparisonResult(User *a, User *b) {
        return [a.lbTitle localizedCaseInsensitiveCompare:b.lbTitle];
    }];
    [users addObjectsFromArray:drivers];
    return users;
}

+ (BOOL)mayPlan:(Service *)order {
    return [order.workState isEqualToString:LBWorkDraft] || [order.workState isEqualToString:LBWorkPlanned];
}

+ (BOOL)mayDo:(Service *)order {
    return order.lb_isOpenWorkOrder && ![order.workState isEqualToString:LBWorkDraft];
}

@end
