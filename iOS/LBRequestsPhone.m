#import "LBRequestsPhone.h"
#import "LBWorkOrdersPhone.h"
#import "LBFormRows.h"
#import "LBWorkRequests.h"
#import "LBWorkOrderSteps.h"
#import "LBMaintenance.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "Asset+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"

void LBPresentNewRequest(UIViewController *over, LBPhone *phone, Asset *asset, void (^asked)(WorkRequest *)) {
    LBNewRequestViewController *form = [[LBNewRequestViewController alloc] initWithPhone:phone asset:asset];
    form.asked = asked;
    [over presentViewController:[[UINavigationController alloc] initWithRootViewController:form] animated:YES completion:nil];
}

#pragma mark - Requests

@implementation LBRequestsViewController {
    LBPhone *_phone;
    UISegmentedControl *_filters;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _requests = @[];
        self.title = @"Requests";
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
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self
                                                                                           action:@selector(newRequest:)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = @"New Request";
    _filters = [[UISegmentedControl alloc] initWithItems:@[ @"Open", @"Answered", @"All" ]];
    _filters.selectedSegmentIndex = _filter;
    [_filters addTarget:self action:@selector(filterChosen:) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = _filters;
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)changed:(NSNotification *)note {
    if (note.object == _phone || note.object == _phone.store) [self reload];
}

- (void)filterChosen:(UISegmentedControl *)control {
    self.filter = control.selectedSegmentIndex;
}

- (void)setFilter:(NSInteger)filter {
    _filter = filter;
    _filters.selectedSegmentIndex = filter;
    [self reload];
}

- (void)reload {
    _requests = [WorkRequest lb_ofAssets:[_phone shownAssets] filter:(LBRequestFilter)_filter];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSString *)detailOf:(WorkRequest *)request {
    return [@[ request.lbAssetText, request.lbPriorityText, request.lbStateText ] componentsJoinedByString:@" · "];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (WorkRequest *request in _requests) [rows addObject:[NSString stringWithFormat:@"%@ — %@", request.lbTitle, [self detailOf:request]]];
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_requests.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _requests.count ? nil : _filter == LBRequestsOpen ? @"No work asked for: + asks for some." : @"None.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"request"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"request"];
    WorkRequest *request = _requests[(NSUInteger)indexPath.row];
    cell.textLabel.text = request.lbTitle;
    cell.detailTextLabel.text = [self detailOf:request];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self showRequest:_requests[(NSUInteger)indexPath.row]];
}

- (UIViewController *)showRequest:(WorkRequest *)request {
    LBRequestViewController *page = [[LBRequestViewController alloc] initWithRequest:request phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (IBAction)newRequest:(id)sender {
    NSArray<Vehicle *> *shown = [_phone shownAssets];
    if (!shown.count) return LBTell(self, @"No Asset", @[ @"Add an asset first, or have one shared with you: the Asset tab." ]);
    LBPresentNewRequest(self, _phone, shown.count == 1 ? shown.firstObject : _phone.vehicle, nil);
}

@end

#pragma mark - A request

@implementation LBRequestViewController {
    LBPhone *_phone;
}

- (instancetype)initWithRequest:(WorkRequest *)request phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _request = request;
        _phone = phone;
        self.title = request.lbTitle;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:LBLocalStoreDidChangeNotification object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self changed:nil];
}

- (void)changed:(NSNotification *)note {
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSArray<NSString *> *> *)facts {
    NSMutableArray *facts = [NSMutableArray arrayWithObjects:@[ @"Asset", _request.lbAssetText ], @[ @"Priority", _request.lbPriorityText ],
                                                             @[ @"State", _request.lbStateText ], @[ @"Asked", _request.lbAskedText ],
                                                             @[ @"By", _request.lbAskedByText ], @[ @"From", _request.lbOriginText ], nil];
    if (_request.lbNoteText.length) [facts addObject:@[ @"Note", _request.lbNoteText ]];
    return facts;
}

/* What it offers now: each action's title and selector. */
- (NSArray<NSArray<NSString *> *> *)actions {
    if (_request.service) return @[ @[ @"Show Work Order", NSStringFromSelector(@selector(showOrder:)) ] ];
    if (![_request lb_isDecidedBy:_phone.store.user]) return @[];
    if (!_request.lb_isOpen) return @[ @[ @"Ask Again", NSStringFromSelector(@selector(askAgain:)) ] ];
    return @[ @[ @"Make Work Order…", NSStringFromSelector(@selector(makeWorkOrder:)) ], @[ @"Turn Down", NSStringFromSelector(@selector(turnDown:)) ] ];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray<NSString *> *fact in [self facts]) [rows addObject:[NSString stringWithFormat:@"%@: %@", fact[0], fact[1]]];
    for (NSArray<NSString *> *action in [self actions]) [rows addObject:action[0]];
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)(section == 0 ? [self facts].count : [self actions].count);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 1 && ![self actions].count ? @"Its asset's owner decides on it." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *row = (indexPath.section == 0 ? [self facts] : [self actions])[(NSUInteger)indexPath.row];
    return indexPath.section == 0 ? LBValueCell(row[0], row[1]) : LBActionCell(row[0], YES);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    SEL action = NSSelectorFromString([self actions][(NSUInteger)indexPath.row][1]);
    [[UIApplication sharedApplication] sendAction:action to:self from:self forEvent:nil];
}

- (UIViewController *)showOrder:(id)sender {
    LBWorkOrderViewController *page = [[LBWorkOrderViewController alloc] initWithOrder:_request.service phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (UIViewController *)makeWorkOrder:(id)sender {
    NSError *error = nil;
    if (![LBWorkOrderSteps raiseWorkOrderOfRequest:_request store:_phone.store error:&error]) {
        LBTell(self, @"Not Made", LBSentences(error));
        return nil;
    }
    return LBShowPlanOf(_request.service, self, _phone);
}

- (void)decide:(BOOL (^)(NSError **error))decision {
    NSError *error = nil;
    if (!decision(&error) || ![_phone.store save:&error]) {
        [_phone.store.context rollback];
        LBTell(self, @"Not Saved", LBSentences(error));
    }
    [self changed:nil];
}

- (void)turnDown:(id)sender {
    [self decide:^BOOL(NSError **error) { return [self->_request lb_turnDown:error]; }];
}

- (void)askAgain:(id)sender {
    [self decide:^BOOL(NSError **error) { return [self->_request lb_askAgain:error]; }];
}

@end

#pragma mark - New Request

@implementation LBNewRequestViewController {
    LBPhone *_phone;
    LBFormRows *_rows;
}

- (instancetype)initWithPhone:(LBPhone *)phone asset:(Asset *)asset {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _asset = asset;
        _what = @"";
        _note = @"";
        _priority = @"Normal";
        _rows = [[LBFormRows alloc] initWithForm:@"RequestWork"];
        [_rows addField:@"vehicle" title:@"Asset"];
        [_rows addField:@"title" title:@"What"];
        [_rows addField:@"priority" title:@"Priority"];
        [_rows addField:@"note" title:@"Note"];
        self.title = @"New Request";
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
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Ask" style:UIBarButtonItemStyleDone target:self
                                                                             action:@selector(ask:)];
}

- (void)cancel:(id)sender {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Its owner makes a work order of it, or turns it down.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return [_rows noteCellAt:indexPath.row];
    UITableViewCell *cell = field == 0 ? LBOpeningCell(LBValueCell(@"", _asset.lbTitle))
                          : field == 1 ? LBFieldCell(@"What", _what, @"What is wrong, or wanted", UIKeyboardTypeDefault, 1, self)
                          : field == 2 ? LBOpeningCell(LBValueCell(@"", _priority))
                                       : LBFieldCell(@"Note", _note, @"", UIKeyboardTypeDefault, 2, self);
    [_rows styleTitleOf:cell field:field];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak LBNewRequestViewController *weakSelf = self;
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
        NSArray<NSString *> *priorities = [WorkRequest lb_priorities];
        LBPick(self, @"Priority", priorities, (NSInteger)[priorities indexOfObject:_priority], ^(NSInteger index) {
            weakSelf.priority = priorities[(NSUInteger)index];
            [weakSelf.tableView reloadData];
        });
    }
}

- (void)fieldChanged:(UITextField *)field {
    if (field.tag == 1) _what = field.text ?: @"";
    else _note = field.text ?: @"";
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (WorkRequest *)ask:(id)sender {
    return [self askWithProblems:NULL];
}

- (WorkRequest *)askWithProblems:(NSArray<NSString *> **)problems {
    [self.view endEditing:YES];
    LBLocalStore *store = _phone.store;
    WorkRequest *request = [WorkRequest lb_newOfAsset:_asset by:store.user inContext:store.context];
    request.title = _what;
    request.priority = _priority;
    request.note = _note.length ? _note : nil;
    NSError *error = nil;
    BOOL saved = [LBWorkOrderSteps saveRequest:request store:store error:&error];
    NSArray<NSString *> *rest = [_rows showRefusal:saved ? nil : error in:self.tableView section:0];
    if (!saved) {
        if (problems) *problems = LBSentences(error);
        if (rest.count) LBTell(self, @"Not Asked", rest);
        return nil;
    }
    if (_asked) _asked(request);
    [self dismissViewControllerAnimated:YES completion:nil];
    return request;
}

@end
