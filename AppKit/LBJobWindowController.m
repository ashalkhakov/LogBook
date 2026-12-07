#import "LBJobWindowController.h"
#import "LBProcedures.h"
#import "LBWorkOrderWindowController.h"
#import "LBFormValues.h"
#import "LBTasks.h"
#import "LBJobLists.h"
#import <ORMRuntime/ORMFlowSession.h>

@interface LBJobWindowController ()
@property (nonatomic, readwrite, copy) NSArray<Service *> *orders;
@property (nonatomic, readwrite, strong) LBFormValues *planForm;
@end

@implementation LBJobWindowController {
    ORMFlowSession *_flow;
    NSError *_flowError;
}

- (instancetype)initWithStore:(LBStore *)store job:(Job *)job {
    if ((self = [super initWithStore:store nibName:@"Job"])) {
        _job = [self own:job];
        _orders = @[];
        NSError *error = nil;
        _flow = [ORMFlowSession flowNamed:@"Jobs" error:&error];
        if (!_flow) _flowError = error;
    }
    return self;
}

- (ORMFlowSession *)flow {
    return _flow;
}

- (NSString *)businessKey {
    return _job.id.UUIDString;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    LBDayPickersInUTC(_planPanel.contentView);
    _ordersTable.target = self;
    _ordersTable.doubleAction = @selector(openOrder:);
}

- (void)readAgain {
    if (_job.id) {
        [self fetch:[Job class] where:[NSPredicate predicateWithFormat:@"id == %@", _job.id] sortedBy:nil];
        [self fetch:[Service class] where:[NSPredicate predicateWithFormat:@"job == %@", _job] sortedBy:nil];
    }
    self.orders = _job.lbOrders;
    [self willChangeValueForKey:@"job"];
    [self didChangeValueForKey:@"job"];
}

/* Opened for its task: that step's sheet over it at once. */
- (void)screenDidShow {
    [super screenDidShow];
    if (!self.task.entryName || ![self.task.flowName isEqualToString:@"Jobs"] || self.window.attachedSheet) return;
    [self openStep:self.task.entryName];
}

- (void)openStep:(NSString *)entry {
    if (!_job.id || ![self commitEdits]) return;
    NSError *error = nil;
    ORMFlowStep *step = [_flow beginAt:entry key:_job.id.UUIDString error:&error];
    if (!step) return [self reportError:error ?: _flowError];
    if (![step.formName isEqualToString:@"PlanJob"]) {
        return [self refuse:[NSString stringWithFormat:@"%@ has no view in the job's window.", step.formName]];
    }
    LBFormValues *values = [self valuesOfForm:step.formName given:step.given object:_job];
    if (!values) return;
    /* Its day, today where none is yet: a picker shows one always. */
    if (![values valueForKey:@"plannedDate"]) [values setValue:LBDay([NSDate date]) forKey:@"plannedDate"];
    self.planForm = values;
    [self.window beginSheet:_planPanel completionHandler:nil];
}

- (IBAction)planJob:(id)sender {
    [self openStep:@"Plan"];
}

- (IBAction)submitStep:(id)sender {
    if (!_planForm || ![self submitForm:_planForm sheet:_planPanel]) return;
    [self endStep];
}

- (void)endStep {
    NSWindow *sheet = self.window.attachedSheet;
    if (sheet) [self.window endSheet:sheet];
    [sheet orderOut:nil];
    self.planForm = nil;
    [self readAgain];
}

- (IBAction)dismissForm:(id)sender {
    [self.context rollback];
    [self endStep];
}

- (void)cancelOperation:(id)sender {
    if (self.window.attachedSheet) [self dismissForm:sender];
}

- (IBAction)openOrder:(id)sender {
    NSArray *chosen = _ordersList.selectedObjects;
    if (chosen.count != 1) return;
    LBWorkOrderWindowController *screen = [[LBWorkOrderWindowController alloc] initWithStore:self.store service:chosen.firstObject];
    screen.quiet = self.quiet;
    [screen showWindow:sender];
}

@end
