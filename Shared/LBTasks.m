#import "LBTasks.h"
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>
#import <ORMRuntime/ORMFlowSession.h>
#import "LBConflicts.h"
#import "LBLocalStore.h"
#import "LBServerCalls.h"

NSNotificationName const LBTasksDidChangeNotification = @"LBTasksDidChange";

static NSString * const LBModelFormPrefix = @"ormkit:form:";
static NSString * const LBModelFlowPrefix = @"ormkit:flow:";

@interface LBTask ()
@property (nonatomic, readwrite, copy) NSString *taskId;
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, copy) NSString *formKey;
@property (nonatomic, readwrite, copy) NSString *businessKey;
@property (nonatomic, readwrite, strong) NSDate *createdAt;
@end

@implementation LBTask

/* "Purchasing.flow#Confirm": the file and the entry. */
- (NSArray<NSString *> *)flowParts {
    if (![_formKey hasPrefix:LBModelFlowPrefix]) return nil;
    NSArray *parts = [[_formKey substringFromIndex:LBModelFlowPrefix.length] componentsSeparatedByString:@"#"];
    return parts.count == 2 && [parts[0] hasSuffix:@".flow"] && [parts[1] length] ? parts : nil;
}

- (NSString *)flowName {
    return [[self flowParts].firstObject stringByDeletingPathExtension];
}

- (NSString *)entryName {
    return [self flowParts].lastObject;
}

- (NSString *)formName {
    if ([_formKey hasPrefix:LBModelFormPrefix]) return [_formKey substringFromIndex:LBModelFormPrefix.length];
    NSString *flowName = self.flowName;
    if (!flowName) return nil;
    ORMFlowSession *flow = [ORMFlowSession flowNamed:flowName error:NULL];
    return [flow beginAt:self.entryName key:nil error:NULL].formName;
}

@end

@interface LBTaskStep ()
@property (nonatomic, readwrite, copy) NSString *formName;
@property (nonatomic, readwrite, copy) NSString *key;
@property (nonatomic, readwrite, copy) NSString *businessKey;
@property (nonatomic, readwrite, copy) NSDictionary *given;
/* Its form's task and no other step's. */
@property (nonatomic) BOOL formAlone;
@end

@implementation LBTaskStep
+ (instancetype)stepOfForm:(NSString *)formName on:(NSString *)key about:(NSString *)businessKey given:(NSDictionary *)given {
    LBTaskStep *step = [[self alloc] init];
    step.formName = formName;
    step.key = key;
    step.businessKey = businessKey;
    step.given = given;
    return step;
}
@end

@implementation LBTasks {
    LBServerCalls *_server;
}

- (instancetype)initWithServiceRoot:(NSURL *)serviceRoot signIn:(ODataSignIn *)signIn {
    if ((self = [super init])) {
        _workflowRoot = [[NSURL URLWithString:@"../workflow/" relativeToURL:serviceRoot] absoluteURL];
        _server = [[LBServerCalls alloc] initWithSignIn:signIn];
    }
    return self;
}

- (NSArray<LBTask *> *)openTasks:(NSError **)error {
    /* Each task's BusinessKey (which order it is of) is its own property
       (WorkflowKit's, its process instance's): under Tasks.Work, the scope
       a signed-in user has. Tasks expanded to their ProcessInstance read
       the instances, an operator's (Operations.Read), and were refused. */
    NSURL *url = [NSURL URLWithString:@"Tasks?$select=TaskId,Name,CreatedAt,BusinessKey&$expand=Form($select=FormKey)&$orderby=CreatedAt"
                        relativeToURL:_workflowRoot];
    NSData *data = [_server send:[NSMutableURLRequest requestWithURL:url] error:error];
    NSDictionary *body = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:error] : nil;
    if (![body isKindOfClass:[NSDictionary class]]) return nil;
    NSISO8601DateFormatter *dates = [[NSISO8601DateFormatter alloc] init];
    dates.formatOptions |= NSISO8601DateFormatWithFractionalSeconds;
    NSMutableArray *tasks = [NSMutableArray array];
    for (NSDictionary *row in body[@"value"]) {
        LBTask *task = [[LBTask alloc] init];
        task.taskId = [row[@"TaskId"] description];
        task.name = [row[@"Name"] description] ?: @"";
        id form = row[@"Form"];
        task.formKey = [form isKindOfClass:[NSDictionary class]] && [form[@"FormKey"] isKindOfClass:[NSString class]] ? form[@"FormKey"] : nil;
        task.businessKey = [row[@"BusinessKey"] isKindOfClass:[NSString class]] ? row[@"BusinessKey"] : nil;
        NSString *created = [row[@"CreatedAt"] isKindOfClass:[NSString class]] ? row[@"CreatedAt"] : nil;
        task.createdAt = created ? ([dates dateFromString:created] ?: [[NSISO8601DateFormatter new] dateFromString:created]) : nil;
        [tasks addObject:task];
    }
    return tasks;
}

/* The text of an element of the instance, escaped. */
static NSString *LBInstanceElement(NSString *name, NSString *inner) {
    return [NSString stringWithFormat:@"<%@>%@</%@>", name, inner, name];
}

static NSString *LBEscaped(NSString *text) {
    NSMutableString *escaped = [text mutableCopy] ?: [NSMutableString string];
    [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:NSMakeRange(0, escaped.length)];
    return escaped;
}

+ (NSString *)instanceOf:(ORMFormSession *)session {
    ORMForm *form = session.form;
    NSMutableString *inner = [NSMutableString string];
    for (ORMFormElement *element in form.elements) {
        [inner appendString:LBInstanceElement(element.name, LBEscaped([[session valueForElement:element.name] description]))];
    }
    for (NSString *name in [form repeatNames]) {
        ORMForm *repeat = [form repeatNamed:name];
        for (NSDictionary *row in [session rowsOfRepeat:name]) {
            NSMutableString *cells = [NSMutableString string];
            for (ORMFormElement *element in repeat.elements) {
                [cells appendString:LBInstanceElement(element.name, LBEscaped([row[element.name] description]))];
            }
            [inner appendString:LBInstanceElement(name, cells)];
        }
    }
    return LBInstanceElement(form.entityName ?: @"instance", inner);
}

- (BOOL)submitForm:(ORMFormSession *)session toTask:(LBTask *)task error:(NSError **)error {
    return [self submitInstance:[LBTasks instanceOf:session] toTask:task error:error];
}

+ (BOOL)isUnreachable:(NSError *)error {
    return [LBServerCalls isUnreachable:error];
}

- (BOOL)submitWaiting:(LBPendingSubmission *)waiting in:(LBAppState *)state error:(NSError **)error {
    NSError *failure = nil;
    LBTask *task = [self openTaskOfForm:waiting.formName about:waiting.businessKey error:&failure];
    if (!task && !failure) {
        failure = LBServerError(@"Its task is not open at the server: done another way, or not reached yet. Start it again, or wait.", 404);
    }
    if (task && [self submitInstance:waiting.instance toTask:task error:&failure]) {
        [state removeSubmission:waiting];
        return YES;
    }
    [state noteSubmission:waiting failed:failure.localizedDescription ?: @"Not submitted."];
    if (error) *error = failure;
    return NO;
}

/* The steps being submitted, by whoever holds them. */
static NSMutableSet<NSManagedObjectID *> *LBHeld;

+ (BOOL)hold:(LBPendingSubmission *)waiting {
    if (!LBHeld) LBHeld = [NSMutableSet set];
    if (!waiting.managedObjectContext || [LBHeld containsObject:waiting.objectID]) return NO;
    [LBHeld addObject:waiting.objectID];
    return YES;
}

+ (void)letGo:(LBPendingSubmission *)waiting {
    [LBHeld removeObject:waiting.objectID];
}

- (NSUInteger)submitWaitingIn:(LBAppState *)state {
    NSUInteger submitted = 0;
    for (LBPendingSubmission *waiting in [state pendingSubmissions]) {
        if (![LBTasks hold:waiting]) continue;
        NSManagedObjectID *held = waiting.objectID;
        NSError *error = nil;
        BOOL went = [self submitWaiting:waiting in:state error:&error];
        [LBHeld removeObject:held];
        if (went) submitted++;
        else if ([LBTasks isUnreachable:error]) break;
    }
    return submitted;
}

- (BOOL)submitInstance:(NSString *)instance toTask:(LBTask *)task error:(NSError **)error {
    NSString *path = [NSString stringWithFormat:@"Tasks('%@')/WorkflowKit.SubmitForm", task.taskId];
    if (![_server post:@{ @"Instance" : instance ?: @"" } to:[NSURL URLWithString:path relativeToURL:_workflowRoot] error:error]) return NO;
    [self noteChange];
    return YES;
}

- (LBTask *)openTaskOfForm:(NSString *)formName about:(NSString *)businessKey error:(NSError **)error {
    NSArray<LBTask *> *open = [self openTasks:error];
    if (!open) return nil;
    for (LBTask *task in open) {
        if ([task.formName isEqualToString:formName] && [task.businessKey isEqualToString:businessKey]) return task;
    }
    if (error) *error = nil;
    return nil;
}

- (void)noteChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:LBTasksDidChangeNotification object:self];
}

/* The step's form opened on its object as it now is, as the instance its
   task takes. */
+ (NSString *)instanceOfStep:(LBTaskStep *)step form:(NSString *)formName store:(LBLocalStore *)store error:(NSError **)error {
    ORMForm *form = [ORMForm formNamed:formName error:error];
    if (!form) return nil;
    ORMFormSession *session = [[ORMFormSession alloc] initWithForm:form given:step.given];
    [session useContext:store.context saving:^BOOL(NSManagedObjectContext *context, NSError **failure) {
        return [store save:failure];
    }];
    session.key = step.key;
    return [session open:error] ? [LBTasks instanceOf:session] : nil;
}

/* Of the open tasks, the step's: its form's, else whichever is about it. */
static LBTask *LBTaskOfStep(LBTaskStep *step, NSArray<LBTask *> *open) {
    LBTask *other = nil;
    for (LBTask *task in open) {
        if (![task.businessKey isEqualToString:step.businessKey]) continue;
        if ([task.formName isEqualToString:step.formName]) return task;
        if (!other && task.formName && !step.formAlone) other = task;
    }
    return other;
}

+ (BOOL)submitSteps:(NSArray<LBTaskStep *> *)steps asking:(NSUInteger)times store:(LBLocalStore *)store waiting:(BOOL *)waiting
           unopened:(NSArray<NSString *> **)unopened error:(NSError **)error {
    if (waiting) *waiting = NO;
    if (unopened) *unopened = @[];
    if (store.context.hasChanges && ![store save:error]) return NO;
    /* No server: nothing to go on with. */
    if (!store.serviceRoot || !steps.count) return YES;
    /* Opened before the sync, as they were set here. */
    NSMutableArray<NSString *> *instances = [NSMutableArray array];
    for (LBTaskStep *step in steps) {
        NSString *instance = [self instanceOfStep:step form:step.formName store:store error:error];
        if (!instance) return NO;
        [instances addObject:instance];
    }
    BOOL (^keepFrom)(NSUInteger) = ^BOOL(NSUInteger first) {
        for (NSUInteger i = first; i < steps.count; i++) {
            [store.appState keepSubmissionOfForm:steps[i].formName about:steps[i].businessKey taskName:nil instance:instances[i]];
        }
        [store statusChanged];
        if (waiting) *waiting = YES;
        return YES;
    };
    /* The facts at the server before its tasks are told: offline, the
       steps wait. */
    NSError *failure = nil;
    if (![store syncAndWait:&failure]) return keepFrom(0);
    LBTasks *tasks = [[LBTasks alloc] initWithServiceRoot:store.serviceRoot signIn:store.signIn];
    NSArray<LBTask *> *open = nil;
    for (NSUInteger asked = 0; asked < MAX(times, 1); asked++) {
        failure = nil;
        open = [tasks openTasks:&failure];
        NSUInteger found = 0;
        for (LBTaskStep *step in steps) if (LBTaskOfStep(step, open)) found++;
        if (!open || found == steps.count) break;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    }
    if (!open && [LBTasks isUnreachable:failure]) return keepFrom(0);
    if (!open) {
        if (error) *error = failure;
        return NO;
    }
    NSMutableArray<NSString *> *none = [NSMutableArray array];
    NSError *refused = nil;
    for (NSUInteger i = 0; i < steps.count; i++) {
        LBTaskStep *step = steps[i];
        LBTask *task = LBTaskOfStep(step, open);
        if (!task) {
            [none addObject:step.businessKey];
            continue;
        }
        NSString *instance = [task.formName isEqualToString:step.formName] ? instances[i]
                                                                          : [self instanceOfStep:step form:task.formName store:store error:&failure];
        if (!instance || ![tasks submitInstance:instance toTask:task error:&failure]) {
            if (instance && [LBTasks isUnreachable:failure]) {
                if (unopened) *unopened = none;
                return keepFrom(i);
            }
            if (!refused) refused = failure;
            continue;
        }
        for (LBPendingSubmission *kept in [store.appState pendingSubmissions]) {
            if ([kept.formName isEqualToString:step.formName] && [kept.businessKey isEqualToString:step.businessKey]) [store.appState removeSubmission:kept];
        }
    }
    [store statusChanged];
    if (unopened) *unopened = none;
    if (refused && error) *error = refused;
    return refused == nil;
}

+ (BOOL)submitForm:(NSString *)formName on:(NSString *)key about:(NSString *)businessKey given:(NSDictionary *)given asking:(NSUInteger)times
             store:(LBLocalStore *)store waiting:(BOOL *)waiting submitted:(BOOL *)submitted error:(NSError **)error {
    NSArray<NSString *> *unopened = nil;
    LBTaskStep *step = [LBTaskStep stepOfForm:formName on:key about:businessKey given:given];
    step.formAlone = YES;
    BOOL done = [self submitSteps:@[ step ] asking:times store:store waiting:waiting unopened:&unopened error:error];
    if (submitted) *submitted = done && !unopened.count;
    return done;
}

@end
