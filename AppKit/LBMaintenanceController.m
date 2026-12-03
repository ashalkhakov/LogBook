#import "LBMaintenanceController.h"
#import "LBMainWindowController.h"
#import "LBWorkspace.h"
#import "LBStore.h"
#import "LBLocalStore.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBProcedures.h"
#import "LBCalendarController.h"
#import "LBReportData.h"
#import "LBWorkOrderWindowController.h"
#import "MaintenanceType+CoreDataClass.h"
#import <RDLKitUI/RDLKitUI.h>

/* What each list's search looks in. */
static NSString *const LBAssetsSearched = @"vehicleName CONTAINS[cd] $s OR lbKindText CONTAINS[cd] $s OR lbStateText CONTAINS[cd] $s "
                                          @"OR lbCriticalityText CONTAINS[cd] $s OR lbNextDueText CONTAINS[cd] $s";
static NSString *const LBWorkOrdersSearched = @"lbOrderTitle CONTAINS[cd] $s OR lbAssetText CONTAINS[cd] $s OR lbTypeText CONTAINS[cd] $s "
                                              @"OR lbStateText CONTAINS[cd] $s OR lbAssigneeText CONTAINS[cd] $s";
static NSString *const LBSchedulesSearched = @"lbAssetText CONTAINS[cd] $s OR lbWork CONTAINS[cd] $s OR lbPlanText CONTAINS[cd] $s "
                                             @"OR lbEvery CONTAINS[cd] $s";

@interface LBMaintenanceController ()
@property (nonatomic, readwrite, copy) NSArray<Asset *> *assetRows;
@property (nonatomic, readwrite, copy) NSArray<Service *> *workOrders;
@property (nonatomic, readwrite, copy) NSArray<Schedule *> *schedules;
@property (nonatomic, readwrite, copy) NSArray<Asset *> *assetChoices;
@property (nonatomic, readwrite, copy) NSArray<MaintenanceType *> *maintenanceTypes;
@property (nonatomic, readwrite, strong) RDLReportViewController *indicators;
@end

@implementation LBMaintenanceController {
    LBMainWindowController *_logbook;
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
        _assetChoices = @[];
        _maintenanceTypes = @[];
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
    _calendar.windowController = _logbook;
    for (NSTableView *table in @[ _assetsTable, _workOrdersTable, _schedulesTable ]) {
        table.target = self;
        table.doubleAction = @selector(openChosen:);
    }
    for (NSPopUpButton *filter in @[ _workOrderAssetFilter, _scheduleAssetFilter, _calendarAssetFilter ]) filter.menu.delegate = self;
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
    NSArray<Asset *> *all = [self allAssets];
    if (!_chosenAssets) return all;
    NSMutableArray<Asset *> *chosen = [NSMutableArray array];
    for (Asset *asset in all) {
        if ([_chosenAssets containsObject:asset]) [chosen addObject:asset];
    }
    return chosen.count ? chosen : all;
}

- (void)reload {
    if (!self.isViewLoaded) return;
    NSArray<Asset *> *shown = [self shownAssets];
    self.assetRows = [self allAssets];
    self.workOrders = [LBMaintenance workOrdersOfAssets:shown filter:(LBWorkOrderFilter)_workOrderState];
    self.schedules = [LBMaintenance schedulesOfAssets:shown];
    _calendar.assets = (NSArray<Vehicle *> *)shown;
    [self titleFilters];
    if (_tabs.selectedTabViewItem) [self inspectorFollowTab:_tabs.selectedTabViewItem];
}

- (IBAction)workOrderStateChosen:(id)sender {
    self.workOrderState = _workOrderStateControl.selectedSegment;
}

- (void)setWorkOrderState:(NSInteger)workOrderState {
    _workOrderState = workOrderState;
    if (_workOrderStateControl.selectedSegment != workOrderState) _workOrderStateControl.selectedSegment = workOrderState;
    self.workOrders = [LBMaintenance workOrdersOfAssets:[self shownAssets] filter:(LBWorkOrderFilter)workOrderState];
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

/* Each pull-down's items as it opens: All Assets, then each asset,
   checked where chosen (the first item is the pull-down's title). */
- (void)menuNeedsUpdate:(NSMenu *)menu {
    while (menu.numberOfItems > 3) [menu removeItemAtIndex:3];
    NSArray<Asset *> *chosen = _chosenAssets;
    [menu itemAtIndex:1].state = chosen ? NSControlStateValueOff : NSControlStateValueOn;
    NSMenuItem *template = [menu itemAtIndex:1];
    for (Asset *asset in [self allAssets]) {
        NSMenuItem *item = [template copy];
        item.title = asset.lbTitle ?: @"";
        item.tag = 1;
        item.representedObject = asset;
        item.state = [chosen containsObject:asset] ? NSControlStateValueOn : NSControlStateValueOff;
        [menu addItem:item];
    }
}

- (IBAction)chooseAssetFilter:(id)sender {
    NSMenuItem *item = [sender isKindOfClass:[NSMenuItem class]] ? sender : [sender selectedItem];
    Asset *asset = item.representedObject;
    if (![asset isKindOfClass:[Asset class]]) {
        self.chosenAssets = nil;
        return;
    }
    NSMutableArray<Asset *> *chosen = [NSMutableArray arrayWithArray:_chosenAssets ?: @[]];
    if ([chosen containsObject:asset]) [chosen removeObject:asset];
    else [chosen addObject:asset];
    self.chosenAssets = chosen;
}

/* The pull-downs' title: "All Assets", the one chosen, or how many. */
- (void)titleFilters {
    NSArray<Asset *> *chosen = _chosenAssets;
    NSString *title = !chosen ? @"All Assets" : chosen.count == 1 ? chosen.firstObject.lbTitle ?: @""
                                                                    : [NSString stringWithFormat:@"%lu Assets", (unsigned long)chosen.count];
    for (NSPopUpButton *filter in @[ _workOrderAssetFilter, _scheduleAssetFilter, _calendarAssetFilter ]) {
        [filter itemAtIndex:0].title = title;
        [filter synchronizeTitleAndSelectedItem];
    }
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
    } else if ([tab isEqualToString:@"preventive"]) {
        Schedule *schedule = [self chosenIn:_schedulesList];
        if (schedule.vehicle && [workspace showAsset:schedule.vehicle]) [_logbook showRemindersTab];
    }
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

- (IBAction)newWorkOrder:(id)sender {
    if (self.window.attachedSheet || ![self.window makeFirstResponder:nil]) return;
    NSArray<Asset *> *assets = [self allAssets];
    if (!assets.count) {
        [_logbook reportError:[NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                                              userInfo:@{ NSLocalizedDescriptionKey: @"Add an asset first: a work order is work on one." }]];
        return;
    }
    Asset *chosen = _chosenAssets.count == 1 ? _chosenAssets.firstObject : nil;
    if (!chosen) chosen = [[self chosenIn:_workOrdersList] vehicle] ?: [[self chosenIn:_schedulesList] vehicle] ?: [self chosenIn:_assetsList];
    self.assetChoices = assets;
    self.maintenanceTypes = [LBMaintenance typesInContext:_logbook.context];
    self.orderAsset = [assets containsObject:chosen] ? chosen : assets.firstObject;
    self.orderTitle = @"";
    self.orderType = [LBMaintenance defaultTypeInContext:_logbook.context];
    [self.window beginSheet:_workOrderPanel completionHandler:nil];
}

- (void)endWorkOrderPanel {
    [self.window endSheet:_workOrderPanel];
    [_workOrderPanel orderOut:nil];
}

- (IBAction)dismissWorkOrderPanel:(id)sender {
    [self endWorkOrderPanel];
}

- (IBAction)createWorkOrder:(id)sender {
    if (![_workOrderPanel makeFirstResponder:nil]) return;
    NSError *error = nil;
    Service *order = [LBMaintenance newWorkOrderOfAsset:_orderAsset title:_orderTitle ?: @"" type:_orderType by:_logbook.store.user
                                                  error:&error];
    if (!order) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"The work order cannot be made.";
        alert.informativeText = error.localizedDescription ?: @"";
        if (_logbook.quiet) [_logbook reportError:error];
        else [alert beginSheetModalForWindow:_workOrderPanel completionHandler:nil];
        return;
    }
    if (![_logbook saveChanges]) {
        [_logbook.context deleteObject:order];
        [_logbook.context processPendingChanges];
        return;
    }
    [self endWorkOrderPanel];
    if (_workOrderState == 1) self.workOrderState = 0;
    [self reload];
    [_workOrdersList setSelectedObjects:@[ order ]];
    [self openWorkOrder:order planning:YES];
}

- (void)cancelOperation:(id)sender {
    if (self.window.attachedSheet == _workOrderPanel) [self dismissWorkOrderPanel:sender];
}

#pragma mark The inspector

- (BOOL)inspectorHasChoice {
    NSString *tab = _tabs.selectedTabViewItem.identifier;
    if ([tab isEqualToString:@"assets"]) return _assetsList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"workOrders"]) return _workOrdersList.selectedObjects.count == 1;
    if ([tab isEqualToString:@"preventive"]) return _schedulesList.selectedObjects.count == 1;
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
    return self.window.attachedSheet != _workOrderPanel && [self.window makeFirstResponder:nil];
}

@end
