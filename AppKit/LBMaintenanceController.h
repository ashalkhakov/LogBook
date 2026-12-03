// The maintenance pages (Maintenance.xib; docs/MAINTENANCE.md, The
// maintenance pages), the sidebar's Maintenance, as a CMMS shows them:
//
//   Assets                  every asset: kind, state, criticality, its
//                           latest reading, what is due first, its open
//                           work orders; New Asset…; Open: its page
//   Work Orders             the work orders of the assets chosen, open,
//                           done or all; New Work Order… (a draft, its
//                           process started: Plan the work, then Do the
//                           work); Open: its screen (WorkOrder.xib)
//   Preventive Maintenance  the schedules in force of the assets chosen,
//                           the maker's plans' and the owner's, the
//                           soonest due first; Open: the asset's reminders
//   Calendar                the work orders on their planned days and the
//                           reminders on their due days, of the assets
//                           chosen (LBCalendarController)
//   Indicators              the Maintenance report (EN 15341)
//
// The assets chosen (the Assets pop-up of Work Orders, Preventive
// Maintenance and Calendar, one asset, several or all) are the same on
// each. Each list's search narrows it by what its rows say; the inspector
// shows its chosen row.

#import <AppKit/AppKit.h>
#import <RDLKit/RDLKit.h>
#import <RDLKitUI/RDLKitUI.h>
#import "LBScreen.h"

@class LBMainWindowController, LBCalendarController, Asset, Service, Schedule, MaintenanceType;

NS_ASSUME_NONNULL_BEGIN

@interface LBMaintenanceController : LBScreen <NSTabViewDelegate, NSTableViewDelegate, NSMenuDelegate, RDLReportDataSource>

- (instancetype)initWithLogbook:(LBMainWindowController *)logbook;

// Its pages, by identifier: assets, workOrders, preventive, calendar,
// indicators.
@property (nonatomic, strong) IBOutlet NSTabView *tabs;
- (void)showTab:(NSString *)identifier;

// What the lists show, as they are now: every asset; the chosen assets'
// work orders (as workOrderState lets through: 0 open, 1 done, 2 all) and
// schedules in force.
@property (nonatomic, readonly, copy) NSArray<Asset *> *assetRows;
@property (nonatomic, readonly, copy) NSArray<Service *> *workOrders;
@property (nonatomic, readonly, copy) NSArray<Schedule *> *schedules;
@property (nonatomic) NSInteger workOrderState;
// Open, Done, All: chosen, the list's workOrderState set; kept as it says.
@property (nonatomic, strong) IBOutlet NSSegmentedControl *workOrderStateControl;
- (IBAction)workOrderStateChosen:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSArrayController *assetsList;
@property (nonatomic, strong) IBOutlet NSArrayController *workOrdersList;
@property (nonatomic, strong) IBOutlet NSArrayController *schedulesList;
@property (nonatomic, strong) IBOutlet NSTableView *assetsTable;
@property (nonatomic, strong) IBOutlet NSTableView *workOrdersTable;
@property (nonatomic, strong) IBOutlet NSTableView *schedulesTable;

// The assets chosen: nil, all of them. Set, every page of them shows them.
@property (nonatomic, copy, nullable) NSArray<Asset *> *chosenAssets;
// The Assets pop-ups (pull-downs): All Assets, then each asset, checked
// where chosen; their title says which ("All Assets", "Golf", "3 Assets").
@property (nonatomic, strong) IBOutlet NSPopUpButton *workOrderAssetFilter;
@property (nonatomic, strong) IBOutlet NSPopUpButton *scheduleAssetFilter;
@property (nonatomic, strong) IBOutlet NSPopUpButton *calendarAssetFilter;
// An asset's item: it chosen, or no longer (the last let go: all). All
// Assets': all.
- (IBAction)chooseAssetFilter:(nullable id)sender;

@property (nonatomic, strong) IBOutlet LBCalendarController *calendar;
@property (nonatomic, strong) IBOutlet NSView *indicatorsArea;
@property (nonatomic, readonly, strong, nullable) RDLReportViewController *indicators;

// A list's search field: the list narrowed by what its rows say.
- (IBAction)search:(nullable id)sender;
// The list's chosen row opened: an asset's page, a work order's screen, a
// schedule's asset's reminders. A double click does it too.
- (IBAction)openChosen:(nullable id)sender;
- (IBAction)newAsset:(nullable id)sender;
// New Work Order…: its sheet, of the asset chosen (the only one chosen,
// else the list's chosen row's, else the first); Create saves it as a
// draft, then shows its screen, Plan the work's sheet over it.
- (IBAction)newWorkOrder:(nullable id)sender;
- (IBAction)createWorkOrder:(nullable id)sender;
- (IBAction)dismissWorkOrderPanel:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *workOrderPanel;
// What the sheet binds to.
@property (nonatomic, readonly, copy) NSArray<Asset *> *assetChoices;
@property (nonatomic, readonly, copy) NSArray<MaintenanceType *> *maintenanceTypes;
@property (nonatomic, strong, nullable) Asset *orderAsset;
@property (nonatomic, copy, nullable) NSString *orderTitle;
@property (nonatomic, strong, nullable) MaintenanceType *orderType;

// What the logbook has read again or saved: the lists worked out again.
- (void)reload;

@end

NS_ASSUME_NONNULL_END
