#import "LBWorkOrderSteps.h"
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

NSString * const LBPlanWorkOrderForm = @"PlanWorkOrder";
NSString * const LBDoWorkOrderForm = @"DoWorkOrder";

static BOOL LBRefused(NSError **error, NSString *why) {
    if (error) *error = [NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                                        userInfo:@{ NSLocalizedDescriptionKey: why }];
    return NO;
}

@implementation LBWorkOrderSteps

+ (BOOL)submitStep:(NSString *)formName ofOrder:(Service *)order store:(LBLocalStore *)store waiting:(BOOL *)waiting error:(NSError **)error {
    if (waiting) *waiting = NO;
    NSString *key = order.id.UUIDString;
    if (!key) return LBRefused(error, @"The work order has no id.");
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
        return LBRefused(error, [NSString stringWithFormat:@"“%@” has no step of %@ open for you: it was saved, and nothing more was done.",
                                                           order.lbOrderTitle, [formName isEqualToString:LBPlanWorkOrderForm] ? @"planning" : @"work"]);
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

+ (BOOL)keep:(NSString *)formName about:(NSString *)key instance:(NSString *)instance in:(LBLocalStore *)store waiting:(BOOL *)waiting {
    [store.appState keepSubmissionOfForm:formName about:key taskName:nil instance:instance];
    [store statusChanged];
    if (waiting) *waiting = YES;
    return YES;
}

+ (NSArray<User *> *)assigneesOfOrder:(Service *)order {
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
