// A job's window (Job.xib; docs/CSDP.md, A job): the same work on many
// assets, an order of each, as its process has it
// (Model/MaintenanceJob.bpmn). It lists its orders (each opened in its own
// window, done on its own); its step is the flow Jobs' Plan, the model's
// PlanJob (its date, crew, person and type, which become each order's), in
// a sheet over it, submitted to the job's open task of it. Opened from Go >
// Tasks, its task's step is shown at once.

#import "LBStockEditor.h"

@class Job, Service, ORMFlowSession;

NS_ASSUME_NONNULL_BEGIN

@interface LBJobWindowController : LBStockEditor

- (instancetype)initWithStore:(LBStore *)store job:(Job *)job;

// The job, in its context; its orders, by asset.
@property (nonatomic, readonly, strong) Job *job;
@property (nonatomic, readonly, copy) NSArray<Service *> *orders;
// Plan's form, as its sheet binds it (LBFormValues.h); nil while none is
// shown.
@property (nonatomic, readonly, strong, nullable) LBFormValues *planForm;
@property (nonatomic, strong) IBOutlet NSWindow *planPanel;
@property (nonatomic, strong) IBOutlet NSArrayController *ordersList;
@property (nonatomic, strong) IBOutlet NSTableView *ordersTable;
@property (nonatomic, readonly, strong, nullable) ORMFlowSession *flow;

// Plan…: its sheet; Plan, the form saved then submitted to its task;
// Cancel (and Escape): nothing of it kept.
- (IBAction)planJob:(nullable id)sender;
- (IBAction)submitStep:(nullable id)sender;
- (IBAction)dismissForm:(nullable id)sender;
// Put Off… (the order chosen: its asset can't be got at today): a sheet
// with the day; then it is cancelled here and raised again on its own for
// that day, out of the job (docs/CSDP.md, A job).
@property (nonatomic, readonly) BOOL canPutOff;
@property (nonatomic, strong, nullable) NSDate *putOffDate;
// "Yard 3: Oil service", as the sheet says it.
@property (nonatomic, readonly, copy) NSString *putOffText;
@property (nonatomic, strong) IBOutlet NSWindow *putOffPanel;
- (IBAction)putOff:(nullable id)sender;
- (IBAction)submitPutOff:(nullable id)sender;
- (IBAction)dismissPutOff:(nullable id)sender;
// The order chosen, in its own window.
- (IBAction)openOrder:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
