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
#import "LBOrdersChange.h"
#import "LBWorkRequests.h"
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

/* The session opened and saved. What it refused it says by its elements,
   and not as an error: made one here, each reason at its element. */
static BOOL LBSaveSession(ORMFormSession *session, NSError **error) {
    NSError *failure = nil;
    if (session && [session open:&failure] && [session save:&failure]) return YES;
    NSMutableArray<NSError *> *each = [NSMutableArray array];
    for (NSString *element in [session.errors.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [each addObject:[NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                                        userInfo:@{ NSLocalizedDescriptionKey: session.errors[element], @"ORMKeys": @[ element ] }]];
    }
    if (each.count == 1) failure = each.firstObject;
    else if (each.count) failure = [NSError errorWithDomain:NSCocoaErrorDomain code:NSValidationMultipleErrorsError userInfo:@{ NSDetailedErrorsKey: each }];
    if (error && failure) *error = failure;
    return NO;
}

@implementation LBWorkOrderSteps

+ (BOOL)submitStep:(NSString *)formName ofOrder:(Service *)order store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    NSString *key = order.id.UUIDString;
    if (!key) return LBFail(error, @"The work order has no id.");
    if (store.context.hasChanges && ![store save:error]) return NO;
    BOOL submitted = NO;
    if (![LBTasks submitForm:formName on:key about:key given:@{} asking:10 store:store waiting:waiting submitted:&submitted error:error]) return NO;
    if (submitted) return YES;
    return LBFail(error, [NSString stringWithFormat:@"“%@” has no step of %@ open for you: it was saved, and nothing more was done.",
                                                    order.lbOrderTitle, [formName hasPrefix:@"Plan"] ? @"planning" : @"work"]);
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
    if (!LBSaveSession(session, error)) {
        [context rollback];
        return nil;
    }
    ORMFlowWay *done = [flow wayOn:@"SubmitDone" control:nil];
    if (done) [flow take:done row:nil result:session.savedKey ?: order.id.UUIDString values:session.values];
    return order;
}

#pragma mark Several at once, and putting one off

/* The step open of an order: its planning while a draft, then its work. */
static LBTaskStep *LBOpenStep(Service *order) {
    NSString *key = order.id.UUIDString ?: @"";
    return [LBTaskStep stepOfForm:[order.workState isEqualToString:LBWorkDraft] ? order.lb_planFormName : order.lb_doFormName on:key about:key given:@{}];
}

/* The steps submitted, their facts set; those the server has no task of
   said so, the facts saved all the same. One cancelled before the server
   ever had it has none: no process was started, and there is nothing to
   say. */
+ (BOOL)submitSteps:(NSArray<LBTaskStep *> *)steps cancelled:(NSArray<Service *> *)cancelled store:(LBLocalStore *)store waiting:(BOOL *)waiting
              error:(NSError **)error {
    NSArray<NSString *> *unopened = nil;
    NSManagedObjectContext *context = store.context;
    if (context.hasChanges && ![store save:error]) {
        [context rollback];
        return NO;
    }
    if (![LBTasks submitSteps:steps asking:10 store:store waiting:waiting unopened:&unopened error:error]) return NO;
    NSMutableSet<NSString *> *left = [NSMutableSet setWithArray:unopened ?: @[]];
    for (Service *order in cancelled) if (order.id) [left removeObject:order.id.UUIDString];
    if (!left.count) return YES;
    return LBFail(error, [NSString stringWithFormat:@"%lu of %lu had no step open for you at the server: they were saved, and nothing more was done.",
                                                    (unsigned long)left.count, (unsigned long)steps.count]);
}

+ (BOOL)saveRequest:(WorkRequest *)request store:(LBLocalStore *)store error:(NSError **)error {
    request.title = [request.title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSManagedObjectContext *context = store.context;
    if (!LBRaisable(request.vehicle, @"vehicle", @"Choose the asset the work is on.", request.title, error)) {
        [context rollback];
        return NO;
    }
    ORMForm *form = [ORMForm formNamed:@"RequestWork" error:error];
    ORMFormSession *session = form ? [[ORMFormSession alloc] initWithForm:form given:request.lb_given] : nil;
    [session useContext:context saving:^BOOL(NSManagedObjectContext *saving, NSError **failure) { return [store save:failure]; }];
    session.key = request.id.UUIDString;
    if (LBSaveSession(session, error)) return YES;
    [context rollback];
    return NO;
}

+ (Service *)raiseWorkOrderOfRequest:(WorkRequest *)request store:(LBLocalStore *)store error:(NSError **)error {
    Service *order = [request lb_newOrderBy:store.user error:error];
    if (!order) return nil;
    ORMFlowSession *flow = [ORMFlowSession flowNamed:@"Maintenance" error:error];
    ORMFlowStep *step = flow ? [self newWorkOrderStepOf:flow error:error] : nil;
    if (!step) {
        [store.context rollback];
        return nil;
    }
    return [self raise:order on:flow at:step store:store error:error];
}

+ (BOOL)applyChange:(LBOrdersChange *)change store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    if (!change.canApply) return LBFail(error, change.problem);
    NSMutableArray<LBTaskStep *> *steps = [NSMutableArray array];
    for (Service *order in [change apply]) {
        NSString *key = order.id.UUIDString ?: @"";
        [steps addObject:[LBTaskStep stepOfForm:order.lb_planFormName on:key about:key given:@{}]];
    }
    return [self submitSteps:steps cancelled:@[] store:store waiting:waiting error:error];
}

+ (BOOL)cancelOrders:(NSArray<Service *> *)orders store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    NSString *why = [LBOrdersChange problemWithOrders:orders by:store.user];
    if (why) return LBFail(error, why);
    NSMutableArray<LBTaskStep *> *steps = [NSMutableArray array];
    for (Service *order in orders) {
        [steps addObject:LBOpenStep(order)];
        order.workState = LBWorkCancelled;
    }
    return [self submitSteps:steps cancelled:orders store:store waiting:waiting error:error];
}

+ (Service *)putOffOrder:(Service *)order to:(NSDate *)day store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    LBTaskStep *step = LBOpenStep(order);
    Service *again = [order lb_putOffTo:day by:store.user error:error];
    if (!again) return nil;
    NSMutableArray<LBTaskStep *> *steps = [NSMutableArray arrayWithObject:step];
    if ([again lb_isKeptBy:store.user]) {
        again.workState = LBWorkPlanned;
        NSString *key = again.id.UUIDString;
        [steps addObject:[LBTaskStep stepOfForm:again.lb_planFormName on:key about:key given:@{}]];
    }
    return [self submitSteps:steps cancelled:@[ order ] store:store waiting:waiting error:error] ? again : nil;
}

@end
