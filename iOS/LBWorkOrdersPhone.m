#import "LBWorkOrdersPhone.h"
#import "LBFormRows.h"
#import "LBAreasPhone.h"
#import "LBRequestsPhone.h"
#import "Job+CoreDataClass.h"
#import "LBPlaceLists.h"
#import "LBMaintenance.h"
#import "LBWorkOrderSteps.h"
#import "LBCalendar.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "Asset+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "User+CoreDataClass.h"

NSArray<NSString *> *LBSentences(NSError *error) {
    NSArray<NSString *> *sentences = error ? [LBLocalStore sentencesOfError:error] : @[];
    return sentences.count ? sentences : @[ error.localizedDescription ?: @"Not saved." ];
}

/* The model day as the picker shows it: that day, here. */
NSDate *LBShownDay(NSDate *day) {
    if (!day) return [NSDate date];
    NSCalendar *utc = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSDateComponents *parts = [utc components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:day];
    parts.hour = 12;
    return [[NSCalendar currentCalendar] dateFromComponents:parts] ?: day;
}

/* A list to pick one of, its rows' titles; picked: the block given its index. */
@interface LBPickViewController : UITableViewController
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic) NSInteger chosen;
@property (nonatomic, copy) void (^picked)(NSInteger index);
@end

@implementation LBPickViewController
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_titles.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"pick"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"pick"];
    cell.textLabel.text = _titles[(NSUInteger)indexPath.row];
    cell.accessoryType = indexPath.row == _chosen ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    _chosen = indexPath.row;
    if (_picked) _picked(indexPath.row);
    [self.navigationController popViewControllerAnimated:YES];
}
@end

void LBPick(UIViewController *over, NSString *title, NSArray<NSString *> *titles, NSInteger chosen, void (^picked)(NSInteger)) {
    LBPickViewController *pick = [[LBPickViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    pick.title = title;
    pick.titles = titles;
    pick.chosen = chosen;
    pick.picked = picked;
    [over.navigationController pushViewController:pick animated:YES];
}

/* The Assets button's title: "All Assets", the one chosen, or how many. */
static NSString *LBAssetsTitle(LBPhone *phone) {
    NSArray *chosen = phone.chosenAssets;
    if (!chosen) return @"All Assets";
    NSArray *shown = [phone shownAssets];
    return shown.count == 1 ? [shown.firstObject lbTitle] : [NSString stringWithFormat:@"%lu Assets", (unsigned long)shown.count];
}

/* A list's header laid out as wide as its rows: the middle view between
   the buttons at its ends (where it has them). */
static void LBLayOutHeader(UITableView *table, UIView *middle, UIView *left, UIView *right) {
    UIView *header = table.tableHeaderView;
    CGFloat width = CGRectGetWidth(table.bounds);
    if (!header || width <= 0) return;
    CGFloat inset = MAX(table.layoutMargins.left, 16), height = 44;
    CGFloat from = inset, to = width - inset;
    if (left) {
        left.frame = CGRectMake(from, 0, 44, height);
        from += 44;
    }
    if (right) {
        right.frame = CGRectMake(to - 44, 0, 44, height);
        to -= 44;
    }
    CGFloat middleHeight = [middle isKindOfClass:[UISegmentedControl class]] ? 32 : height;
    middle.frame = CGRectMake(from, (height - middleHeight) / 2, MAX(to - from, 0), middleHeight);
    if (CGRectGetWidth(header.frame) != width) {
        header.frame = CGRectMake(0, 0, width, height);
        table.tableHeaderView = header;
    }
}

static void LBPresentAssetPicker(UIViewController *over, LBPhone *phone);

#pragma mark - Work Orders

@implementation LBWorkOrdersViewController {
    LBPhone *_phone;
    UISegmentedControl *_states;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _orders = @[];
        self.title = @"Work Orders";
        for (NSNotificationName name in @[ LBLocalStoreDidChangeNotification, LBPhoneAssetsChosenNotification ]) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:name object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(newWorkOrder:)];
    add.accessibilityLabel = @"New Work Order";
    UIBarButtonItem *requests = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"tray"] style:UIBarButtonItemStylePlain target:self
                                                                action:@selector(showRequests:)];
    requests.accessibilityLabel = @"Requests";
    self.navigationItem.rightBarButtonItems = @[ add, requests ];
    UIBarButtonItem *assets = [[UIBarButtonItem alloc] initWithTitle:LBAssetsTitle(_phone) style:UIBarButtonItemStylePlain target:self
                                                              action:@selector(chooseAssets:)];
    UIBarButtonItem *areas = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"map"] style:UIBarButtonItemStylePlain
                                                             target:self action:@selector(showAreas:)];
    areas.accessibilityLabel = @"Areas";
    self.navigationItem.leftBarButtonItems = @[ assets, areas ];
    _states = [[UISegmentedControl alloc] initWithItems:@[ @"Open", @"Done", @"All" ]];
    _states.selectedSegmentIndex = _state;
    [_states addTarget:self action:@selector(stateChosen:) forControlEvents:UIControlEventValueChanged];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 44)];
    [header addSubview:_states];
    self.tableView.tableHeaderView = header;
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(sync:) forControlEvents:UIControlEventValueChanged];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

/* The segments as wide as the rows beneath them. */
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    LBLayOutHeader(self.tableView, _states, nil, nil);
}

- (void)changed:(NSNotification *)note {
    if (note.object != _phone && note.object != _phone.store) return;
    [self reload];
}

- (void)sync:(id)sender {
    [_phone.store sync];
    [self.refreshControl endRefreshing];
}

- (void)stateChosen:(UISegmentedControl *)control {
    self.state = control.selectedSegmentIndex;
}

- (void)setState:(NSInteger)state {
    _state = state;
    _states.selectedSegmentIndex = state;
    [self reload];
}

- (void)reload {
    _orders = [LBMaintenance workOrdersOfAssets:[_phone shownAssets] filter:(LBWorkOrderFilter)_state];
    self.navigationItem.leftBarButtonItem.title = LBAssetsTitle(_phone);
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSString *)detailOf:(Service *)order {
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:order.lbAssetText, order.lbStateText, nil];
    if (order.lbPlannedText.length) [parts addObject:order.lbPlannedText];
    return [parts componentsJoinedByString:@" · "];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Service *order in _orders) [rows addObject:[NSString stringWithFormat:@"%@ — %@", order.lbOrderTitle, [self detailOf:order]]];
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_orders.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (_orders.count) return nil;
    return _state == 1 ? @"No work orders done." : @"No work orders: + makes one.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"order"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"order"];
    Service *order = _orders[(NSUInteger)indexPath.row];
    cell.textLabel.text = order.lbOrderTitle;
    cell.detailTextLabel.text = [self detailOf:order];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self showOrder:_orders[(NSUInteger)indexPath.row]];
}

- (UIViewController *)showOrder:(Service *)order {
    LBWorkOrderViewController *page = [[LBWorkOrderViewController alloc] initWithOrder:order phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (IBAction)chooseAssets:(id)sender {
    LBPresentAssetPicker(self, _phone);
}

- (UIViewController *)showRequests:(id)sender {
    LBRequestsViewController *requests = [[LBRequestsViewController alloc] initWithPhone:_phone];
    [self.navigationController pushViewController:requests animated:sender != nil];
    return requests;
}

- (UIViewController *)showAreas:(id)sender {
    LBAreasViewController *areas = [[LBAreasViewController alloc] initWithPhone:_phone];
    [self.navigationController pushViewController:areas animated:sender != nil];
    return areas;
}

- (IBAction)newWorkOrder:(id)sender {
    NSArray<Vehicle *> *shown = [_phone shownAssets];
    if (!shown.count) {
        LBTell(self, @"No Asset", @[ @"Add an asset first, or have one shared with you: the Asset tab." ]);
        return;
    }
    LBNewWorkOrderViewController *form = [[LBNewWorkOrderViewController alloc] initWithPhone:_phone
                                                                                       asset:shown.count == 1 ? shown.firstObject : _phone.vehicle];
    __weak LBWorkOrdersViewController *weakSelf = self;
    form.created = ^(Service *order) {
        LBWorkOrdersViewController *list = weakSelf;
        if (!list) return;
        [list dismissViewControllerAnimated:YES completion:^{
            list.state = 0;
            LBShowPlanOf(order, list, list->_phone);
        }];
    };
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:form];
    [self presentViewController:navigation animated:YES completion:nil];
}

- (Service *)createWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(MaintenanceType *)type problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Service *order = [LBWorkOrderSteps raiseWorkOrderOfAsset:asset title:title type:type store:_phone.store error:&error];
    if (!order) {
        if (problems) *problems = LBSentences(error);
        return nil;
    }
    [self reload];
    return order;
}

@end

#pragma mark - The assets chosen

/* A picker, as a value help dialog is: shown over the screen, every asset
   with its kind, state and criticality, searched, each ticked or not;
   Choose takes those ticked (none: all), Cancel leaves the choice as it
   was. */
@implementation LBAssetFilterViewController {
    LBPhone *_phone;
    NSArray<Vehicle *> *_assets;
    NSArray<Vehicle *> *_shown;
    NSMutableArray<Vehicle *> *_ticked;
    UISearchController *_search;
    UILabel *_count;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _assets = [phone vehicles];
        _shown = _assets;
        _ticked = [NSMutableArray arrayWithArray:phone.chosenAssets ?: @[]];
        self.title = @"Choose Assets";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                          action:@selector(cancel:)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Choose" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(choose:)];
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchResultsUpdater = (id<UISearchResultsUpdating>)self;
    _search.searchBar.placeholder = @"Search";
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    _count = [[UILabel alloc] init];
    _count.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _count.textColor = [UIColor secondaryLabelColor];
    self.toolbarItems = @[ [[UIBarButtonItem alloc] initWithCustomView:_count],
                           [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
                           [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(clear:)] ];
    [self countTicked];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setToolbarHidden:NO animated:animated];
}

- (void)countTicked {
    _count.text = _ticked.count ? [NSString stringWithFormat:@"%lu selected", (unsigned long)_ticked.count] : @"None selected: all";
    [_count sizeToFit];
}

- (NSString *)detailOf:(Vehicle *)asset {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *part in @[ asset.lbKindText, asset.lbStateText, asset.lbCriticalityText ]) {
        if (part.length) [parts addObject:part];
    }
    return [parts componentsJoinedByString:@" · "];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)controller {
    [self searchFor:controller.searchBar.text];
}

- (void)searchFor:(NSString *)text {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!trimmed.length) {
        _shown = _assets;
    } else {
        NSMutableArray *shown = [NSMutableArray array];
        for (Vehicle *asset in _assets) {
            NSString *said = [NSString stringWithFormat:@"%@ %@", asset.lbTitle, [self detailOf:asset]];
            if ([said rangeOfString:trimmed options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound)
                [shown addObject:asset];
        }
        _shown = shown;
    }
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_shown.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _shown.count ? @"Work Orders and the Calendar show the assets chosen; none chosen, all of them." : @"No asset has that.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"asset"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"asset"];
    Vehicle *asset = _shown[(NSUInteger)indexPath.row];
    cell.textLabel.text = asset.lbTitle;
    cell.detailTextLabel.text = [self detailOf:asset];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = [_ticked containsObject:asset] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self tick:_shown[(NSUInteger)indexPath.row]];
}

- (void)tick:(Vehicle *)asset {
    if ([_ticked containsObject:asset]) [_ticked removeObject:asset];
    else [_ticked addObject:asset];
    [self countTicked];
    NSUInteger row = [_shown indexOfObject:asset];
    if (row != NSNotFound && self.isViewLoaded)
        [self.tableView reloadRowsAtIndexPaths:@[ [NSIndexPath indexPathForRow:(NSInteger)row inSection:0] ]
                              withRowAnimation:UITableViewRowAnimationNone];
}

- (NSArray<Vehicle *> *)ticked {
    return [_ticked copy];
}

- (IBAction)clear:(id)sender {
    [_ticked removeAllObjects];
    [self countTicked];
    [self.tableView reloadData];
}

- (void)close {
    if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    else [self.navigationController popViewControllerAnimated:YES];
}

- (IBAction)cancel:(id)sender {
    [self close];
}

- (IBAction)choose:(id)sender {
    NSMutableArray *chosen = [NSMutableArray array];
    for (Vehicle *asset in _assets) {
        if ([_ticked containsObject:asset]) [chosen addObject:asset];
    }
    _phone.chosenAssets = chosen;
    [self close];
}

@end

/* The picker shown over the screen, in a navigation bar of its own. */
static void LBPresentAssetPicker(UIViewController *over, LBPhone *phone) {
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:[[LBAssetFilterViewController alloc] initWithPhone:phone]];
    [over presentViewController:navigation animated:YES completion:nil];
}

#pragma mark - New Work Order

@implementation LBNewWorkOrderViewController {
    LBPhone *_phone;
    LBFormRows *_rows;
}

- (instancetype)initWithPhone:(LBPhone *)phone asset:(Asset *)asset {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _asset = asset;
        _workText = @"";
        _type = [MaintenanceType lb_defaultInContext:phone.store.context];
        _rows = [[LBFormRows alloc] initWithForm:@"RaiseWorkOrder"];
        [_rows addField:@"vehicle" title:@"Asset"];
        [_rows addField:@"title" title:@"Work"];
        [_rows addField:@"maintenanceType" title:@"Type"];
        self.title = @"New Work Order";
    }
    return self;
}

- (LBFormRows *)formRows {
    return _rows;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                          action:@selector(cancel:)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Create" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(create:)];
}

- (void)cancel:(id)sender {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Saved as a draft: plan it next.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return [_rows noteCellAt:indexPath.row];
    UITableViewCell *cell = field == 0 ? LBOpeningCell(LBValueCell(@"", _asset.lbTitle))
                          : field == 1 ? LBFieldCell(@"Work", _workText, @"What it is for", UIKeyboardTypeDefault, 1, self)
                                       : LBOpeningCell(LBValueCell(@"", _type.name));
    [_rows styleTitleOf:cell field:field];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak LBNewWorkOrderViewController *weakSelf = self;
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return;
    if (field == 0) {
        NSArray<Vehicle *> *assets = [_phone vehicles];
        LBPick(self, @"Asset", [assets valueForKey:@"lbTitle"], _asset ? (NSInteger)[assets indexOfObject:(Vehicle *)_asset] : -1, ^(NSInteger index) {
            weakSelf.asset = assets[(NSUInteger)index];
            [weakSelf.tableView reloadData];
        });
    } else if (field == 2) {
        NSArray<MaintenanceType *> *types = [MaintenanceType lb_allInContext:_phone.store.context];
        LBPick(self, @"Type", [types valueForKey:@"name"], _type ? (NSInteger)[types indexOfObject:_type] : -1, ^(NSInteger index) {
            weakSelf.type = types[(NSUInteger)index];
            [weakSelf.tableView reloadData];
        });
    }
}

- (void)fieldChanged:(UITextField *)field {
    _workText = field.text ?: @"";
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (IBAction)create:(id)sender {
    [self.view endEditing:YES];
    NSError *error = nil;
    Service *order = [LBWorkOrderSteps raiseWorkOrderOfAsset:_asset title:_workText type:_type store:_phone.store error:&error];
    NSArray<NSString *> *rest = [_rows showRefusal:order ? nil : error in:self.tableView section:0];
    if (!order) {
        if (rest.count) LBTell(self, @"Not Made", rest);
        return;
    }
    if (_created) _created(order);
    else [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - A work order

@implementation LBWorkOrderViewController {
    LBPhone *_phone;
}

- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _order = order;
        _phone = phone;
        self.title = order.lbOrderTitle;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)changed:(NSNotification *)note {
    self.title = _order.lbOrderTitle;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSArray<NSString *> *> *)facts {
    NSMutableArray *facts = [NSMutableArray arrayWithObjects:@[ _order.workPlace ? @"At" : @"Asset", _order.lbAssetText ], @[ @"Type", _order.lbTypeText ],
                                                             @[ @"State", _order.lbStateText ], nil];
    if (_order.lbPlannedText.length) [facts addObject:@[ @"Planned", _order.lbPlannedText ]];
    if (_order.lbAssigneeText.length) [facts addObject:@[ @"Assigned to", _order.lbAssigneeText ]];
    if (_order.note.length) [facts addObject:@[ @"Note", _order.note ]];
    return facts;
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray<NSString *> *fact in [self facts]) [rows addObject:[NSString stringWithFormat:@"%@: %@", fact[0], fact[1]]];
    if (_order.lb_mayPlan) [rows addObject:@"Plan…"];
    if (_order.lb_mayDo) [rows addObject:@"Do the Work…"];
    if (self.mayPutOff) [rows addObject:@"Put Off…"];
    return rows;
}

- (BOOL)mayPutOff {
    return [_order lb_mayBePutOffBy:_phone.store.user];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)[self facts].count : self.mayPutOff ? 3 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return nil;
    if (!_order.lb_isOpenWorkOrder) return @"It is done with: nothing more to do here.";
    return _order.lb_mayDo ? nil : @"Plan it first: when, and by whom.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        NSArray<NSString *> *fact = [self facts][(NSUInteger)indexPath.row];
        return LBValueCell(fact[0], fact[1]);
    }
    return indexPath.row == 0 ? LBActionCell(@"Plan…", _order.lb_mayPlan)
         : indexPath.row == 1 ? LBActionCell(@"Do the Work…", _order.lb_mayDo)
                              : LBActionCell(@"Put Off…", YES);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if (indexPath.row == 0 && _order.lb_mayPlan) [self plan:nil];
    if (indexPath.row == 1 && _order.lb_mayDo) [self doWork:nil];
    if (indexPath.row == 2) [self putOff:nil];
}

- (UIViewController *)plan:(id)sender {
    LBPlanWorkOrderViewController *form = [[LBPlanWorkOrderViewController alloc] initWithOrder:_order phone:_phone];
    [self.navigationController pushViewController:form animated:YES];
    return form;
}

- (UIViewController *)putOff:(id)sender {
    LBPutOffViewController *form = [[LBPutOffViewController alloc] initWithOrder:_order phone:_phone];
    [self.navigationController pushViewController:form animated:YES];
    return form;
}

- (UIViewController *)doWork:(id)sender {
    LBDoWorkOrderViewController *form = [[LBDoWorkOrderViewController alloc] initWithOrder:_order phone:_phone];
    [self.navigationController pushViewController:form animated:YES];
    return form;
}

@end

LBWorkOrderViewController *LBShowPlanOf(Service *order, UIViewController *over, LBPhone *phone) {
    LBWorkOrderViewController *page = [[LBWorkOrderViewController alloc] initWithOrder:order phone:phone];
    LBPlanWorkOrderViewController *form = [[LBPlanWorkOrderViewController alloc] initWithOrder:order phone:phone];
    UINavigationController *navigation = over.navigationController;
    [navigation setViewControllers:[navigation.viewControllers arrayByAddingObjectsFromArray:@[ page, form ]] animated:YES];
    return page;
}

#pragma mark - Put off

@implementation LBPutOffViewController {
    Service *_order;
    LBPhone *_phone;
}

- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _order = order;
        _phone = phone;
        /* A week after its day, or tomorrow where that is past. */
        NSDate *tomorrow = LBLocalDay([NSDate dateWithTimeIntervalSinceNow:86400]);
        NSDate *week = [order.plannedDate dateByAddingTimeInterval:7 * 86400];
        _day = week ? [week laterDate:tomorrow] : tomorrow;
        self.title = @"Put Off";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Put Off" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(submit:)];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"It leaves its job, and is raised again on its own for the day.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.row == 0 ? LBValueCell(_order.workPlace ? @"At" : @"Asset", _order.lbAssetText)
                              : LBDateCell(@"To", LBShownDay(_day), UIDatePickerModeDate, self, @selector(dayPicked:));
}

- (void)dayPicked:(UIDatePicker *)picker {
    _day = LBLocalDay(picker.date);
}

- (Service *)putOffWithProblems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Service *again = [LBWorkOrderSteps putOffOrder:_order to:_day store:_phone.store waiting:NULL error:&error];
    if (!again && problems) *problems = LBSentences(error);
    return again;
}

- (void)submit:(id)sender {
    NSArray *problems = nil;
    if (![self putOffWithProblems:&problems]) return LBTell(self, @"Not Put Off", problems);
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Plan the work

@implementation LBPlanWorkOrderViewController {
    Service *_order;
    LBPhone *_phone;
    LBFormRows *_rows;
}

- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _order = order;
        _phone = phone;
        _plannedDay = order.plannedDate ?: LBLocalDay([NSDate dateWithTimeIntervalSinceNow:86400]);
        _assignee = order.assignee ?: phone.store.user;
        _type = order.maintenanceType ?: [MaintenanceType lb_defaultInContext:phone.store.context];
        _planned = YES;
        _note = order.note ?: @"";
        _rows = [[LBFormRows alloc] initWithForm:order.lb_planFormName];
        _rows.saving = order;
        [_rows addField:@"plannedDate" title:@"Planned for"];
        [_rows addField:@"assignee" title:@"Assigned to"];
        [_rows addField:@"maintenanceType" title:@"Type"];
        [_rows addField:@"workState" title:@"State"];
        [_rows addField:@"note" title:@"Note"];
        self.title = @"Plan the Work";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Submit" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(submit:)];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return [_rows noteCellAt:indexPath.row];
    UITableViewCell *cell;
    switch (field) {
    case 0: cell = LBDateCell(@"", LBShownDay(_plannedDay), UIDatePickerModeDate, self, @selector(dayPicked:)); break;
    case 1: cell = LBOpeningCell(LBValueCell(@"", _assignee.lbTitle ?: @"No one")); break;
    case 2: cell = LBOpeningCell(LBValueCell(@"", _type.name)); break;
    case 3: cell = LBOpeningCell(LBValueCell(@"", _planned ? LBWorkPlanned : LBWorkCancelled)); break;
    default: cell = LBFieldCell(@"Note", _note, @"", UIKeyboardTypeDefault, 4, (id<UITextFieldDelegate>)self); break;
    }
    [_rows styleTitleOf:cell field:field];
    return cell;
}

- (void)dayPicked:(UIDatePicker *)picker {
    _plannedDay = LBLocalDay(picker.date);
}

- (void)fieldChanged:(UITextField *)field {
    _note = field.text ?: @"";
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak LBPlanWorkOrderViewController *weakSelf = self;
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return;
    if (field == 1) {
        NSArray<User *> *users = _order.lb_assignees;
        LBPick(self, @"Assigned to", [users valueForKey:@"lbTitle"], _assignee ? (NSInteger)[users indexOfObject:_assignee] : -1, ^(NSInteger index) {
            weakSelf.assignee = users[(NSUInteger)index];
            [weakSelf.tableView reloadData];
        });
    } else if (field == 2) {
        NSArray<MaintenanceType *> *types = [MaintenanceType lb_allInContext:_phone.store.context];
        LBPick(self, @"Type", [types valueForKey:@"name"], _type ? (NSInteger)[types indexOfObject:_type] : -1, ^(NSInteger index) {
            weakSelf.type = types[(NSUInteger)index];
            [weakSelf.tableView reloadData];
        });
    } else if (field == 3) {
        LBPick(self, @"State", @[ LBWorkPlanned, LBWorkCancelled ], _planned ? 0 : 1, ^(NSInteger index) {
            weakSelf.planned = index == 0;
            [weakSelf.tableView reloadData];
        });
    }
}

- (BOOL)submitWithProblems:(NSArray<NSString *> **)problems waiting:(BOOL *)waiting {
    LBLocalStore *store = _phone.store;
    _order.plannedDate = _plannedDay;
    _order.assignee = _assignee;
    _order.maintenanceType = _type;
    _order.workState = _planned ? LBWorkPlanned : LBWorkCancelled;
    _order.note = _note.length ? _note : nil;
    NSError *error = nil;
    BOOL saved = [store save:&error];
    if (!saved) [store.context rollback];
    if (saved && ![LBWorkOrderSteps submitStep:_order.lb_planFormName ofOrder:_order store:store waiting:waiting error:&error])
        saved = NO;
    NSArray *rest = [_rows showRefusal:saved ? nil : error in:self.isViewLoaded ? self.tableView : nil section:0];
    if (problems) *problems = rest;
    return saved;
}

- (void)submit:(id)sender {
    [self.view endEditing:YES];
    NSArray *problems = nil;
    BOOL waiting = NO;
    if (![self submitWithProblems:&problems waiting:&waiting]) {
        if (problems.count) LBTell(self, @"Not Planned", problems);
        return;
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Do the work

@implementation LBDoWorkOrderViewController {
    Service *_order;
    LBPhone *_phone;
    /* Its fields, and its tasks': each task's and its cost. */
    LBFormRows *_rows, *_taskRows;
}

- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _order = order;
        _phone = phone;
        _doneAt = [NSDate date];
        _reading = order.mileageQuantity ? order.mileageQuantity.stringValue : @"";
        NSMutableArray *tasks = [NSMutableArray array], *costs = [NSMutableArray array];
        for (ServiceItem *item in order.serviceItems) {
            if (item.isDeleted) continue;
            [tasks addObject:item.task ?: @""];
            [costs addObject:item.costAmount ? item.costAmount.stringValue : @""];
        }
        if (!tasks.count) {
            [tasks addObject:order.title ?: @""];
            [costs addObject:@""];
        }
        _tasks = tasks;
        _costs = costs;
        _done = YES;
        _note = order.note ?: @"";
        _rows = [[LBFormRows alloc] initWithForm:order.lb_doFormName];
        _rows.saving = order;
        [_rows addField:@"timestamp" title:@"Done at"];
        if (!order.workPlace)
            [_rows addField:@"mileageQuantity" title:order.vehicle.meterUnit ? [NSString stringWithFormat:@"Reading (%@)", [self unitText]] : @"Reading"];
        [_rows addField:@"workState" title:@"State"];
        [_rows addField:@"note" title:@"Note"];
        [self listTasks];
        self.title = @"Do the Work";
    }
    return self;
}

- (LBFormRows *)formRows {
    return _rows;
}

- (void)listTasks {
    _taskRows = [[LBFormRows alloc] initWithForm:_order.lb_doFormName];
    _taskRows.saving = _order;
    for (NSUInteger i = 0; i < _tasks.count; i++) {
        [_taskRows addField:@"serviceItems.task" title:@""];
        [_taskRows addField:@"serviceItems.costAmount" title:@"Cost"];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Submit" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(submit:)];
}

- (NSString *)unitText {
    DistanceUnit *unit = _order.vehicle.meterUnit;
    return unit.lbTitle ?: @"";
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"Tasks Done" : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? _rows.count : _taskRows.count + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LBFormRows *rows = indexPath.section == 0 ? _rows : _taskRows;
    if (indexPath.row >= rows.count) return LBActionCell(@"Add a Task", YES);
    BOOL note = NO;
    NSUInteger field = [rows fieldAt:indexPath.row note:&note];
    if (note) return [rows noteCellAt:indexPath.row];
    NSString *element = rows.elements[field];
    UITableViewCell *cell;
    if ([element isEqualToString:@"timestamp"]) {
        cell = LBDateCell(@"", _doneAt, UIDatePickerModeDateAndTime, self, @selector(momentPicked:));
    } else if ([element isEqualToString:@"mileageQuantity"]) {
        cell = LBFieldCell(@"Reading", _reading, @"", UIKeyboardTypeDecimalPad, 1, self);
    } else if ([element isEqualToString:@"workState"]) {
        cell = LBOpeningCell(LBValueCell(@"", _done ? LBWorkDone : LBWorkCancelled));
    } else if ([element isEqualToString:@"note"]) {
        cell = LBFieldCell(@"Note", _note, @"", UIKeyboardTypeDefault, 3, self);
    } else if ([element isEqualToString:@"serviceItems.task"]) {
        cell = LBFieldCell(@"", _tasks[field / 2], @"Task", UIKeyboardTypeDefault, 100 + (NSInteger)(field / 2), self);
    } else {
        cell = LBFieldCell(@"Cost", _costs[field / 2], _order.currency ?: @"", UIKeyboardTypeDecimalPad, 200 + (NSInteger)(field / 2), self);
    }
    [rows styleTitleOf:cell field:field];
    return cell;
}

- (void)momentPicked:(UIDatePicker *)picker {
    _doneAt = picker.date;
}

- (void)fieldChanged:(UITextField *)field {
    NSString *text = field.text ?: @"";
    if (field.tag == 1) _reading = text;
    else if (field.tag == 3) _note = text;
    else if (field.tag >= 200) {
        NSMutableArray *costs = [_costs mutableCopy];
        costs[(NSUInteger)field.tag - 200] = text;
        _costs = costs;
    } else if (field.tag >= 100) {
        NSMutableArray *tasks = [_tasks mutableCopy];
        tasks[(NSUInteger)field.tag - 100] = text;
        _tasks = tasks;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak LBDoWorkOrderViewController *weakSelf = self;
    BOOL note = NO;
    NSUInteger field = indexPath.section == 0 ? [_rows fieldAt:indexPath.row note:&note] : 0;
    if (indexPath.section == 0 && !note && [_rows.elements[field] isEqualToString:@"workState"]) {
        LBPick(self, @"State", @[ LBWorkDone, LBWorkCancelled ], _done ? 0 : 1, ^(NSInteger index) {
            weakSelf.done = index == 0;
            [weakSelf.tableView reloadData];
        });
    } else if (indexPath.section == 1 && indexPath.row >= _taskRows.count) {
        self.tasks = [_tasks arrayByAddingObject:@""];
        self.costs = [_costs arrayByAddingObject:@""];
        [self listTasks];
        [tableView reloadData];
    }
}

- (BOOL)submitWithProblems:(NSArray<NSString *> **)problems waiting:(BOOL *)waiting {
    LBLocalStore *store = _phone.store;
    NSManagedObjectContext *context = store.context;
    NSDecimalNumber *reading = _order.workPlace ? nil : LBNumberOf(_reading);
    if (!_order.workPlace && _reading.length && !reading) {
        [_rows showIssues:@{ @"mileageQuantity": @[ [NSString stringWithFormat:@"“%@” is not a reading.", _reading] ] }
                       in:self.isViewLoaded ? self.tableView : nil section:0];
        if (problems) *problems = @[];
        return NO;
    }
    _order.timestamp = _doneAt;
    _order.timeZone = [NSTimeZone localTimeZone].name;
    _order.mileageQuantity = reading;
    _order.mileageDistanceUnit = reading ? _order.vehicle.meterUnit : nil;
    _order.driver = store.user;
    _order.workState = _done ? LBWorkDone : LBWorkCancelled;
    _order.note = _note.length ? _note : nil;
    /* Its items as listed: those there kept in order, the rest made. */
    NSMutableArray<ServiceItem *> *items = [NSMutableArray array];
    for (ServiceItem *item in _order.serviceItems) {
        if (!item.isDeleted) [items addObject:item];
    }
    for (NSUInteger i = 0; i < _tasks.count; i++) {
        NSString *task = [_tasks[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        ServiceItem *item = i < items.count ? items[i] : nil;
        if (!task.length) {
            if (item) [context deleteObject:item];
            continue;
        }
        NSDecimalNumber *cost = LBNumberOf(_costs[i]);
        if (!item) {
            [_order lb_addTask:task cost:cost];
            continue;
        }
        item.task = task;
        item.costAmount = cost;
        item.costCurrency = cost ? _order.currency : nil;
    }
    for (NSUInteger i = _tasks.count; i < items.count; i++) [context deleteObject:items[i]];
    NSError *error = nil;
    BOOL saved = [store save:&error];
    if (!saved) [context rollback];
    if (saved && ![LBWorkOrderSteps submitStep:_order.lb_doFormName ofOrder:_order store:store waiting:waiting error:&error])
        saved = NO;
    NSArray *rest = [_rows showRefusal:saved ? nil : error in:self.isViewLoaded ? self.tableView : nil section:0];
    if (problems) *problems = rest;
    return saved;
}

- (void)submit:(id)sender {
    [self.view endEditing:YES];
    NSArray *problems = nil;
    BOOL waiting = NO;
    if (![self submitWithProblems:&problems waiting:&waiting]) {
        if (problems.count) LBTell(self, @"Not Done", problems);
        return;
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Calendar

@implementation LBMaintenanceCalendarViewController {
    LBPhone *_phone;
    UIButton *_back, *_forward;
    UILabel *_monthLabel;
    NSArray<NSDate *> *_days;
    NSDictionary<NSDate *, NSArray<LBCalendarEntry *> *> *_byDay;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _entries = @[];
        _days = @[];
        _byDay = @{};
        _month = [self firstOfMonth:[NSDate date]];
        for (NSNotificationName name in @[ LBLocalStoreDidChangeNotification, LBPhoneAssetsChosenNotification ]) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:name object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSDate *)firstOfMonth:(NSDate *)date {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *parts = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth fromDate:date];
    parts.day = 1;
    return [calendar dateFromComponents:parts];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.title = @"Calendar";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Today" style:UIBarButtonItemStylePlain target:self
                                                                             action:@selector(today:)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:LBAssetsTitle(_phone) style:UIBarButtonItemStylePlain
                                                                            target:self action:@selector(chooseAssets:)];
    /* The month, between the one before and the one after. */
    _back = [UIButton buttonWithType:UIButtonTypeSystem];
    [_back setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    _back.accessibilityLabel = @"Previous Month";
    [_back addTarget:self action:@selector(previous:) forControlEvents:UIControlEventTouchUpInside];
    _forward = [UIButton buttonWithType:UIButtonTypeSystem];
    [_forward setImage:[UIImage systemImageNamed:@"chevron.right"] forState:UIControlStateNormal];
    _forward.accessibilityLabel = @"Next Month";
    [_forward addTarget:self action:@selector(next:) forControlEvents:UIControlEventTouchUpInside];
    _monthLabel = [[UILabel alloc] init];
    _monthLabel.textAlignment = NSTextAlignmentCenter;
    _monthLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _monthLabel.adjustsFontSizeToFitWidth = YES;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 44)];
    for (UIView *view in @[ _back, _monthLabel, _forward ]) [header addSubview:view];
    self.tableView.tableHeaderView = header;
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    LBLayOutHeader(self.tableView, _monthLabel, _back, _forward);
}

- (void)changed:(NSNotification *)note {
    if (note.object != _phone && note.object != _phone.store) return;
    [self reload];
}

- (void)chooseAssets:(id)sender {
    LBPresentAssetPicker(self, _phone);
}

- (void)setMonth:(NSDate *)month {
    _month = [self firstOfMonth:month];
    [self reload];
}

- (IBAction)previous:(id)sender {
    self.month = [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitMonth value:-1 toDate:_month options:0];
}

- (IBAction)next:(id)sender {
    self.month = [[NSCalendar currentCalendar] dateByAddingUnit:NSCalendarUnitMonth value:1 toDate:_month options:0];
}

- (IBAction)today:(id)sender {
    self.month = [NSDate date];
}

- (void)reload {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitMonth value:1 toDate:_month options:0];
    /* The model's days of the month: UTC days. */
    NSDate *from = LBLocalDay(_month), *to = LBLocalDay(end);
    /* With every asset shown, the work at the user's places too. */
    NSArray<Service *> *placeWork = _phone.chosenAssets ? @[]
        : [LBMaintenance workOrdersAtPlaces:[LBPlaceLists placesOfUser:_phone.store.user inContext:_phone.store.context]
                                  inContext:_phone.store.context filter:LBWorkOrdersOpen];
    _entries = [LBCalendar entriesOfVehicles:[_phone shownAssets] placeWork:placeWork from:from to:to asOf:[NSDate date]];
    NSMutableArray<NSDate *> *days = [NSMutableArray array];
    NSMutableDictionary<NSDate *, NSMutableArray<LBCalendarEntry *> *> *byDay = [NSMutableDictionary dictionary];
    for (LBCalendarEntry *entry in _entries) {
        if (!byDay[entry.day]) {
            byDay[entry.day] = [NSMutableArray array];
            [days addObject:entry.day];
        }
        [byDay[entry.day] addObject:entry];
    }
    _days = days;
    _byDay = byDay;
    NSDateFormatter *title = [[NSDateFormatter alloc] init];
    [title setLocalizedDateFormatFromTemplate:@"MMMMyyyy"];
    _monthLabel.text = [title stringFromDate:_month];
    self.navigationItem.leftBarButtonItem.title = LBAssetsTitle(_phone);
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (LBCalendarEntry *entry in _entries) {
        [rows addObject:[NSString stringWithFormat:@"%@ %@: %@ (%@)", entry.dayText, entry.vehicleTitle, entry.title, entry.kindText]];
    }
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MAX((NSInteger)_days.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!_days.count) return nil;
    NSDateFormatter *day = [[NSDateFormatter alloc] init];
    day.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    [day setLocalizedDateFormatFromTemplate:@"EEEEdMMMM"];
    return [day stringFromDate:_days[(NSUInteger)section]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _days.count ? nil : @"Nothing this month.";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _days.count ? (NSInteger)_byDay[_days[(NSUInteger)section]].count : 0;
}

- (UIColor *)colorOf:(LBCalendarEntry *)entry {
    switch (entry.kind) {
    case LBCalendarDone: return [UIColor systemGreenColor];
    case LBCalendarCancelled: return [UIColor systemGrayColor];
    case LBCalendarOpen: return [UIColor systemBlueColor];
    case LBCalendarOverdue: return [UIColor systemRedColor];
    case LBCalendarPlanned: return [UIColor systemTealColor];
    case LBCalendarWorkOrder: return [UIColor systemOrangeColor];
    case LBCalendarRecord: return [UIColor labelColor];
    }
    return [UIColor labelColor];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"entry"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"entry"];
    LBCalendarEntry *entry = _byDay[_days[(NSUInteger)indexPath.section]][(NSUInteger)indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@: %@", entry.vehicleTitle, entry.title];
    cell.textLabel.font = entry.estimated ? [UIFont italicSystemFontOfSize:[UIFont labelFontSize]] : [UIFont systemFontOfSize:[UIFont labelFontSize]];
    NSString *detail = entry.detail.length ? [NSString stringWithFormat:@"%@ · %@", entry.kindText, entry.detail] : entry.kindText;
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [self colorOf:entry];
    BOOL opens = [entry.object isKindOfClass:[Service class]] && ((Service *)entry.object).lb_isOpenWorkOrder;
    cell.accessoryType = opens ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle = opens ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}

/* A work order's entry: its page. */
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    LBCalendarEntry *entry = _byDay[_days[(NSUInteger)indexPath.section]][(NSUInteger)indexPath.row];
    if ([entry.object isKindOfClass:[Job class]]) {
        [self.navigationController pushViewController:[[LBJobViewController alloc] initWithJob:entry.object phone:_phone] animated:YES];
        return;
    }
    if (![entry.object isKindOfClass:[Service class]] || !((Service *)entry.object).lb_isOpenWorkOrder) return;
    [self.navigationController pushViewController:[[LBWorkOrderViewController alloc] initWithOrder:entry.object phone:_phone] animated:YES];
}

@end
