// A work order's window (WorkOrder.xib; docs/CSDP.md, A service): a
// service not yet done, as its process has it (Model/MaintenanceOrder.bpmn).
// Its steps are the flow Maintenance's (Model/Maintenance.flow): Plan, the
// model's PlanWorkOrder (when, by whom, its type; planned, or cancelled),
// and Do, DoWorkOrder (when, at what reading, by whom, the tasks done;
// done, or cancelled), each in a sheet over it; submitted to the order's
// open task of it, which its process goes on with. Opened from Go > Tasks,
// its task's step is shown at once.

#import "LBStockEditor.h"

@class Service, ORMFlowSession;

NS_ASSUME_NONNULL_BEGIN

@interface LBWorkOrderWindowController : LBStockEditor

- (instancetype)initWithStore:(LBStore *)store service:(Service *)service;

// The order, in its context.
@property (nonatomic, readonly, strong) Service *service;
// Its steps' forms, as their sheets bind them (LBFormValues.h): the one
// shown; nil while none is.
@property (nonatomic, readonly, strong, nullable) LBFormValues *planForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *doForm;
@property (nonatomic, strong) IBOutlet NSWindow *planPanel;
@property (nonatomic, strong) IBOutlet NSWindow *doPanel;
@property (nonatomic, strong) IBOutlet NSArrayController *workItems;
// Its way through its forms (Model/Maintenance.flow).
@property (nonatomic, readonly, strong, nullable) ORMFlowSession *flow;

// A step's sheet: Plan's, Do's; its Submit, its form saved then submitted
// to its task; Cancel (and Escape): nothing of it kept.
- (IBAction)planWork:(nullable id)sender;
- (IBAction)doWork:(nullable id)sender;
- (IBAction)submitStep:(nullable id)sender;
- (IBAction)dismissForm:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
