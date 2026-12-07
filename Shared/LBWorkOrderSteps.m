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

/* What the work is for, trimmed; nil, and why at the element, without
   the asset or place, or a title. */
static NSString *LBRaisable(id where, NSString *element, NSString *whereWhy, NSString *title, NSError **error) {
    NSString *what = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *why = !where ? whereWhy : !what.length ? @"Say what the work is for." : nil;
    if (!why) return what;
    if (error) *error = [NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                                        userInfo:@{ NSLocalizedDescriptionKey: why, @"ORMKeys": @[ where ? @"title" : element ] }];
    return nil;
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
    NSString *what = LBRaisable(place, @"workPlace", @"Choose the place the work is at.", title, error);
    if (!what) return nil;
    ORMFlowSession *flow = [ORMFlowSession flowNamed:@"PlaceWork" error:error];
    ORMFlowStep *step = [flow beginAt:@"Raise" key:nil error:error];
    if (![step.formName isEqualToString:LBRaisePlaceWorkOrderForm]) {
        if (error && !*error) LBFail(error, @"The flow PlaceWork has no Raise.");
        return nil;
    }
    Service *order = [Service lb_newDraftAtPlace:place by:store.user];
    order.title = what;
    if (type) order.maintenanceType = type;
    return [self raise:order on:flow at:step store:store error:error];
}

+ (Service *)raiseWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(MaintenanceType *)type store:(LBLocalStore *)store
                              error:(NSError **)error {
    NSString *what = LBRaisable(asset, @"vehicle", @"Choose the asset the work is on.", title, error);
    if (!what) return nil;
    ORMFlowSession *flow = [ORMFlowSession flowNamed:@"Maintenance" error:error];
    ORMFlowStep *step = flow ? [self newWorkOrderStepOf:flow error:error] : nil;
    if (!step) return nil;
    Service *order = [Service lb_newDraftOfAsset:asset by:store.user];
    order.title = what;
    if (type) order.maintenanceType = type;
    return [self raise:order on:flow at:step store:store error:error];
}

+ (ORMFlowStep *)newWorkOrderStepOf:(ORMFlowSession *)flow error:(NSError **)error {
    ORMFlowStep *step = [flow beginAt:@"WorkOrders" key:nil error:error];
    ORMFlowWay *way = step ? [flow wayOn:@"Trigger" control:@"newWorkOrder"] : nil;
    step = way ? [flow take:way row:nil result:nil values:@{}] : nil;
    if ([step.formName isEqualToString:LBRaiseWorkOrderForm]) return step;
    if (error && !*error) LBFail(error, @"The flow Maintenance has no New Work Order.");
    return nil;
}

/* The draft saved through the step's form, its rules checked; the flow
   then taken on. Nothing kept where it is refused. */
+ (Service *)raise:(Service *)order on:(ORMFlowSession *)flow at:(ORMFlowStep *)step store:(LBLocalStore *)store error:(NSError **)error {
    NSManagedObjectContext *context = store.context;
    ORMForm *form = [ORMForm formNamed:step.formName error:error];
    NSMutableDictionary *given = [order.lb_draftGiven mutableCopy];
    [given addEntriesFromDictionary:step.given];
    ORMFormSession *session = form ? [[ORMFormSession alloc] initWithForm:form given:given] : nil;
    [session useContext:context saving:^BOOL(NSManagedObjectContext *saving, NSError **failure) {
        return [store save:failure];
    }];
    session.key = order.id.UUIDString;
    if (!session || ![session open:error] || ![session save:error]) {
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

@end
