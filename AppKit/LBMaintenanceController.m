#import "LBMaintenanceController.h"
#import "LBMainWindowController.h"
#import "LBFieldIssues.h"
#import "LBWorkspace.h"
#import "LBStore.h"
#import "LBLocalStore.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBWorkOrderSteps.h"
#import "LBProcedures.h"
#import "LBCalendarController.h"
#import "LBCalendar.h"
#import "LBRemindersController.h"
#import "Reminder+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"
#import "LBReportData.h"
#import "LBWorkOrderWindowController.h"
#import "LBPicker.h"
#import "LBFormValues.h"
#import "User+CoreDataClass.h"
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>
#import <ORMRuntime/ORMFlowSession.h>
#import "LogbookValidation.h"
#import <ORMRuntime/ORMQueryInterpreter.h>
#import "MaintenanceType+CoreDataClass.h"
#import <RDLKitUI/RDLKitUI.h>
#import "LBPlaceLists.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "CrewMembership+CoreDataClass.h"
#import "CrewCoverage+CoreDataClass.h"
#import "Installation+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "LBJobLists.h"
#import "LBPlaces.h"
#import "LBJobWindowController.h"
#import "LBTags.h"
#import "LBLabelsView.h"
#import "LBLabels.h"
#import "LBPrinting.h"
#import "LBWorkRequests.h"
#import "LBOrdersChange.h"
#import "LBDueTogether.h"
#import "LBAlerts.h"

/* What each list's search looks in. */
static NSString *const LBAssetsSearched = @"vehicleName CONTAINS[cd] $s OR lbKindText CONTAINS[cd] $s OR lbStateText CONTAINS[cd] $s "
                                          @"OR lbCriticalityText CONTAINS[cd] $s OR lbNextDueText CONTAINS[cd] $s";
static NSString *const LBWorkOrdersSearched = @"lbOrderTitle CONTAINS[cd] $s OR lbAssetText CONTAINS[cd] $s OR lbTypeText CONTAINS[cd] $s "
                                              @"OR lbStateText CONTAINS[cd] $s OR lbAssigneeText CONTAINS[cd] $s";
static NSString *const LBRequestsSearched = @"lbTitle CONTAINS[cd] $s OR lbAssetText CONTAINS[cd] $s OR lbPriorityText CONTAINS[cd] $s "
                                            @"OR lbAskedByText CONTAINS[cd] $s OR lbStateText CONTAINS[cd] $s OR lbNoteText CONTAINS[cd] $s";
static NSString *const LBSchedulesSearched = @"lbAssetText CONTAINS[cd] $s OR lbWork CONTAINS[cd] $s OR lbPlanText CONTAINS[cd] $s "
                                             @"OR lbEvery CONTAINS[cd] $s";

@interface LBMaintenanceController ()
@property (nonatomic, readwrite, copy) NSArray<Asset *> *assetRows;
@property (nonatomic, readwrite, copy) NSArray<Service *> *workOrders;
@property (nonatomic, readwrite, copy) NSArray<WorkRequest *> *requests;
@property (nonatomic, readwrite, strong) LBFormValues *requestForm;
@property (nonatomic, readwrite, strong) LBOrdersChange *ordersChange;
@property (nonatomic, readwrite, copy) NSArray<Schedule *> *schedules;
@property (nonatomic, readwrite, strong) LBFormValues *raiseForm;
@property (nonatomic, readwrite, strong) RDLReportViewController *indicators;
@property (nonatomic, readwrite, strong) LBPicker *assetPicker;
@property (nonatomic, readwrite, copy) NSArray<FunctionalLocation *> *placeRows;
@property (nonatomic, readwrite, copy) NSArray<Crew *> *crewRows;
@property (nonatomic, readwrite, strong) LBFormValues *placeForm;
@property (nonatomic, readwrite, strong) LBFormValues *crewForm;
@property (nonatomic, readwrite, strong) LBFormValues *memberForm;
@property (nonatomic, readwrite, strong) LBFormValues *installForm;
@property (nonatomic, readwrite, strong) LBFormValues *jobForm;
@property (nonatomic, readwrite, strong) LBFormValues *placeWorkForm;
@property (nonatomic, readwrite, copy) NSArray<Asset *> *jobAssets;
@property (nonatomic, readwrite, strong) NSView *lastLabels;
@end

@implementation LBMaintenanceController {
    /* The server asked to print or to move a code: not twice at once. */
    BOOL _asksTheServer;
    LBMainWindowController *_logbook;
    ORMFlowSession *_flow;
    /* What is due together, the new job made of it. */
    LBDueTogether *_jobDue;
    /* The indicators are behind: worked out again as their page is shown
       (laying the report out takes a while). */
    BOOL _indicatorsStale;
}

- (instancetype)initWithLogbook:(LBMainWindowController *)logbook {
    if ((self = [super initWithNibName:@"Maintenance" bundle:[NSBundle bundleForClass:[LBMaintenanceController class]]])) {
        _logbook = logbook;
        _assetRows = @[];
        _workOrders = @[];
        _schedules = @[];
        _requests = @[];
        _placeRows = @[];
        _crewRows = @[];
        _indicatorsStale = YES;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Maintenance";
    LBDayPickersInUTC(_memberPanel.contentView);
    LBDayPickersInUTC(_ordersChangePanel.contentView);
    _fieldIssues = [[LBFieldIssues alloc] initWithView:self.view];
    _calendar.windowController = _logbook;
    for (NSTableView *table in @[ _assetsTable, _requestsTable, _workOrdersTable, _schedulesTable, _calendarEntriesTable, _placesTable, _crewsTable ]) {
        table.target = self;
        table.doubleAction = @selector(openChosen:);
    }
    NSManagedObjectContext *context = _logbook.context;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(logbookChanged:)
                                                 name:NSManagedObjectContextObjectsDidChangeNotification object:context];
    LBLocalStore *local = _logbook.store.local;
    if (local) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(logbookChanged:) name:LBLocalStoreDidSyncNotification
                                                          object:local];
    [self reload];
    if (_tabs.selectedTabViewItem) [self inspectorFollowTab:_tabs.selectedTabViewItem];
}

- (void)logbookChanged:(NSNotification *)note {
    /* Once for changes close together, after the change itself. */
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reload) object:nil];
    [self performSelector:@selector(reload) withObject:nil afterDelay:0];
    _indicatorsStale = YES;
}

- (void)screenDidShow {
    [super screenDidShow];
    [self reload];
    [self tabShown];
}

- (void)showTab:(NSString *)identifier {
    [self view];
    [_tabs selectTabViewItemWithIdentifier:identifier];
}

#pragma mark The lists

/* The user's assets, as the window lists them, not removed. */
- (NSArray<Asset *> *)allAssets {
    NSMutableArray<Asset *> *assets = [NSMutableArray array];
    for (Asset *asset in _logbook.vehicles.arrangedObjects) {
        if (!asset.isDeleted) [assets addObject:asset];
    }
    return assets;
}

/* The assets chosen, as they are: those still there; all where none is. */
- (NSArray<Asset *> *)shownAssets {
    return LBChosenAmong([self allAssets], _chosenAssets);
}

/* The work orders of the assets shown; with every asset shown, those at
   the places too. */
- (NSArray<Service *> *)workOrdersShown:(LBWorkOrderFilter)filter {
    NSArray<Service *> *ofAssets = [LBMaintenance workOrdersOfAssets:[self shownAssets] filter:filter];
    if (_chosenAssets.count) return ofAssets;
    NSArray<Service *> *atPlaces = [LBMaintenance workOrdersAtPlaces:nil inContext:_logbook.context filter:filter];
    return atPlaces.count ? [LBMaintenance sortedWorkOrders:[ofAssets arrayByAddingObjectsFromArray:atPlaces]] : ofAssets;
}

- (void)reload {
    if (!self.isViewLoaded) return;
    NSArray<Asset *> *shown = [self shownAssets];
    self.assetRows = [self assetsToChoose];
    self.workOrders = [self workOrdersShown:(LBWorkOrderFilter)_workOrderState];
    [self reloadRequestsOf:shown];
    self.schedules = [LBMaintenance schedulesOfAssets:shown];
    [self reloadPlaces];
    NSArray<Service *> *placeWork = _chosenAssets.count ? @[] : [LBMaintenance workOrdersAtPlaces:nil inContext:_logbook.context
                                                                                          filter:LBWorkOrdersOpen];
    if (![_calendar.placeWork isEqualToArray:placeWork]) _calendar.placeWork = placeWork;
    if ([_calendar.assets isEqualToArray:shown]) [_calendar refresh];
    else _calendar.assets = (NSArray<Vehicle *> *)shown;
    if (_tabs.selectedTabViewItem) [self inspectorFollowTab:_tabs.selectedTabViewItem];
}

- (IBAction)workOrderStateChosen:(id)sender {
    self.workOrderState = _workOrderStateControl.selectedSegment;
}

- (void)setWorkOrderState:(NSInteger)workOrderState {
    _workOrderState = workOrderState;
    if (_workOrderStateControl.selectedSegment != workOrderState) _workOrderStateControl.selectedSegment = workOrderState;
    self.workOrders = [self workOrdersShown:(LBWorkOrderFilter)workOrderState];
}

- (IBAction)requestFilterChosen:(id)sender {
    self.requestFilter = _requestFilterControl.selectedSegment;
}

- (void)setRequestFilter:(NSInteger)requestFilter {
    _requestFilter = requestFilter;
    if (_requestFilterControl.selectedSegment != requestFilter) _requestFilterControl.selectedSegment = requestFilter;
    [self reloadRequestsOf:[self shownAssets]];
}

/* The one chosen may be the same and decided since: its buttons said
   again. */
- (void)reloadRequestsOf:(NSArray<Asset *> *)assets {
    self.requests = [WorkRequest lb_ofAssets:assets filter:(LBRequestFilter)_requestFilter];
    for (NSString *key in @[ @"canDecideRequest", @"canAskAgain" ]) {
        [self willChangeValueForKey:key];
        [self didChangeValueForKey:key];
    }
}

- (IBAction)search:(id)sender {
    NSSearchField *field = sender;
    NSString *text = [field.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSArrayController *list = nil;
    NSString *searched = nil;
    if ([field.identifier isEqualToString:@"assetSearch"]) {
        list = _assetsList;
        searched = LBAssetsSearched;
    } else if ([field.identifier isEqualToString:@"workOrderSearch"]) {
        list = _workOrdersList;
        searched = LBWorkOrdersSearched;
    } else if ([field.identifier isEqualToString:@"requestSearch"]) {
        list = _requestsList;
        searched = LBRequestsSearched;
    } else if ([field.identifier isEqualToString:@"scheduleSearch"]) {
        list = _schedulesList;
        searched = LBSchedulesSearched;
    }
    list.filterPredicate = text.length ? [[NSPredicate predicateWithFormat:searched] predicateWithSubstitutionVariables:@{ @"s": text }] : nil;
}

#pragma mark The assets chosen

- (void)setChosenAssets:(NSArray<Asset *> *)chosenAssets {
    _chosenAssets = chosenAssets.count ? [chosenAssets copy] : nil;
    [self reload];
}

- (NSString *)chosenAssetsText {
    NSArray<Asset *> *chosen = _chosenAssets ? [self shownAssets] : nil;
    if (!chosen.count) return @"All assets";
    if (chosen.count <= 2) return [[chosen valueForKey:@"lbTitle"] componentsJoinedByString:@", "];
    return [NSString stringWithFormat:@"%lu assets", (unsigned long)chosen.count];
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingChosenAssetsText {
    return [NSSet setWithObject:@"chosenAssets"];
}

/* The assets the picker lists: the model's query Assets, those the user
   has (owns, or drives), by name. */
- (NSArray<Asset *> *)assetsToChoose {
    NSError *error = nil;
    ORMQueryResult *result = [LogbookQueries assetsInContext:_logbook.context error:&error];
    NSSet *mine = [NSSet setWithArray:[self allAssets]];
    NSMutableArray<Asset *> *assets = [NSMutableArray array];
    for (id object in result.objects ?: @[]) {
        if ([object isKindOfClass:[Asset class]] && [mine containsObject:object] && ![assets containsObject:object]) [assets addObject:object];
    }
    if (!result) NSLog(@"Logbook: the assets not listed: %@", error.localizedDescription);
    [assets sortUsingComparator:^NSComparisonResult(Asset *a, Asset *b) {
        return [a.lbTitle localizedCaseInsensitiveCompare:b.lbTitle];
    }];
    return assets;
}

/* A picker of the assets: their kind, where they are installed, state
   and criticality; narrowed by area, each place taking in what lies
   within it. */
- (LBPicker *)assetPickerTitled:(NSString *)title of:(NSArray<Asset *> *)assets chosen:(NSArray *)chosen several:(BOOL)several {
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    for (Asset *asset in assets) {
        [rows addObject:[LBPickerRow rowOf:asset columns:@[ asset.lbTitle ?: @"", asset.lbKindText, asset.lbPlaceText, asset.lbStateText,
                                                            asset.lbCriticalityText ]]];
    }
    LBPicker *picker = [[LBPicker alloc] initWithTitle:title columns:@[ @"Asset", @"Kind", @"Area", @"State", @"Criticality" ] rows:rows
                                                chosen:chosen several:several];
    NSArray<FunctionalLocation *> *places = [LBPlaceLists placesInContext:_logbook.context];
    if (places.count) {
        NSMutableArray *titles = [NSMutableArray arrayWithObject:@"All areas"];
        NSMutableArray *where = [NSMutableArray arrayWithObject:[NSPredicate predicateWithValue:YES]];
        for (FunctionalLocation *place in places) {
            [titles addObject:place.lbTreeTitle];
            [where addObject:[NSPredicate predicateWithFormat:@"ANY object.functionalLocations == %@", place]];
        }
        [picker narrowBy:@"Area:" choices:titles where:where];
    }
    return picker;
}

- (IBAction)chooseAssets:(id)sender {
    if (_assetPicker || self.window.attachedSheet) return;
    _assetPicker = [self assetPickerTitled:@"Choose Assets" of:[self assetsToChoose] chosen:_chosenAssets ?: @[] several:YES];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen) controller.chosenAssets = chosen;
    }];
}

#pragma mark Opening

- (id)chosenIn:(NSArrayController *)list {
    NSArray *chosen = list.selectedObjects;
    return chosen.count == 1 ? chosen.firstObject : nil;
}

- (IBAction)openChosen:(id)sender {
    NSString *tab = _tabs.selectedTabViewItem.identifier;
    LBWorkspace *workspace = [LBWorkspace current];
    if ([tab isEqualToString:@"assets"]) {
        Asset *asset = [self chosenIn:_assetsList];
        if (asset && [workspace showAsset:asset]) [_logbook showVehicleTab];
    } else if ([tab isEqualToString:@"workOrders"]) {
        Service *order = [self chosenIn:_workOrdersList];
        if (order) [self openWorkOrder:order planning:NO];
    } else if ([tab isEqualToString:@"requests"]) {
        Service *order = [[self chosenIn:_requestsList] service];
        if (order) [self openWorkOrder:order planning:NO];
    } else if ([tab isEqualToString:@"preventive"]) {
        Schedule *schedule = [self chosenIn:_schedulesList];
        if (schedule) [self openSchedule:schedule reminder:nil];
    } else if ([tab isEqualToString:@"calendar"]) {
        LBCalendarEntry *entry = _calendarEntriesList.selectedObjects.firstObject;
        if (entry) [self openEntry:entry];
    } else if ([tab isEqualToString:@"locations"]) {
        FunctionalLocation *place = [self chosenIn:_placesList];
        if (place) [self editPlace:place];
    } else if ([tab isEqualToString:@"crews"]) {
        Crew *crew = [self chosenIn:_crewsList];
        if (crew) [self editCrew:crew];
    }
}

- (BOOL)openEntry:(LBCalendarEntry *)entry {
    id object = entry.object;
    if ([object isKindOfClass:[Job class]]) {
        LBJobWindowController *screen = [[LBJobWindowController alloc] initWithStore:_logbook.store job:object];
        screen.quiet = _logbook.quiet;
        [screen showWindow:nil];
        return YES;
    }
    if ([object isKindOfClass:[Service class]]) {
        [self openWorkOrder:object planning:NO];
        return YES;
    }
    if (entry.schedule) return [self openSchedule:entry.schedule reminder:[object isKindOfClass:[Reminder class]] ? object : nil];
    if ([object isKindOfClass:[Record class]]) return [_logbook showRecord:object];
    return NO;
}

/* The schedule's asset's reminders, the schedule chosen, and the reminder
   where one is given. */
- (BOOL)openSchedule:(Schedule *)schedule reminder:(Reminder *)reminder {
    if (!schedule.vehicle || ![[LBWorkspace current] showAsset:schedule.vehicle]) return NO;
    [_logbook showRemindersTab];
    LBRemindersController *reminders = _logbook.remindersController;
    if ([reminders.schedules.arrangedObjects containsObject:schedule]) [reminders.schedules setSelectedObjects:@[ schedule ]];
    if (reminder && [reminders.reminders.arrangedObjects containsObject:reminder]) [reminders.reminders setSelectedObjects:@[ reminder ]];
    return YES;
}

- (void)openWorkOrder:(Service *)order planning:(BOOL)planning {
    LBWorkOrderWindowController *screen = [[LBWorkOrderWindowController alloc] initWithStore:_logbook.store service:order];
    screen.quiet = _logbook.quiet;
    [screen showWindow:nil];
    if (planning && screen.isShown) [screen planWork:nil];
}

- (IBAction)newAsset:(id)sender {
    [[LBWorkspace current] newAsset:sender];
}

#pragma mark New Work Order…

/* The model's form opened on the object, saved as the store saves (as a
   stock window's forms are, LBStockEditor). */
- (LBFormValues *)valuesOfForm:(NSString *)name given:(NSDictionary *)given object:(NSManagedObject *)object error:(NSError **)error {
    LBStore *store = _logbook.store;
    return [LBFormValues valuesOfForm:name on:object given:given writing:YES context:_logbook.context
                               saving:^BOOL(NSManagedObjectContext *context, NSError **failure) {
        return [store saveContext:context error:failure];
    } error:error];
}

- (IBAction)newWorkOrder:(id)sender {
    NSArray<Asset *> *assets = [self allAssets];
    if (!assets.count) return [self refuse:@"Add an asset first: a work order is work on one."];
    Asset *chosen = _chosenAssets.count == 1 ? _chosenAssets.firstObject : nil;
    if (!chosen) chosen = [[self chosenIn:_workOrdersList] vehicle] ?: [[self chosenIn:_schedulesList] vehicle] ?: [self chosenIn:_assetsList];
    if (![assets containsObject:chosen]) chosen = assets.firstObject;
    __weak LBMaintenanceController *weakSelf = self;
    [self raiseOrder:^Service *(NSError **error) { return [Service lb_newDraftOfAsset:chosen by:weakSelf.userOfLogbook]; }];
}

- (User *)userOfLogbook {
    return _logbook.store.user;
}

/* The flow's Raise, in its sheet, on the draft made. */
- (void)raiseOrder:(Service *(^)(NSError **error))make {
    if (self.window.attachedSheet || ![self.window makeFirstResponder:nil]) return;
    NSError *error = nil;
    if (!_flow) _flow = [ORMFlowSession flowNamed:@"Maintenance" error:&error];
    ORMFlowStep *step = _flow ? [LBWorkOrderSteps newWorkOrderStepOf:_flow error:&error] : nil;
    if (!step) return [_logbook reportError:error];
    Service *order = make(&error);
    if (!order) return [_logbook reportError:error];
    NSMutableDictionary *given = [order.lb_draftGiven mutableCopy];
    [given addEntriesFromDictionary:step.given];
    LBFormValues *values = [self valuesOfForm:step.formName given:given object:order error:&error];
    if (!values) {
        [_logbook.context rollback];
        return [_logbook reportError:error];
    }
    self.raiseForm = values;
    [self.window beginSheet:_workOrderPanel completionHandler:nil];
}

- (IBAction)chooseOrderAsset:(id)sender {
    if (!_raiseForm || _assetPicker) return;
    Asset *now = [_raiseForm valueForKeyPath:@"vehicle"];
    _assetPicker = [self assetPickerTitled:@"Choose the Asset" of:_raiseAssetChoices.arrangedObjects chosen:now ? @[ now ] : @[] several:NO];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:_workOrderPanel completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen.count) [controller.raiseForm setValue:chosen.firstObject forKeyPath:@"vehicle"];
    }];
}

- (void)endWorkOrderPanel {
    [self.window endSheet:_workOrderPanel];
    [_workOrderPanel orderOut:nil];
    self.raiseForm = nil;
}

- (IBAction)dismissWorkOrderPanel:(id)sender {
    [_logbook.context rollback];
    [self endWorkOrderPanel];
}

/* Create: the form saved (its rules said under it where it refuses);
   the flow on to Plan the work, on the order saved. */
- (IBAction)createWorkOrder:(id)sender {
    if (![_workOrderPanel makeFirstResponder:nil] || !_raiseForm) return;
    ORMFormSession *session = _raiseForm.session;
    Service *order = (Service *)_raiseForm.object;
    NSError *error = nil;
    if (![session save:&error]) return [self refuseOver:_workOrderPanel what:@"The work order cannot be made." values:_raiseForm error:error];
    _lastRefusal = nil;
    NSString *saved = session.savedKey ?: order.id.UUIDString;
    ORMFlowWay *way = [_flow wayOn:@"SubmitDone" control:nil];
    ORMFlowStep *next = way ? [_flow take:way row:nil result:saved values:session.values] : nil;
    [self endWorkOrderPanel];
    if (_workOrderState == 1) self.workOrderState = 0;
    [self reload];
    [_workOrdersList setSelectedObjects:@[ order ]];
    [self openWorkOrder:order planning:[next.formName isEqualToString:@"PlanWorkOrder"]];
}

#pragma mark Requests

+ (NSSet<NSString *> *)keyPathsForValuesAffectingCanDecideRequest {
    return [NSSet setWithObject:@"requestsList.selectedObjects"];
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingCanAskAgain {
    return [self keyPathsForValuesAffectingCanDecideRequest];
}

- (BOOL)canDecideRequest {
    WorkRequest *request = [self chosenIn:_requestsList];
    return request.lb_isOpen && [request lb_isDecidedBy:_logbook.store.user];
}

- (BOOL)canAskAgain {
    WorkRequest *request = [self chosenIn:_requestsList];
    return request.turnedDownOn && [request lb_isDecidedBy:_logbook.store.user];
}

- (IBAction)newRequest:(id)sender {
    NSArray<Asset *> *assets = [self allAssets];
    if (!assets.count) return [self refuse:@"Add an asset first: a request is for work on one."];
    Asset *chosen = _chosenAssets.count == 1 ? _chosenAssets.firstObject : [[self chosenIn:_requestsList] vehicle] ?: [self chosenIn:_assetsList];
    if (![assets containsObject:chosen]) chosen = assets.firstObject;
    WorkRequest *request = [WorkRequest lb_newOfAsset:chosen by:_logbook.store.user inContext:_logbook.context];
    self.requestForm = [self beginForm:@"RequestWork" object:request given:request.lb_given panel:_requestPanel];
    if (_requestForm) [self.window beginSheet:_requestPanel completionHandler:nil];
}

- (IBAction)chooseRequestAsset:(id)sender {
    if (!_requestForm || _assetPicker) return;
    Asset *now = [_requestForm valueForKeyPath:@"vehicle"];
    _assetPicker = [self assetPickerTitled:@"Choose the Asset" of:_requestAssetChoices.arrangedObjects chosen:now ? @[ now ] : @[] several:NO];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:_requestPanel completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen.count) [controller.requestForm setValue:chosen.firstObject forKeyPath:@"vehicle"];
    }];
}

- (IBAction)createRequest:(id)sender {
    WorkRequest *request = (WorkRequest *)_requestForm.object;
    if (![self saveForm:_requestForm panel:_requestPanel what:@"request"] || !request) return;
    if (_requestFilter == LBRequestsAnswered) self.requestFilter = LBRequestsOpen;
    [_requestsList setSelectedObjects:@[ request ]];
}

- (IBAction)dismissRequestPanel:(id)sender {
    [self dismissSheet:_requestPanel];
}

- (IBAction)orderRequest:(id)sender {
    WorkRequest *request = [self chosenIn:_requestsList];
    if (!request || !self.canDecideRequest) return;
    __weak LBMaintenanceController *weakSelf = self;
    [self raiseOrder:^Service *(NSError **error) { return [request lb_newOrderBy:weakSelf.userOfLogbook error:error]; }];
}

- (IBAction)turnDownRequest:(id)sender {
    WorkRequest *request = [self chosenIn:_requestsList];
    NSError *error = nil;
    if (!request || !self.canDecideRequest) return;
    if (![request lb_turnDown:&error]) return [_logbook reportError:error];
    [self saveChanges];
}

- (IBAction)askAgain:(id)sender {
    WorkRequest *request = [self chosenIn:_requestsList];
    NSError *error = nil;
    if (!request || !self.canAskAgain) return;
    if (![request lb_askAgain:&error]) return [_logbook reportError:error];
    [self saveChanges];
}

#pragma mark Several work orders at once

/* Those chosen, where the user may change them all; nil, said, where not. */
- (NSArray<Service *> *)ordersToChange {
    if (self.window.attachedSheet || ![self.window makeFirstResponder:nil]) return nil;
    NSArray<Service *> *orders = _workOrdersList.selectedObjects;
    NSString *why = [LBOrdersChange problemWithOrders:orders by:_logbook.store.user];
    if (!why) return orders;
    [self refuse:why];
    return nil;
}

- (IBAction)changeOrders:(id)sender {
    NSArray<Service *> *orders = [self ordersToChange];
    if (!orders) return;
    LBOrdersChange *change = [[LBOrdersChange alloc] initWithOrders:orders by:_logbook.store.user];
    /* A picker shows a day always. */
    if (!change.date) change.date = LBLocalDay([NSDate date]);
    self.ordersChange = change;
    [self.window beginSheet:_ordersChangePanel completionHandler:nil];
}

- (IBAction)applyOrdersChange:(id)sender {
    if (![_ordersChangePanel makeFirstResponder:nil] || !_ordersChange.canApply || _asksTheServer) return;
    LBOrdersChange *change = _ordersChange;
    [self endSheet:_ordersChangePanel];
    [self submit:^BOOL(LBLocalStore *store, NSError **error) {
        return [LBWorkOrderSteps applyChange:change store:store waiting:NULL error:error];
    }];
    [_workOrdersList setSelectedObjects:change.orders];
}

- (IBAction)dismissOrdersChange:(id)sender {
    [self endSheet:_ordersChangePanel];
}

- (IBAction)cancelOrders:(id)sender {
    NSArray<Service *> *orders = [self ordersToChange];
    if (!orders || _asksTheServer) return;
    if (!_logbook.quiet) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = orders.count == 1 ? [NSString stringWithFormat:@"Cancel the work order “%@”?", orders[0].lbOrderTitle]
                                              : [NSString stringWithFormat:@"Cancel %lu work orders?", (unsigned long)orders.count];
        alert.informativeText = @"They stay in the list as cancelled. Parts reserved for them are free again.";
        [alert addButtonWithTitle:orders.count == 1 ? @"Cancel Order" : @"Cancel Orders"];
        [alert addButtonWithTitle:@"Keep"].keyEquivalent = @"\033";
        if (LBAskInSheet(alert, self.window) != NSAlertFirstButtonReturn) return;
    }
    [self submit:^BOOL(LBLocalStore *store, NSError **error) { return [LBWorkOrderSteps cancelOrders:orders store:store waiting:NULL error:error]; }];
}

/* Steps submitted to the server (the run loop turns while it is asked: not
   twice at once); refused, said. */
- (void)submit:(BOOL (^)(LBLocalStore *store, NSError **error))steps {
    LBLocalStore *local = _logbook.store.local;
    if (_asksTheServer || !local || (_logbook.context.hasChanges && ![self saveChanges])) return;
    _asksTheServer = YES;
    NSError *error = nil;
    BOOL done = steps(local, &error);
    _asksTheServer = NO;
    _lastRefusal = done ? nil : error.localizedDescription;
    [self reload];
    if (!done) [_logbook reportError:error];
}

#pragma mark New Work Order… at a place

- (IBAction)newPlaceWorkOrder:(id)sender {
    FunctionalLocation *place = [self chosenIn:_placesList];
    if (!place) return [self refuse:@"Choose the place the work is at."];
    Service *order = [Service lb_newDraftAtPlace:place by:_logbook.store.user];
    self.placeWorkForm = [self beginForm:LBRaisePlaceWorkOrderForm object:order given:order.lb_draftGiven panel:_placeWorkPanel];
    if (_placeWorkForm) [self.window beginSheet:_placeWorkPanel completionHandler:nil];
}

- (IBAction)dismissPlaceWorkPanel:(id)sender {
    [self dismissSheet:_placeWorkPanel];
}

- (IBAction)createPlaceWorkOrder:(id)sender {
    Service *order = (Service *)_placeWorkForm.object;
    if (![self saveForm:_placeWorkForm panel:_placeWorkPanel what:@"work order"]) return;
    [self openWorkOrder:order planning:YES];
}

#pragma mark Print Labels…

- (IBAction)printLabels:(id)sender {
    if (_assetPicker || self.window.attachedSheet) return;
    _assetPicker = [self assetPickerTitled:@"Print Labels" of:[self assetsToChoose] chosen:_chosenAssets ?: @[] several:YES];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen.count) [controller printLabelsOf:chosen];
    }];
}

/* On a label printer, by the server, where there is one, chosen here with the sheet of labels this computer prints; else that sheet. */
- (void)printLabelsOf:(NSArray<Asset *> *)assets {
    NSArray<StockUnit *> *units = [assets valueForKeyPath:@"@unionOfObjects.stockUnit"];
    NSArray<Printer *> *printers = units.count == assets.count ? [Printer lb_allInContext:_logbook.context] : @[];
    if (!printers.count) return [self printSheetOf:assets];
    __weak LBMaintenanceController *weakSelf = self;
    [self choosePrinter:printers sheet:YES then:^(Printer *printer) {
        if (printer) [weakSelf printLabelsOfThings:units on:printer];
        else [weakSelf printSheetOf:assets];
    }];
}

/* One of the printers; nil given for the sheet, where it is offered. One
   printer alone is not asked about. */
- (void)choosePrinter:(NSArray<Printer *> *)printers sheet:(BOOL)sheet then:(void (^)(Printer *))then {
    if (printers.count == 1 && !sheet) return then(printers[0]);
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    for (Printer *printer in printers) [rows addObject:[LBPickerRow rowOf:printer columns:@[ printer.lbTitle, printer.printerAddress ?: @"" ]]];
    if (sheet) [rows addObject:[LBPickerRow rowOf:[NSNull null] columns:@[ @"A sheet of labels (A4)", @"This computer's printer" ]]];
    _labelPrinterPicker = [[LBPicker alloc] initWithTitle:@"Print On" columns:@[ @"Printer", @"Address" ] rows:rows chosen:@[ printers[0] ] several:NO];
    _labelPrinterPicker.needsOne = YES;
    __weak LBMaintenanceController *weakSelf = self;
    [_labelPrinterPicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_labelPrinterPicker = nil;
        if (chosen.count) then(chosen[0] == [NSNull null] ? nil : chosen[0]);
    }];
}

- (void)printLabelsOfThings:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer {
    /* The run loop turns while the server is asked: not twice at once. */
    if (_asksTheServer || (_logbook.context.hasChanges && ![self saveChanges])) return;
    _asksTheServer = YES;
    NSError *error = nil;
    BOOL printed = [[[LBPrinting alloc] initWithStore:_logbook.store.local] printLabelsOf:things on:printer error:&error];
    _asksTheServer = NO;
    [self reload];
    if (!printed) [self refuse:error.localizedDescription ?: @"Not printed."];
}

- (IBAction)printPlaceLabels:(id)sender {
    if (_labelPrinterPicker || _placePicker || self.window.attachedSheet) return;
    NSArray<FunctionalLocation *> *places = self.placeRows;
    if (!places.count) return;
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    NSMutableArray *unlabelled = [NSMutableArray array];
    for (FunctionalLocation *place in places) {
        [rows addObject:[LBPickerRow rowOf:place columns:@[ place.lb_labelTitle, place.lb_labelDetail, place.assetTag ?: @"", place.lbLabelState ]]];
        if (!place.label) [unlabelled addObject:place];
    }
    _placePicker = [[LBPicker alloc] initWithTitle:@"Print Labels" columns:@[ @"Label of", @"Within", @"Code", @"Label" ] rows:rows
                                            chosen:unlabelled several:YES];
    _placePicker.needsOne = YES;
    __weak LBMaintenanceController *weakSelf = self;
    [_placePicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_placePicker = nil;
        if (chosen.count) [controller printLabelsOfPlaces:chosen];
    }];
}

- (void)printLabelsOfPlaces:(NSArray<FunctionalLocation *> *)places {
    NSArray<Printer *> *printers = [Printer lb_allInContext:_logbook.context];
    if (!printers.count) return [self refuse:@"Set up a printer first: Printers, under Settings in the sidebar."];
    __weak LBMaintenanceController *weakSelf = self;
    [self choosePrinter:printers sheet:NO then:^(Printer *printer) { [weakSelf printLabelsOfThings:places on:printer]; }];
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingPlaceCode {
    return [NSSet setWithObject:@"placesList.selection.assetTag"];
}

- (NSString *)placeCode {
    return [[self chosenIn:_placesList] assetTag];
}

/* The place's code, typed or scanned, saved at once (what is on something
   else, the save asks about: LBStore's movesCode). The field reads it again
   once it is done setting it: what was typed may not be what the place has. */
- (void)setPlaceCode:(NSString *)typed {
    FunctionalLocation *place = [self chosenIn:_placesList];
    NSString *code = [typed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    [self performSelector:@selector(placeCodeSettled) withObject:nil afterDelay:0];
    if (!place || _asksTheServer || [code isEqualToString:place.assetTag ?: @""]) return;
    place.assetTag = code.length ? code : nil;
    _asksTheServer = YES;
    [self saveChanges];
    _asksTheServer = NO;
}

- (void)placeCodeSettled {
    [self willChangeValueForKey:@"placeCode"];
    [self didChangeValueForKey:@"placeCode"];
}

- (void)printSheetOf:(NSArray<Asset *> *)assets {
    NSArray<StockUnit *> *units = [assets valueForKeyPath:@"@unionOfObjects.stockUnit"];
    if (_asksTheServer || (_logbook.context.hasChanges && ![self saveChanges])) return;
    /* A code is the server's to make: no two are ever the same. */
    _asksTheServer = YES;
    NSError *error = nil;
    BOOL made = [[[LBPrinting alloc] initWithStore:_logbook.store.local] makeCodesOf:units error:&error];
    _asksTheServer = NO;
    if (!made) return [self refuse:error.localizedDescription ?: @"Not printed."];
    NSMutableArray<LBLabel *> *labels = [NSMutableArray array];
    for (Asset *asset in assets) {
        NSString *tag = asset.lb_tag;
        if (tag.length) [labels addObject:[LBLabel labelTitled:asset.lbTitle ?: @"" tag:tag]];
    }
    if (!labels.count) return [self refuse:@"None of them is a unit in stock, which a tag is on."];
    LBLabelsView *view = [[LBLabelsView alloc] initWithLabels:labels];
    self.lastLabels = view;
    if (_logbook.quiet) return;
    NSPrintInfo *info = [[NSPrintInfo sharedPrintInfo] copy];
    [info setTopMargin:0];
    [info setBottomMargin:0];
    [info setLeftMargin:0];
    [info setRightMargin:0];
    NSPrintOperation *operation = [NSPrintOperation printOperationWithView:view printInfo:info];
#ifndef GNUSTEP
    operation.jobTitle = @"Asset Labels";
#endif
    [operation runOperationModalForWindow:self.window delegate:nil didRunSelector:NULL contextInfo:NULL];
}

#pragma mark New Job…

+ (NSSet<NSString *> *)keyPathsForValuesAffectingJobAssetsText {
    return [NSSet setWithObject:@"jobAssets"];
}

- (NSString *)jobAssetsText {
    NSArray<Asset *> *assets = _jobAssets ?: @[];
    if (!assets.count) return @"None: choose them";
    if (assets.count <= 2) return [[assets valueForKey:@"lbTitle"] componentsJoinedByString:@" and "];
    return [NSString stringWithFormat:@"%@, %@ and %lu more", assets[0].lbTitle, assets[1].lbTitle, (unsigned long)(assets.count - 2)];
}

- (IBAction)newJobFromDue:(id)sender {
    if (_duePicker || self.window.attachedSheet) return;
    NSArray<LBDueTogether *> *due = [LBDueTogether ofAssets:[self shownAssets] asOf:[NSDate date]];
    if (!due.count) return [self refuse:[NSString stringWithFormat:@"No work of a maker's plan is due on two assets or more in the next %ld days.",
                                                                   (long)LBDueWithinDays]];
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    for (LBDueTogether *each in due) [rows addObject:[LBPickerRow rowOf:each columns:@[ each.lbWork, each.lbProductText, each.lbCountText, each.lbDueText ]]];
    _duePicker = [[LBPicker alloc] initWithTitle:@"New Job from Due Work" columns:@[ @"Work", @"Product", @"On", @"Due" ] rows:rows chosen:@[ due[0] ]
                                         several:NO];
    _duePicker.needsOne = YES;
    __weak LBMaintenanceController *weakSelf = self;
    [_duePicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_duePicker = nil;
        if (chosen.count) [controller newJobOf:chosen.firstObject];
    }];
}

/* New Job's sheet, filled in with what is due together. */
- (void)newJobOf:(LBDueTogether *)due {
    [self newJob:nil];
    if (!_jobForm) return;
    _jobDue = due;
    self.jobAssets = due.assets;
    [_jobForm setValue:due.lbWork forKeyPath:@"title"];
    for (MaintenanceType *type in _jobForm.choices[@"maintenanceType"]) {
        if ([type.name isEqualToString:LBPreventivePredetermined]) [_jobForm setValue:type forKeyPath:@"maintenanceType"];
    }
}

- (IBAction)newJob:(id)sender {
    if (self.window.attachedSheet || ![self.window makeFirstResponder:nil]) return;
    if (![self allAssets].count) return [self refuse:@"Add an asset first: a job is work on several."];
    User *user = _logbook.store.user;
    Job *job = [Job lb_newEnteredBy:user inContext:_logbook.context];
    self.jobAssets = _chosenAssets ?: @[];
    self.jobForm = [self beginForm:@"RaiseJob" object:job given:@{ @"enteredBy": user.email ?: @"" } panel:_jobPanel];
    if (_jobForm) [self.window beginSheet:_jobPanel completionHandler:nil];
}

- (IBAction)chooseJobAssets:(id)sender {
    if (!_jobForm || _assetPicker) return;
    _assetPicker = [self assetPickerTitled:@"Choose the Job's Assets" of:[self assetsToChoose] chosen:_jobAssets ?: @[] several:YES];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:_jobPanel completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen) controller.jobAssets = chosen;
    }];
}

- (IBAction)dismissJobPanel:(id)sender {
    [self dismissSheet:_jobPanel];
}

/* What a save refused, said: each problem at its field (LBFieldIssues),
   the rest in an alert over the sheet. */
- (void)refuseOver:(NSWindow *)panel what:(NSString *)what values:(LBFormValues *)values error:(NSError *)error {
    ORMFormSession *session = values.session;
    NSError *failure = error ?: [LBFormValues saveFailureOf:session];
    NSMutableArray *said = [[_fieldIssues showProblems:session.errors of:values] mutableCopy];
    if (failure) [said insertObject:failure.localizedDescription ?: @"Not saved." atIndex:0];
    if (!said.count) {
        _lastRefusal = [what stringByAppendingString:@" See its fields."];
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = what;
    alert.informativeText = [said componentsJoinedByString:@"\n"];
    _lastRefusal = alert.informativeText;
    if (!_logbook.quiet) [alert beginSheetModalForWindow:panel completionHandler:nil];
}

- (IBAction)createJob:(id)sender {
    if (![_jobPanel makeFirstResponder:nil] || !_jobForm) return;
    if (!_jobAssets.count) {
        _lastRefusal = @"Choose its assets: a job is the same work on each of them.";
        if (!_logbook.quiet) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"The job cannot be made.";
            alert.informativeText = _lastRefusal;
            [alert beginSheetModalForWindow:_jobPanel completionHandler:nil];
        }
        return;
    }
    ORMFormSession *session = _jobForm.session;
    Job *job = (Job *)_jobForm.object;
    NSError *error = nil;
    if (![session save:&error]) return [self refuseOver:_jobPanel what:@"The job cannot be made." values:_jobForm error:error];
    for (Asset *asset in _jobAssets) {
        Service *order = [Service lb_newDraftOfAsset:asset by:_logbook.store.user];
        order.job = job;
        order.title = job.title;
        order.maintenanceType = job.maintenanceType;
        Reminder *reminder = [_jobDue reminderOfAsset:asset];
        if (reminder) [order lb_raiseFrom:reminder];
        NSMutableDictionary *given = [order.lb_draftGiven mutableCopy];
        [given addEntriesFromDictionary:@{ @"vehicle": asset.id.UUIDString ?: @"", @"job": job.id.UUIDString ?: @"", @"title": job.title ?: @"",
                                           @"maintenanceType": job.maintenanceType.name ?: @"" }];
        LBFormValues *values = [self valuesOfForm:@"RaiseJobOrder" given:given object:order error:&error];
        if (!values || ![values.session save:&error]) {
            if (values) return [self refuseOver:_jobPanel what:@"The job's orders cannot be made." values:values error:error];
            [_logbook.context rollback];
            return [_logbook reportError:error];
        }
    }
    _lastRefusal = nil;
    [self endSheet:_jobPanel];
    [self reload];
    LBJobWindowController *screen = [[LBJobWindowController alloc] initWithStore:_logbook.store job:job];
    screen.quiet = _logbook.quiet;
    [screen showWindow:nil];
    if (screen.isShown) [screen planJob:nil];
}

/* What cannot be done, said as the logbook says it. */
- (NSError *)refusal:(NSString *)why {
    return LBRefusal(why);
}

- (void)refuse:(NSString *)why {
    [_logbook reportError:[self refusal:why]];
}

- (void)cancelOperation:(id)sender {
    NSWindow *sheet = self.window.attachedSheet;
    if (sheet == _workOrderPanel) [self dismissWorkOrderPanel:sender];
    else if (sheet == _requestPanel) [self dismissRequestPanel:sender];
    else if (sheet == _ordersChangePanel) [self dismissOrdersChange:sender];
    else if (sheet == _placePanel) [self dismissPlacePanel:sender];
    else if (sheet == _crewPanel) [self dismissCrewPanel:sender];
    else if (sheet == _memberPanel) [self dismissMemberPanel:sender];
    else if (sheet == _installPanel) [self dismissInstallPanel:sender];
    else if (sheet == _jobPanel) [self dismissJobPanel:sender];
    else if (sheet == _placeWorkPanel) [self dismissPlaceWorkPanel:sender];
}

#pragma mark Locations and crews

/* The places and the crews, as the model's queries Places and Crews list
   them; what was chosen chosen again. */
- (void)reloadPlaces {
    NSManagedObjectContext *context = _logbook.context;
    NSArray *places = _placesList.selectedObjects, *crews = _crewsList.selectedObjects;
    self.placeRows = [LBPlaceLists placesInContext:context];
    self.crewRows = [LBPlaceLists crewsInContext:context];
    if (places.count) [_placesList setSelectedObjects:places];
    if (crews.count) [_crewsList setSelectedObjects:crews];
}

/* The model's form in its sheet, on the object, given what the form
   takes; refused (said) where it does not open. */
- (LBFormValues *)beginForm:(NSString *)name object:(NSManagedObject *)object given:(NSDictionary *)given panel:(NSWindow *)panel {
    if (self.window.attachedSheet || ![self.window makeFirstResponder:nil]) return nil;
    NSError *error = nil;
    LBFormValues *values = [self valuesOfForm:name given:given object:object error:&error];
    if (!values) {
        [_logbook.context rollback];
        [_logbook reportError:error];
        return nil;
    }
    return values;
}

/* Save: the form saved, the sheet gone; refused, why said over the
   sheet, and NO. */
- (BOOL)saveForm:(LBFormValues *)values panel:(NSWindow *)panel what:(NSString *)what {
    if (![panel makeFirstResponder:nil] || !values) return NO;
    ORMFormSession *session = values.session;
    NSError *error = nil;
    if (![session save:&error]) {
        [self refuseOver:panel what:[NSString stringWithFormat:@"The %@ cannot be saved.", what] values:values error:error];
        return NO;
    }
    _lastRefusal = nil;
    [self endSheet:panel];
    [self reload];
    return YES;
}

- (void)endSheet:(NSWindow *)panel {
    [self.window endSheet:panel];
    [panel orderOut:nil];
    if (panel == _placePanel) self.placeForm = nil;
    if (panel == _crewPanel) self.crewForm = nil;
    if (panel == _memberPanel) self.memberForm = nil;
    if (panel == _installPanel) self.installForm = nil;
    if (panel == _jobPanel) {
        self.jobForm = nil;
        _jobDue = nil;
    }
    if (panel == _requestPanel) self.requestForm = nil;
    if (panel == _ordersChangePanel) self.ordersChange = nil;
    if (panel == _placeWorkPanel) self.placeWorkForm = nil;
}

- (void)dismissSheet:(NSWindow *)panel {
    [_logbook.context rollback];
    [self endSheet:panel];
}

/* Saved as the logbook saves; refused, said, and nothing kept. */
- (BOOL)saveChanges {
    NSError *error = nil;
    if ([_logbook.store saveContext:_logbook.context error:&error]) {
        [self reload];
        return YES;
    }
    [_logbook.context rollback];
    [_logbook reportError:error];
    return NO;
}

- (NSString *)userEmail {
    return _logbook.store.user.email ?: @"";
}

/* What a place within the place is, by default: an area within a site, a
   system within an area or a system; a site at the top. */
- (IBAction)newPlace:(id)sender {
    FunctionalLocation *within = [self chosenIn:_placesList];
    FunctionalLocation *place = [FunctionalLocation lb_newWithin:within keeper:_logbook.store.user inContext:_logbook.context];
    [self editPlace:place];
}

/* Within: not itself, nor what is within it. */
- (void)editPlace:(FunctionalLocation *)place {
    LBFormValues *form = [self beginForm:@"SetUpPlace" object:place given:@{ @"keeper": [self userEmail] } panel:_placePanel];
    form.arrangesChoices = ^NSArray *(NSString *name, NSArray *choices) {
        if (![name isEqualToString:@"container"]) return choices;
        return [choices filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(FunctionalLocation *each, NSDictionary *bindings) {
            return ![each lb_isIn:place];
        }]];
    };
    self.placeForm = form;
    if (_placeForm) [self.window beginSheet:_placePanel completionHandler:nil];
}

- (IBAction)savePlace:(id)sender {
    FunctionalLocation *place = (FunctionalLocation *)_placeForm.object;
    if ([self saveForm:_placeForm panel:_placePanel what:@"place"] && place) [_placesList setSelectedObjects:@[ place ]];
}

- (IBAction)dismissPlacePanel:(id)sender {
    [self dismissSheet:_placePanel];
}

- (IBAction)removePlace:(id)sender {
    FunctionalLocation *place = [self chosenIn:_placesList];
    if (!place) return;
    if (place.lbAssets.count || place.functionalLocationsAsContainer.count) {
        return [self refuse:[NSString stringWithFormat:@"%@ has assets in it, or places within it: take them away first.", place.lbTitle]];
    }
    if (place.recordsAsWorkPlace.count) {
        return [self refuse:[NSString stringWithFormat:@"%@ has work orders: it is kept with them.", place.lbTitle]];
    }
    for (CrewCoverage *coverage in [place.crewCoverages copy]) [_logbook.context deleteObject:coverage];
    for (NSManagedObject *oversight in [place.placeOversights copy]) [_logbook.context deleteObject:oversight];
    [_logbook.context deleteObject:place];
    [self saveChanges];
}

/* An installation of the asset (nil: the form's first) at the place (nil:
   taken away), now, in its sheet. */
- (void)install:(Asset *)asset at:(FunctionalLocation *)place {
    User *user = _logbook.store.user;
    Installation *installation = [asset lb_newInstallationAt:place by:user];
    NSDictionary *given = @{ @"driver": user.email ?: @"", @"enteredBy": user.email ?: @"" };
    self.installForm = [self beginForm:@"InstallAsset" object:installation given:given panel:_installPanel];
    if (_installForm) [self.window beginSheet:_installPanel completionHandler:nil];
}

- (IBAction)installAsset:(id)sender {
    FunctionalLocation *place = [self chosenIn:_placesList];
    if (!place) return;
    Asset *asset = nil;
    for (Asset *each in [self assetsToChoose]) {
        if (each.installedAt != place) {
            asset = each;
            break;
        }
    }
    if (!asset) return [self refuse:@"Every asset is there already, or there is none: add one first."];
    [self install:asset at:place];
}

- (IBAction)takeAwayAsset:(id)sender {
    Asset *asset = [self chosenIn:_placeAssetsList];
    if (asset) [self install:asset at:nil];
}

- (IBAction)chooseInstallAsset:(id)sender {
    if (!_installForm || _assetPicker) return;
    Asset *now = [_installForm valueForKeyPath:@"vehicle"];
    _assetPicker = [self assetPickerTitled:@"Choose the Asset" of:_installAssetChoices.arrangedObjects chosen:now ? @[ now ] : @[] several:NO];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:_installPanel completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen.count) [controller.installForm setValue:chosen.firstObject forKeyPath:@"vehicle"];
    }];
}

- (IBAction)saveInstall:(id)sender {
    [self saveForm:_installForm panel:_installPanel what:@"installation"];
}

- (IBAction)dismissInstallPanel:(id)sender {
    [self dismissSheet:_installPanel];
}

- (IBAction)newCrew:(id)sender {
    Crew *crew = [Crew lb_newKeptBy:_logbook.store.user inContext:_logbook.context];
    self.crewForm = [self beginForm:@"SetUpCrew" object:crew given:@{ @"keeper": [self userEmail] } panel:_crewPanel];
    if (_crewForm) [self.window beginSheet:_crewPanel completionHandler:nil];
}

- (void)editCrew:(Crew *)crew {
    self.crewForm = [self beginForm:@"SetUpCrew" object:crew given:@{ @"keeper": [self userEmail] } panel:_crewPanel];
    if (_crewForm) [self.window beginSheet:_crewPanel completionHandler:nil];
}

- (IBAction)saveCrew:(id)sender {
    Crew *crew = (Crew *)_crewForm.object;
    if ([self saveForm:_crewForm panel:_crewPanel what:@"crew"] && crew) [_crewsList setSelectedObjects:@[ crew ]];
}

- (IBAction)dismissCrewPanel:(id)sender {
    [self dismissSheet:_crewPanel];
}

- (IBAction)removeCrew:(id)sender {
    Crew *crew = [self chosenIn:_crewsList];
    if (!crew) return;
    for (NSManagedObject *each in [crew.crewMemberships copy]) [_logbook.context deleteObject:each];
    for (NSManagedObject *each in [crew.crewCoverages copy]) [_logbook.context deleteObject:each];
    [_logbook.context deleteObject:crew];
    [self saveChanges];
}

- (IBAction)addCrewMember:(id)sender {
    Crew *crew = [self chosenIn:_crewsList];
    if (!crew) return;
    CrewMembership *membership = [crew lb_newMembershipFrom:[NSDate date]];
    self.memberForm = [self beginForm:@"AddCrewMember" object:membership given:@{ @"crew": crew.id.UUIDString ?: @"" } panel:_memberPanel];
    if (_memberForm) [self.window beginSheet:_memberPanel completionHandler:nil];
}

- (IBAction)saveMember:(id)sender {
    [self saveForm:_memberForm panel:_memberPanel what:@"member"];
}

- (IBAction)dismissMemberPanel:(id)sender {
    [self dismissSheet:_memberPanel];
}

- (IBAction)removeCrewMember:(id)sender {
    CrewMembership *membership = [self chosenIn:_crewMembersList];
    if (!membership) return;
    [_logbook.context deleteObject:membership];
    [self saveChanges];
}

- (IBAction)coverPlace:(id)sender {
    Crew *crew = [self chosenIn:_crewsList];
    if (!crew || _assetPicker || self.window.attachedSheet) return;
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    for (FunctionalLocation *place in _placeRows) {
        [rows addObject:[LBPickerRow rowOf:place columns:@[ place.lbPath, place.lbKindText, place.lbCrewsText ]]];
    }
    _assetPicker = [[LBPicker alloc] initWithTitle:@"Cover Places" columns:@[ @"Place", @"Kind", @"Crews" ] rows:rows
                                            chosen:crew.lbPlaces several:YES];
    __weak LBMaintenanceController *weakSelf = self;
    [_assetPicker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        LBMaintenanceController *controller = weakSelf;
        if (!controller) return;
        controller->_assetPicker = nil;
        if (chosen) [controller crew:crew covers:chosen];
    }];
}

/* The crew covering the places, and no others. */
- (void)crew:(Crew *)crew covers:(NSArray<FunctionalLocation *> *)places {
    NSManagedObjectContext *context = _logbook.context;
    NSMutableArray *left = [places mutableCopy];
    for (CrewCoverage *coverage in [crew.crewCoverages copy]) {
        if ([left containsObject:coverage.functionalLocation]) [left removeObject:coverage.functionalLocation];
        else [context deleteObject:coverage];
    }
    for (FunctionalLocation *place in left) [crew lb_cover:place];
    if (context.hasChanges) [self saveChanges];
}

- (IBAction)uncoverPlace:(id)sender {
    Crew *crew = [self chosenIn:_crewsList];
    FunctionalLocation *place = [self chosenIn:_crewPlacesList];
    if (!crew || !place) return;
    NSMutableArray *kept = [crew.lbPlaces mutableCopy];
    [kept removeObject:place];
    [self crew:crew covers:kept];
}

#pragma mark The inspector

- (BOOL)inspectorHasChoice {
    NSString *tab = _tabs.selectedTabViewItem.identifier;
    if ([tab isEqualToString:@"assets"]) return _assetsList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"workOrders"]) return _workOrdersList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"requests"]) return _requestsList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"preventive"]) return _schedulesList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"locations"]) return _placesList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"crews"]) return _crewsList.selectedObjects.count == 1;
    return NO;
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    if (tabView != _tabs) return;
    [self inspectorFollowTab:item];
    [[LBWorkspace current] screenChangedPlace:self];
    [self tabShown];
}

#pragma mark Indicators

/* The Maintenance report, worked out as its page is shown. */
- (void)tabShown {
    if (![_tabs.selectedTabViewItem.identifier isEqualToString:@"indicators"] || !_indicatorsArea.window) return;
    if (!_indicators) {
        NSURL *url = [[NSBundle bundleForClass:[LBMaintenanceController class]] URLForResource:@"Maintenance" withExtension:@"rdl"];
        RDLReportViewController *viewer = [[RDLReportViewController alloc] init];
        viewer.dataSource = self;
        NSView *view = viewer.view;
        view.frame = _indicatorsArea.bounds;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [_indicatorsArea addSubview:view];
        NSError *error = nil;
        if (!url || ![viewer loadURL:url error:&error]) {
            NSLog(@"Logbook: the Maintenance report not read: %@", error.localizedDescription);
            return;
        }
        self.indicators = viewer;
        _indicatorsStale = NO;
        return;
    }
    if (_indicatorsStale) {
        _indicatorsStale = NO;
        [_indicators reloadData];
    }
}

- (id)rowsForDataSet:(NSString *)dataSetName inReport:(RDLReport *)report parameters:(NSDictionary<NSString *, id> *)parameters {
    LBReportData *data = [[LBReportData alloc] initWithContext:_logbook.context];
    id from = parameters[@"From"], to = parameters[@"To"];
    NSDate *start = [from isKindOfClass:[NSDate class]] ? from : nil, *end = [to isKindOfClass:[NSDate class]] ? to : nil;
    if ([dataSetName isEqualToString:@"Assets"]) return [data indicatorsOfAssetsFrom:start to:end] ?: @[];
    if ([dataSetName isEqualToString:@"Classes"]) return [data indicatorsOfClassesFrom:start to:end] ?: @[];
    if ([dataSetName isEqualToString:@"Failures"]) return [data failuresFrom:start to:end] ?: @[];
    return nil;
}

#pragma mark Leaving

- (BOOL)shouldLeave {
    if (!self.isViewLoaded) return YES;
    return !self.window.attachedSheet && [self.window makeFirstResponder:nil];
}

@end
