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
//                           Several chosen: Change… (a day, a person, or
//                           both), Cancel Orders…
//   Requests                the work asked for on the assets chosen, to be
//                           decided, answered or all: New Request…, Make
//                           Work Order… (New Work Order's sheet, filled
//                           in), Turn Down, Ask Again; Open: its order
//   Preventive Maintenance  the schedules in force of the assets chosen,
//                           the maker's plans' and the owner's, the
//                           soonest due first; Open: the asset's reminders;
//                           New Job from Due…: the same work due on several
//   Calendar                the work orders on their planned days and the
//                           reminders on their due days, of the assets
//                           chosen (LBCalendarController); Open: an
//                           entry's work order, or its schedule
//   Locations               the places (docs/MAINTENANCE.md, Locations),
//                           each under what it is within; under them the
//                           assets in the place chosen, or within it;
//                           New Place…, Open, Remove; Install… an asset
//                           there, Take Away… the one chosen
//   Crews                   the crews, their members in force and the
//                           places they cover; under them the chosen
//                           crew's members (from, until, standing) and
//                           places; New Crew…, Open, Remove; a member
//                           added or removed; a place covered (a picker)
//                           or no longer
//   Indicators              the Maintenance report (EN 15341)
//
// A place, a crew, a member and an installation are entered with the
// model's forms (SetUpPlace, SetUpCrew, AddCrewMember, InstallAsset), each
// in a sheet; saved, or refused with the rules said.
//
// The assets chosen (the Assets field of Work Orders, Preventive
// Maintenance and Calendar, chosen in a picker: one asset, several or all)
// are the same on each. Each list's search narrows it by what its rows say; the inspector
// shows its chosen row.

#import <AppKit/AppKit.h>
#import <RDLKit/RDLKit.h>
#import <RDLKitUI/RDLKitUI.h>
#import "LBScreen.h"

@class LBFieldIssues, LBMainWindowController, LBCalendarController, LBCalendarEntry, LBPicker, LBFormValues, Asset, Service, Schedule, MaintenanceType,
    FunctionalLocation, Crew, WorkRequest, LBOrdersChange;

NS_ASSUME_NONNULL_BEGIN

@interface LBMaintenanceController : LBScreen <NSTabViewDelegate, NSTableViewDelegate, RDLReportDataSource>

- (instancetype)initWithLogbook:(LBMainWindowController *)logbook;

// Its pages, by identifier: assets, requests, workOrders, preventive, calendar,
// locations, crews, indicators.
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
// Requests: the chosen assets' (requestFilter: LBRequestFilter,
// Shared/LBWorkRequests.h), chosen by the segments.
@property (nonatomic, readonly, copy) NSArray<WorkRequest *> *requests;
@property (nonatomic) NSInteger requestFilter;
@property (nonatomic, strong) IBOutlet NSSegmentedControl *requestFilterControl;
- (IBAction)requestFilterChosen:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSArrayController *requestsList;
@property (nonatomic, strong) IBOutlet NSTableView *requestsTable;
// Whether the one chosen is the user's to decide; to ask again.
@property (nonatomic, readonly) BOOL canDecideRequest;
@property (nonatomic, readonly) BOOL canAskAgain;
// New Request…: the model's form RequestWork on a new request, in a sheet.
- (IBAction)newRequest:(nullable id)sender;
- (IBAction)chooseRequestAsset:(nullable id)sender;
- (IBAction)createRequest:(nullable id)sender;
- (IBAction)dismissRequestPanel:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *requestPanel;
@property (nonatomic, strong) IBOutlet NSArrayController *requestAssetChoices;
@property (nonatomic, readonly, strong, nullable) LBFormValues *requestForm;
// The one chosen: New Work Order's sheet, filled in from it; turned down;
// to be decided again.
- (IBAction)orderRequest:(nullable id)sender;
- (IBAction)turnDownRequest:(nullable id)sender;
- (IBAction)askAgain:(nullable id)sender;
// Work Orders, several chosen: Change…, its sheet (LBOrdersChange.h); and
// Cancel Orders…, once confirmed.
- (IBAction)changeOrders:(nullable id)sender;
- (IBAction)applyOrdersChange:(nullable id)sender;
- (IBAction)dismissOrdersChange:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *ordersChangePanel;
@property (nonatomic, readonly, strong, nullable) LBOrdersChange *ordersChange;
- (IBAction)cancelOrders:(nullable id)sender;
// New Job from Due… (Preventive Maintenance): the picker of the work due on
// several of the assets chosen (LBDueTogether.h); then New Job's sheet,
// filled in, each order raised from its asset's reminder.
- (IBAction)newJobFromDue:(nullable id)sender;
@property (nonatomic, readonly, strong, nullable) LBPicker *duePicker;
@property (nonatomic, strong) IBOutlet NSArrayController *assetsList;
@property (nonatomic, strong) IBOutlet NSArrayController *workOrdersList;
@property (nonatomic, strong) IBOutlet NSArrayController *schedulesList;
@property (nonatomic, strong) IBOutlet NSTableView *assetsTable;
@property (nonatomic, strong) IBOutlet NSTableView *workOrdersTable;
@property (nonatomic, strong) IBOutlet NSTableView *schedulesTable;

// The assets chosen: nil, all of them. Set, every page of them shows them.
@property (nonatomic, copy, nullable) NSArray<Asset *> *chosenAssets;
// What the Assets field of each page says of them: "All assets", "Golf",
// "Golf, Damas", "12 assets".
@property (nonatomic, readonly, copy) NSString *chosenAssetsText;
// Choose…: the picker (LBPicker.h) of every asset (the model's query
// Assets), the chosen ticked; Choose: those (none ticked: all).
- (IBAction)chooseAssets:(nullable id)sender;
// The picker while it is shown.
@property (nonatomic, readonly, strong, nullable) LBPicker *assetPicker;

@property (nonatomic, strong) IBOutlet LBCalendarController *calendar;
// The calendar's entries listed beneath it.
@property (nonatomic, strong) IBOutlet NSArrayController *calendarEntriesList;
@property (nonatomic, strong) IBOutlet NSTableView *calendarEntriesTable;
@property (nonatomic, strong) IBOutlet NSView *indicatorsArea;
@property (nonatomic, readonly, strong, nullable) RDLReportViewController *indicators;

// A list's search field: the list narrowed by what its rows say.
- (IBAction)search:(nullable id)sender;
// The list's chosen row opened: an asset's page, a work order's screen, a
// schedule's asset's reminders (the schedule chosen there); the
// calendar's entry, as -openEntry: does. A double click does it too.
- (IBAction)openChosen:(nullable id)sender;
// A calendar entry opened: a work order's screen (planned, or done: a
// service); a reminder's, or a planned one's, schedule, at its asset's
// reminders, chosen there, the reminder too; any other record at its
// asset's records. NO where there is nothing to open.
- (BOOL)openEntry:(LBCalendarEntry *)entry;
- (IBAction)newAsset:(nullable id)sender;
// New Work Order… (the + of Work Orders, the flow Maintenance's trigger
// newWorkOrder): the flow's Raise, its form RaiseWorkOrder on a new draft
// of the asset chosen (the only one chosen, else the list's chosen row's,
// else the first), in a sheet; Create saves the form, and the flow goes on
// to Plan the work on the order saved: its screen shown, Plan's sheet over
// it. Choose… (its asset): the picker of the form's choices, one chosen.
- (IBAction)newWorkOrder:(nullable id)sender;
- (IBAction)createWorkOrder:(nullable id)sender;
- (IBAction)dismissWorkOrderPanel:(nullable id)sender;
- (IBAction)chooseOrderAsset:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *workOrderPanel;
// The form's values, as the sheet binds them (LBFormValues.h); nil while
// it is not shown. Its asset choices, as the picker lists them.
@property (nonatomic, readonly, strong, nullable) LBFormValues *raiseForm;
@property (nonatomic, strong) IBOutlet NSArrayController *raiseAssetChoices;
// New Work Order… (Locations): work on the place chosen, on no one asset
// (docs/CSDP.md, Work at a place): the model's form RaisePlaceWorkOrder on
// a new draft at it, in a sheet; Create saves it, and its screen is shown
// with Plan's sheet over it (the flow PlaceWork).
- (IBAction)newPlaceWorkOrder:(nullable id)sender;
- (IBAction)createPlaceWorkOrder:(nullable id)sender;
- (IBAction)dismissPlaceWorkPanel:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *placeWorkPanel;
@property (nonatomic, readonly, strong, nullable) LBFormValues *placeWorkForm;
// Print Labels… (Assets): the picker of the assets (those the Assets field
// has chosen ticked), then a QR label of each one's tag (LBLabelsView.h),
// a tag made and saved first for each that has none (LBTags.h), printed.
// The labels last made, as printed; quiet (a test's), not printed.
// Where their catalog has label printers, one of those is chosen, or the
// sheet: the server prints on it (LBPrinting.h).
- (IBAction)printLabels:(nullable id)sender;
- (void)printLabelsOf:(NSArray<Asset *> *)assets;
@property (nonatomic, readonly, strong, nullable) LBPicker *labelPrinterPicker;
// Print Labels… (Locations): the places' labels, those with none ticked,
// printed by the server. A place that names no catalog yet takes the
// printer's.
- (IBAction)printPlaceLabels:(nullable id)sender;
@property (nonatomic, readonly, strong, nullable) LBPicker *placePicker;
// The code typed or scanned into the chosen place's Code, saved at once.
@property (nonatomic, copy, nullable) NSString *placeCode;
@property (nonatomic, readonly, strong, nullable) NSView *lastLabels;
// New Job… (Work Orders): the same work on several assets (docs/CSDP.md, A
// job), the model's form RaiseJob on a new job in a sheet, its assets those
// the Assets field has chosen, or chosen with Choose… (several). Create
// saves the job and an order of each asset (RaiseJobOrder: a draft, the
// job's title and type), and opens the job's screen with Plan's sheet over
// it.
- (IBAction)newJob:(nullable id)sender;
- (IBAction)chooseJobAssets:(nullable id)sender;
- (IBAction)createJob:(nullable id)sender;
- (IBAction)dismissJobPanel:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *jobPanel;
@property (nonatomic, readonly, strong, nullable) LBFormValues *jobForm;
@property (nonatomic, readonly, copy) NSArray<Asset *> *jobAssets;
// "Golf, Yard 1 and 18 more", as the sheet says them.
@property (nonatomic, readonly, copy) NSString *jobAssetsText;
// What Create was refused for last, as its alert said it; nil once made.
@property (nonatomic, readonly, copy, nullable) NSString *lastRefusal;
// What its sheets' fields need said: their hints, the rules they break, a
// refused save's problems (LBFieldIssues).
@property (nonatomic, readonly, strong) LBFieldIssues *fieldIssues;

// Locations: the places, a tree read top down (LBPlaceLists.h); the
// assets in the place chosen.
@property (nonatomic, readonly, copy) NSArray<FunctionalLocation *> *placeRows;
@property (nonatomic, strong) IBOutlet NSArrayController *placesList;
@property (nonatomic, strong) IBOutlet NSTableView *placesTable;
@property (nonatomic, strong) IBOutlet NSArrayController *placeAssetsList;
@property (nonatomic, strong) IBOutlet NSTableView *placeAssetsTable;
// New Place…: within the place chosen (an area within a site, a system
// within an area), else a site. Open: the chosen one's form again.
// Remove: one with nothing in it or within it.
- (IBAction)newPlace:(nullable id)sender;
- (IBAction)removePlace:(nullable id)sender;
// Install…: an asset put at the place chosen (Choose…: the picker of the
// form's assets). Take Away…: the asset chosen installed nowhere.
- (IBAction)installAsset:(nullable id)sender;
- (IBAction)takeAwayAsset:(nullable id)sender;
- (IBAction)chooseInstallAsset:(nullable id)sender;
// Crews: the crews; the chosen one's members and places.
@property (nonatomic, readonly, copy) NSArray<Crew *> *crewRows;
@property (nonatomic, strong) IBOutlet NSArrayController *crewsList;
@property (nonatomic, strong) IBOutlet NSTableView *crewsTable;
@property (nonatomic, strong) IBOutlet NSArrayController *crewMembersList;
@property (nonatomic, strong) IBOutlet NSArrayController *crewPlacesList;
- (IBAction)newCrew:(nullable id)sender;
- (IBAction)removeCrew:(nullable id)sender;
- (IBAction)addCrewMember:(nullable id)sender;
- (IBAction)removeCrewMember:(nullable id)sender;
// Cover…: the picker of the places, those ticked covered; Uncover: the
// place chosen no longer.
- (IBAction)coverPlace:(nullable id)sender;
- (IBAction)uncoverPlace:(nullable id)sender;
// The sheets, their forms' values (LBFormValues.h; nil while not shown),
// their Save and Cancel.
@property (nonatomic, strong) IBOutlet NSWindow *placePanel;
@property (nonatomic, strong) IBOutlet NSWindow *crewPanel;
@property (nonatomic, strong) IBOutlet NSWindow *memberPanel;
@property (nonatomic, strong) IBOutlet NSWindow *installPanel;
@property (nonatomic, strong) IBOutlet NSArrayController *installAssetChoices;
@property (nonatomic, readonly, strong, nullable) LBFormValues *placeForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *crewForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *memberForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *installForm;
- (IBAction)savePlace:(nullable id)sender;
- (IBAction)dismissPlacePanel:(nullable id)sender;
- (IBAction)saveCrew:(nullable id)sender;
- (IBAction)dismissCrewPanel:(nullable id)sender;
- (IBAction)saveMember:(nullable id)sender;
- (IBAction)dismissMemberPanel:(nullable id)sender;
- (IBAction)saveInstall:(nullable id)sender;
- (IBAction)dismissInstallPanel:(nullable id)sender;

// What the logbook has read again or saved: the lists worked out again.
- (void)reload;

@end

NS_ASSUME_NONNULL_END
