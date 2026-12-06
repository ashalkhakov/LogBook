#import "LBWorkOrderWindowController.h"
#import "LBProcedures.h"
#import "LBFormValues.h"
#import "LBTasks.h"
#import "LBWorkOrderSteps.h"
#import "LBPartsPanelController.h"
#import "Service+CoreDataClass.h"
#import "Asset+CoreDataClass.h"
#import <ORMRuntime/ORMFlowSession.h>

@interface LBWorkOrderWindowController ()
@property (nonatomic, readwrite, strong) LBFormValues *planForm;
@property (nonatomic, readwrite, strong) LBFormValues *doForm;
@property (nonatomic, readwrite, strong) LBFormValues *planPlaceForm;
@property (nonatomic, readwrite, strong) LBFormValues *doPlaceForm;
@property (nonatomic, readwrite, strong) LBPartsPanelController *partsPanel;
@end

@implementation LBWorkOrderWindowController {
    ORMFlowSession *_flow;
    NSError *_flowError;
}

- (instancetype)initWithStore:(LBStore *)store service:(Service *)service {
    if ((self = [super initWithStore:store nibName:@"WorkOrder"])) {
        _service = [self own:service];
        NSError *error = nil;
        _flow = [ORMFlowSession flowNamed:[LBWorkOrderSteps flowOfOrder:_service] error:&error];
        if (!_flow) _flowError = error;
    }
    return self;
}

- (ORMFlowSession *)flow {
    return _flow;
}

- (NSString *)businessKey {
    return _service.id.UUIDString;
}

- (NSArray<NSArrayController *> *)editedControllers {
    NSMutableArray *edited = [NSMutableArray array];
    if (_workItems) [edited addObject:_workItems];
    if (_placeWorkItems) [edited addObject:_placeWorkItems];
    return edited;
}

- (void)readAgain {
    if (_service.id) [self fetch:[Service class] where:[NSPredicate predicateWithFormat:@"id == %@", _service.id] sortedBy:nil];
    [self willChangeValueForKey:@"service"];
    [self didChangeValueForKey:@"service"];
}

/* Opened for one of its tasks: that step's sheet over it at once. */
- (void)screenDidShow {
    [super screenDidShow];
    if (!self.task.entryName || ![self.task.flowName isEqualToString:[LBWorkOrderSteps flowOfOrder:_service]] || self.window.attachedSheet) return;
    [self openStep:self.task.entryName];
}

/* The flow's entry's step: its form on the order, in its sheet. */
- (void)openStep:(NSString *)entry {
    if (!_service.id || ![self commitEdits]) return;
    NSError *error = nil;
    ORMFlowStep *step = [_flow beginAt:entry key:_service.id.UUIDString error:&error];
    if (!step) return [self reportError:error ?: _flowError];
    LBFormValues *values = [self valuesOfForm:step.formName given:step.given object:_service];
    if (!values) return;
    /* A plan's day, today where none is yet: a picker shows one always. */
    if ([step.formName hasPrefix:@"Plan"] && ![values valueForKey:@"plannedDate"]) [values setValue:LBDay([NSDate date]) forKey:@"plannedDate"];
    if ([step.formName isEqualToString:LBPlanWorkOrderForm]) {
        self.planForm = values;
        [self.window beginSheet:_planPanel completionHandler:nil];
    } else if ([step.formName isEqualToString:LBPlanPlaceWorkOrderForm]) {
        self.planPlaceForm = values;
        [self.window beginSheet:_planPlacePanel completionHandler:nil];
    } else if ([step.formName isEqualToString:LBDoWorkOrderForm]) {
        self.doForm = values;
        [self.window beginSheet:_doPanel completionHandler:nil];
    } else if ([step.formName isEqualToString:LBDoPlaceWorkOrderForm]) {
        self.doPlaceForm = values;
        [self.window beginSheet:_doPlacePanel completionHandler:nil];
    } else {
        [self refuse:[NSString stringWithFormat:@"%@ has no view in the work order's window.", step.formName]];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    LBDayPickersInUTC(_planPanel.contentView);
    LBDayPickersInUTC(_planPlacePanel.contentView);
}

- (IBAction)planWork:(id)sender {
    [self openStep:@"Plan"];
}

- (IBAction)doWork:(id)sender {
    [self openStep:@"Do"];
}

- (IBAction)submitStep:(id)sender {
    LBFormValues *values = _planForm ?: _planPlaceForm ?: _doForm ?: _doPlaceForm;
    NSWindow *sheet = _planForm ? _planPanel : _planPlaceForm ? _planPlacePanel : _doForm ? _doPanel : _doPlacePanel;
    if (!values || ![self submitForm:values sheet:sheet]) return;
    [self endStep];
}

- (IBAction)reserveParts:(id)sender {
    if (!_planForm && !_planPlaceForm) return;
    if (!_partsPanel) self.partsPanel = [[LBPartsPanelController alloc] initWithEvent:_service];
    [_partsPanel showWindow:sender];
}

- (void)endStep {
    [_partsPanel close];
    self.partsPanel = nil;
    NSWindow *sheet = self.window.attachedSheet;
    if (sheet) [self.window endSheet:sheet];
    [sheet orderOut:nil];
    self.planForm = nil;
    self.planPlaceForm = nil;
    self.doForm = nil;
    self.doPlaceForm = nil;
    [self readAgain];
}

- (IBAction)dismissForm:(id)sender {
    [self.context rollback];
    [self endStep];
}

- (void)cancelOperation:(id)sender {
    if (self.window.attachedSheet) [self dismissForm:sender];
}

@end
