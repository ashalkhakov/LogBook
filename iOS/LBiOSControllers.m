#import "LBRequestsPhone.h"
#import "LBAssetDetails.h"
#import "LBFormRows.h"
#import "LBiOSControllers.h"
#import "LBLabelsPhone.h"
#import "LBPlaceLists.h"
#import "LBAreasPhone.h"
#import "LBWorkOrdersPhone.h"
#import "LBTasks.h"
#import "LBSyncStatus.h"
#import <objc/runtime.h>
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "LBSignIn.h"
#import "LBVehicleSummary.h"
#import "Event+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "VehicleDriver+CoreDataClass.h"
#import "Rescheduling+CoreDataClass.h"
#import "LBAssets.h"
#import <ORMRuntime/ORMForm.h>

NSString * const LBServerDefaultsKey = @"LBServer";
NSString * const LBEmailDefaultsKey = @"LBEmail";
NSString * const LBVehicleDefaultsKey = @"LBVehicle";

NSNotificationName const LBPhoneVehicleDidChangeNotification = @"LBPhoneVehicleDidChangeNotification";
NSNotificationName const LBPhoneAssetsChosenNotification = @"LBPhoneAssetsChosenNotification";

void LBTell(UIViewController *controller, NSString *title, NSArray<NSString *> *lines) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:[lines componentsJoinedByString:@"\n\n"]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [controller presentViewController:alert animated:YES completion:nil];
}

/* A form in a navigation controller of its own, over the controller. */
static void LBPresentForm(UIViewController *over, LBRecordFormViewController *form) {
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:form];
    [over presentViewController:navigation animated:YES completion:nil];
}

#pragma mark - The phone

@implementation LBPhone
@synthesize vehicle = _vehicle;

- (instancetype)init {
    [self doesNotRecognizeSelector:_cmd];
    return nil;
}

- (instancetype)initWithStore:(LBLocalStore *)store {
    if ((self = [super init])) _store = store;
    return self;
}

static NSComparisonResult LBByName(Vehicle *a, Vehicle *b, void *unused) {
    return [a.lbTitle localizedCaseInsensitiveCompare:b.lbTitle];
}

- (NSArray<Vehicle *> *)vehicles {
    User *user = _store.user;
    NSMutableSet *vehicles = [NSMutableSet set];
    for (Vehicle *vehicle in user.ownedVehicles) {
        if (!vehicle.isDeleted) [vehicles addObject:vehicle];
    }
    for (VehicleDriver *sharing in user.vehicleDrivers) {
        if (sharing.vehicle && !sharing.isDeleted && !sharing.vehicle.isDeleted) [vehicles addObject:sharing.vehicle];
    }
    /* And those in the user's areas, which their crew works on. */
    for (Asset *asset in [LBPlaceLists assetsOfUser:user inContext:_store.context]) {
        if ([asset isKindOfClass:[Vehicle class]] && !asset.isDeleted) [vehicles addObject:asset];
    }
    return [vehicles.allObjects sortedArrayUsingFunction:LBByName context:NULL];
}

- (void)setChosenAssets:(NSArray<Vehicle *> *)chosenAssets {
    _chosenAssets = chosenAssets.count ? [chosenAssets copy] : nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:LBPhoneAssetsChosenNotification object:self];
}

- (NSArray<Vehicle *> *)shownAssets {
    return LBChosenAmong([self vehicles], _chosenAssets);
}

- (Vehicle *)vehicle {
    if (_vehicle && !_vehicle.isDeleted && _vehicle.managedObjectContext) return _vehicle;
    return _vehicle = LBKeptAmong([self vehicles], LBVehicleDefaultsKey);
}

- (void)setVehicle:(Vehicle *)vehicle {
    _vehicle = vehicle;
    if (vehicle.id) [[NSUserDefaults standardUserDefaults] setObject:vehicle.id.UUIDString forKey:LBVehicleDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:LBPhoneVehicleDidChangeNotification object:self];
}

- (BOOL)ownsVehicle {
    return self.vehicle && self.vehicle.owner == _store.user;
}

@end

#pragma mark - Signing in

@implementation LBSignInViewController {
    ODataSignIn *_signIn;
    NSURL *_page;
    NSString *_code;
    BOOL _waiting;
}

- (instancetype)init {
    return [self initWithStyle:UITableViewStyleInsetGrouped];
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        _serverText = [defaults stringForKey:LBServerDefaultsKey] ?: [[NSBundle mainBundle] objectForInfoDictionaryKey:@"LBDefaultServer"] ?: @"";
        _emailText = [defaults stringForKey:LBEmailDefaultsKey] ?: @"";
        _status = @"Your logbook server's address, as whoever runs it gave it to you.";
        self.title = @"Logbook";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Connect" style:UIBarButtonItemStyleDone
                                                                              target:self action:@selector(connect:)];
}

- (void)say:(NSString *)status waiting:(BOOL)waiting {
    _status = [status copy];
    _waiting = waiting;
    self.navigationItem.rightBarButtonItem.enabled = !waiting;
    if ([self isViewLoaded]) [self.tableView reloadData];
}

- (IBAction)connect:(id)sender {
    [self.view endEditing:YES];
    NSURL *root = LBServiceRootOf(_serverText);
    if (!root) {
        [self say:@"That is not a server's address." waiting:NO];
        return;
    }
    _code = nil;
    _page = nil;
    [self say:[NSString stringWithFormat:@"Asking %@ how to sign in…", root.host] waiting:YES];
    [_signIn cancel];
    _signIn = LBSignInTo(root);
    _signIn.delegate = self;
    [_signIn learn];
}

- (void)signInDidLearn:(ODataSignIn *)signIn {
    if (signIn.kind == ODataSignInOpenID && !signIn.isSignedIn) {
        [self say:@"Asking for a code to sign in with…" waiting:YES];
        [signIn begin];
        return;
    }
    if (signIn.kind != ODataSignInOpenID && !signIn.isSignedIn) {
        /* A server that asks for no one, for trying it out: who you are
           is the email you give. */
        NSString *email = [_emailText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (signIn.kind == ODataSignInNone && ![email containsString:@"@"]) {
            [self say:@"This server asks for no sign-in: give your email, which is who you are in the logbook." waiting:NO];
            return;
        }
    }
    [self connected];
}

- (void)signIn:(ODataSignIn *)signIn showCode:(NSString *)code page:(NSURL *)page completePage:(NSURL *)completePage {
    _code = code;
    _page = completePage ?: page;
    [self say:[NSString stringWithFormat:@"Open %@ in a browser, on any device, and enter the code. "
                                         @"The logbook opens once you have signed in.", page.absoluteString]
      waiting:YES];
}

- (void)signInDidFinish:(ODataSignIn *)signIn {
    [self connected];
}

- (void)signIn:(ODataSignIn *)signIn didFail:(NSError *)error {
    [self say:error.localizedDescription ?: @"Not signed in." waiting:NO];
}

- (void)connected {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:_signIn.serviceRoot.absoluteString forKey:LBServerDefaultsKey];
    NSString *email = [_emailText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].lowercaseString;
    if (email.length) [defaults setObject:email forKey:LBEmailDefaultsKey];
    [self say:@"Signed in." waiting:NO];
    [_delegate signInViewController:self didConnect:_signIn email:email.length ? email : nil];
}

- (void)openPage:(id)sender {
    if (_page) [[UIApplication sharedApplication] openURL:_page options:@{} completionHandler:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _code ? 3 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 0 ? _status : nil;
}

- (void)fieldChanged:(UITextField *)field {
    if (field.tag == 0) _serverText = field.text ?: @"";
    else _emailText = field.text ?: @"";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (indexPath.section == 0) {
        UITextField *field = [[UITextField alloc] init];
        field.translatesAutoresizingMaskIntoConstraints = NO;
        field.tag = indexPath.row;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.keyboardType = indexPath.row == 0 ? UIKeyboardTypeURL : UIKeyboardTypeEmailAddress;
        field.placeholder = indexPath.row == 0 ? @"logbook.example.com" : @"Your email (a server with no sign-in)";
        field.text = indexPath.row == 0 ? _serverText : _emailText;
        field.enabled = !_waiting;
        field.delegate = self;
        [field addTarget:self action:@selector(fieldChanged:) forControlEvents:UIControlEventEditingChanged];
        [cell.contentView addSubview:field];
        [NSLayoutConstraint activateConstraints:@[
            [field.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
            [field.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
            [field.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:11],
            [field.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-11] ]];
    } else if (indexPath.section == 1 && _code) {
        cell.textLabel.text = _code;
        cell.textLabel.font = [UIFont monospacedSystemFontOfSize:28 weight:UIFontWeightSemibold];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    } else {
        cell.textLabel.text = _code ? @"Open the Page" : @"Connect";
        cell.textLabel.textColor = self.view.tintColor;
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == tableView.numberOfSections - 1) {
        if (_code) [self openPage:nil];
        else [self connect:nil];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

@end

#pragma mark - Sync status and conflicts, on every tab

/* What each list says of the sync (LBSyncStatus.h). */
@interface UIViewController (LBStatus)
- (void)lb_showStatusOf:(LBPhone *)phone;
@end

@implementation UIViewController (LBStatus)

- (void)lb_showStatusOf:(LBPhone *)phone {
    [self lb_showSyncStatus:phone.store];
}

@end

static char LBSyncedStoreKey;

@implementation UIViewController (LBSyncStatus)

- (void)lb_showSyncStatus:(LBLocalStore *)store {
    if (!store) return;
    objc_setAssociatedObject(self, &LBSyncedStoreKey, store, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UITableViewController *list = [self isKindOfClass:[UITableViewController class]] ? (UITableViewController *)self : nil;
    if (list && !list.refreshControl) {
        list.refreshControl = [[UIRefreshControl alloc] init];
        [list.refreshControl addTarget:self action:@selector(lb_pullToSync:) forControlEvents:UIControlEventValueChanged];
    }
    NSString *status = store.status;
    list.refreshControl.attributedTitle = status.length ? [[NSAttributedString alloc] initWithString:status] : nil;
    BOOL failed = store.lastSyncError && !store.isSyncing;
    self.navigationItem.prompt = failed ? @"Not synced. Pull down to try again." : nil;
}

- (void)lb_pullToSync:(UIRefreshControl *)control {
    [(LBLocalStore *)objc_getAssociatedObject(self, &LBSyncedStoreKey) sync];
    [control endRefreshing];
}

@end

#pragma mark - The tabs and the +

@implementation LBMainViewController {
    BOOL _submittingWaiting;
    BOOL _openedOnAreas;
}

+ (NSArray<NSString *> *)loggedKinds {
    return @[ @"FillUp", @"Service", @"Expense", @"Trip", @"MeterReading", @"Inspection", @"Failure", @"Downtime" ];
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _phone = phone;
        UINavigationController *timeline = [[UINavigationController alloc] initWithRootViewController:[[LBTimelineViewController alloc] initWithPhone:phone]];
        timeline.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Timeline" image:[UIImage systemImageNamed:@"list.bullet.rectangle"] tag:0];
        UINavigationController *reminders = [[UINavigationController alloc] initWithRootViewController:[[LBRemindersViewController alloc] initWithPhone:phone]];
        reminders.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Reminders" image:[UIImage systemImageNamed:@"bell"] tag:1];
        UINavigationController *vehicle = [[UINavigationController alloc] initWithRootViewController:[[LBVehicleViewController alloc] initWithPhone:phone]];
        vehicle.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Asset" image:[UIImage systemImageNamed:@"wrench.and.screwdriver"] tag:2];
        UINavigationController *orders = [[UINavigationController alloc] initWithRootViewController:[[LBWorkOrdersViewController alloc] initWithPhone:phone]];
        orders.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Work Orders" image:[UIImage systemImageNamed:@"hammer"] tag:3];
        UINavigationController *calendar =
            [[UINavigationController alloc] initWithRootViewController:[[LBMaintenanceCalendarViewController alloc] initWithPhone:phone]];
        calendar.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Calendar" image:[UIImage systemImageNamed:@"calendar"] tag:4];
        self.viewControllers = @[ timeline, reminders, vehicle, orders, calendar ];
        /* Log a record: the navigation bar's +, as iOS has Add (HIG), on
           each of the asset's tabs (Work Orders' + makes a work order). */
        for (UINavigationController *tab in @[ timeline, reminders, vehicle ]) {
            UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self
                                                                                  action:@selector(log:)];
            add.accessibilityLabel = @"Log";
            tab.viewControllers.firstObject.navigationItem.rightBarButtonItem = add;
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(synced:) name:LBLocalStoreDidSyncNotification
                                                   object:phone.store];
        [self openOnAreas];
    }
    return self;
}

- (BOOL)openOnAreas {
    if (_openedOnAreas || ![LBPlaceLists placesOfUser:_phone.store.user inContext:_phone.store.context].count) return NO;
    _openedOnAreas = YES;
    self.selectedIndex = 3;
    UINavigationController *orders = (UINavigationController *)self.viewControllers[3];
    [orders popToRootViewControllerAnimated:NO];
    [(LBWorkOrdersViewController *)orders.viewControllers.firstObject showAreas:nil];
    return YES;
}

/* A work order's step kept while offline (LBWorkOrderSteps.h): submitted
   once a sync has said it is done. */
- (void)synced:(NSNotification *)notification {
    [self openOnAreas];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(submitWaiting) object:nil];
    [self performSelector:@selector(submitWaiting) withObject:nil afterDelay:0];
}

- (void)submitWaiting {
    LBLocalStore *store = _phone.store;
    if (_submittingWaiting || !store.appState.pendingSubmissions.count || !store.serviceRoot) return;
    _submittingWaiting = YES;
    LBTasks *tasks = [[LBTasks alloc] initWithServiceRoot:store.serviceRoot signIn:store.signIn];
    [tasks submitWaitingIn:store.appState];
    _submittingWaiting = NO;
    [store statusChanged];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self changed:nil];
}

- (void)changed:(NSNotification *)notification {
    NSUInteger conflicts = [_phone.store pendingConflicts].count;
    self.viewControllers[2].tabBarItem.badgeValue = conflicts ? [NSString stringWithFormat:@"%lu", (unsigned long)conflicts] : nil;
}

- (UIViewController *)logKind:(NSString *)entityName {
    NSManagedObject *record = [LBRecordFormViewController newRecordOfKind:entityName phone:_phone];
    if (!record) {
        LBTell(self, @"No Asset", @[ @"Add an asset first, or have one shared with you: the Asset tab." ]);
        return nil;
    }
    LBRecordFormViewController *form = [[LBRecordFormViewController alloc] initWithObject:record phone:_phone];
    LBPresentForm(self, form);
    return form;
}

- (IBAction)log:(id)sender {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak LBMainViewController *weakSelf = self;
    for (NSString *kind in [LBMainViewController loggedKinds]) {
        [sheet addAction:[UIAlertAction actionWithTitle:[Record lbKindOfEntityNamed:kind] style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
                                                    [weakSelf logKind:kind];
                                                }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    if ([sender isKindOfClass:[UIBarButtonItem class]]) sheet.popoverPresentationController.barButtonItem = sender;
    else {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - Timeline

@implementation LBTimelineViewController {
    LBPhone *_phone;
    NSArray<LBMonth *> *_months;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        self.title = @"Timeline";
        for (NSNotificationName name in @[ LBLocalStoreDidChangeNotification, LBPhoneVehicleDidChangeNotification ]) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:name object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)pull:(id)sender {
    [_phone.store sync];
    [self.refreshControl endRefreshing];
}

- (void)reload {
    Vehicle *vehicle = _phone.vehicle;
    self.navigationItem.title = vehicle ? vehicle.lbTitle : @"Timeline";
    _months = vehicle ? [[[LBVehicleSummary alloc] initWithVehicle:vehicle] months] : @[];
    [self lb_showStatusOf:_phone];
    if ([self isViewLoaded]) [self.tableView reloadData];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (LBMonth *month in _months) {
        NSMutableArray *kinds = [NSMutableArray array];
        for (Record *record in month.records) [kinds addObject:record.lbKind];
        [rows addObject:[NSString stringWithFormat:@"%@: %@", month.title, [kinds componentsJoinedByString:@", "]]];
    }
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MAX((NSInteger)_months.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _months.count ? _months[(NSUInteger)section].title : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (_months.count) return nil;
    return _phone.vehicle ? @"Nothing logged yet: the + logs a fill-up, a service, an expense…"
                          : @"No asset yet: add one, or have one shared with you, in the Asset tab.";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _months.count ? (NSInteger)_months[(NSUInteger)section].records.count : 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"record"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"record"];
    Record *record = _months[(NSUInteger)indexPath.section].records[(NSUInteger)indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@\n%@", record.lbKind, record.lbWhen ?: @""];
    cell.textLabel.numberOfLines = 2;
    cell.detailTextLabel.text = record.lbCost;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    Record *record = _months[(NSUInteger)indexPath.section].records[(NSUInteger)indexPath.row];
    [self.navigationController pushViewController:[[LBRecordFormViewController alloc] initWithObject:record phone:_phone] animated:YES];
}

@end

#pragma mark - Reminders

/* A reminder moved: the day it is now due, and why. */
@interface LBRescheduleViewController : UIViewController
@property (nonatomic, copy) void (^done)(NSDate *day, NSString *note);
@end

@implementation LBRescheduleViewController {
    UIDatePicker *_picker;
    UITextField *_note;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Move To";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    _picker = [[UIDatePicker alloc] init];
    _picker.datePickerMode = UIDatePickerModeDate;
    if (@available(iOS 14.0, *)) _picker.preferredDatePickerStyle = UIDatePickerStyleInline;
    _picker.date = [NSDate dateWithTimeIntervalSinceNow:30 * 86400];
    _note = [[UITextField alloc] init];
    _note.placeholder = @"Why (away in May…)";
    _note.borderStyle = UITextBorderStyleRoundedRect;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ _picker, _note ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.layoutMarginsGuide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.layoutMarginsGuide.trailingAnchor] ]];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self
                                                                                           action:@selector(save:)];
}

- (void)save:(id)sender {
    /* The day picked, as the model's days are: in UTC. */
    NSDateComponents *parts = [[NSCalendar currentCalendar] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                              fromDate:_picker.date];
    NSCalendar *utc = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    if (self.done) self.done([utc dateFromComponents:parts], _note.text.length ? _note.text : nil);
}

@end

@implementation LBRemindersViewController {
    LBPhone *_phone;
    LBVehicleSummary *_summary;
    NSArray<Reminder *> *_reminders;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        self.title = @"Reminders";
        for (NSNotificationName name in @[ LBLocalStoreDidChangeNotification, LBPhoneVehicleDidChangeNotification ]) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:name object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    Vehicle *vehicle = _phone.vehicle;
    _summary = vehicle ? [[LBVehicleSummary alloc] initWithVehicle:vehicle] : nil;
    _reminders = _summary ? [_summary reminders] : @[];
    [self lb_showStatusOf:_phone];
    if ([self isViewLoaded]) [self.tableView reloadData];
}

- (NSArray<Reminder *> *)shownReminders {
    return _reminders;
}

- (NSString *)statusOf:(Reminder *)reminder {
    if (reminder.lb_isOpen) return [_summary isOverdue:reminder] ? @"Overdue" : @"Open";
    return reminder.lbStatus;
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Reminder *reminder in _reminders) [rows addObject:[NSString stringWithFormat:@"%@ — %@", reminder.lbWork, [self statusOf:reminder]]];
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_reminders.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _reminders.count ? nil : @"No reminders: the owner sets up schedules on the desktop.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"reminder"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"reminder"];
    Reminder *reminder = _reminders[(NSUInteger)indexPath.row];
    NSString *status = [self statusOf:reminder];
    cell.textLabel.text = reminder.lbWork;
    cell.detailTextLabel.text = reminder.lb_isOpen ? [NSString stringWithFormat:@"%@ · due %@", status, reminder.lbDue] : status;
    cell.detailTextLabel.textColor = [status isEqualToString:@"Overdue"] ? [UIColor systemRedColor] : [UIColor secondaryLabelColor];
    cell.textLabel.textColor = reminder.lb_isOpen ? [UIColor labelColor] : [UIColor secondaryLabelColor];
    return cell;
}

- (BOOL)reschedule:(Reminder *)reminder toDate:(NSDate *)day mileage:(NSDecimalNumber *)mileage note:(NSString *)note
  ignoringWarnings:(BOOL)ignoring problems:(NSArray<NSString *> **)problems warnings:(NSArray<NSString *> **)warnings {
    LBLocalStore *store = _phone.store;
    return [self change:^BOOL(NSError **error) {
        return [reminder lb_rescheduleToDate:day mileage:mileage unit:mileage ? reminder.dueMileageDistanceUnit : nil note:note
                                          by:store.user at:LBNow() error:error];
    } ignoringWarnings:ignoring problems:problems warnings:warnings];
}

- (BOOL)cancel:(Reminder *)reminder ignoringWarnings:(BOOL)ignoring problems:(NSArray<NSString *> **)problems
      warnings:(NSArray<NSString *> **)warnings {
    LBLocalStore *store = _phone.store;
    return [self change:^BOOL(NSError **error) {
        return [reminder lb_cancelOn:nil replacementDueDate:nil mileage:nil unit:nil by:store.user at:LBNow() replacement:NULL error:error];
    } ignoringWarnings:ignoring problems:problems warnings:warnings];
}

/* The change made, then saved, as a record's form saves: what the rules
   advise against said first (warnings), nothing kept, unless ignored. */
- (BOOL)change:(BOOL (^)(NSError **error))change ignoringWarnings:(BOOL)ignoring problems:(NSArray<NSString *> **)problems
      warnings:(NSArray<NSString *> **)warnings {
    LBLocalStore *store = _phone.store;
    NSError *error = nil;
    BOOL done = change(&error);
    NSArray<NSError *> *said = done ? [store warnings] : @[];
    if (done && said.count && !ignoring) {
        [store.context rollback];
        if (warnings) *warnings = [said valueForKey:NSStringFromSelector(@selector(localizedDescription))];
        [self reload];
        return NO;
    }
    if (done) [store acceptWarnings:said];
    done = done && [store save:&error];
    if (!done) {
        [store.context rollback];
        if (problems) *problems = [LBLocalStore sentencesOfError:error];
    }
    [self reload];
    return done;
}

/* Moved or cancelled, as -change: has it; warned of first ("Before You
   Save": Go Back, Save Anyway), else refused, said over the screen. */
- (void)tryChange:(BOOL (^)(BOOL ignoring, NSArray **problems, NSArray **warnings))change notDone:(NSString *)title
             over:(UIViewController *)screen then:(void (^)(void))then {
    NSArray *problems = nil, *warnings = nil;
    if (change(NO, &problems, &warnings)) {
        if (then) then();
        return;
    }
    if (!warnings.count) {
        LBTell(screen, title, problems ?: @[]);
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Before You Save"
                                                                   message:[warnings componentsJoinedByString:@"\n\n"]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak UIViewController *weakScreen = screen;
    [alert addAction:[UIAlertAction actionWithTitle:@"Go Back" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save Anyway" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray *refused = nil;
        if (change(YES, &refused, NULL)) {
            if (then) then();
        } else if (weakScreen) {
            LBTell(weakScreen, title, refused ?: @[]);
        }
    }]];
    [screen presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    Reminder *reminder = _reminders[(NSUInteger)indexPath.row];
    if (!reminder.lb_isOpen) {
        if (reminder.event)
            [self.navigationController pushViewController:[[LBRecordFormViewController alloc] initWithObject:reminder.event phone:_phone]
                                                 animated:YES];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:reminder.lbWork
                                                                   message:[NSString stringWithFormat:@"Due %@", reminder.lbDue]
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak LBRemindersViewController *weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Move to Another Day…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf showRescheduleOf:reminder];
    }]];
    /* Cancelling is the owner's. */
    if ([_phone ownsVehicle]) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel Reminder" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            LBRemindersViewController *list = weakSelf;
            [list tryChange:^BOOL(BOOL ignoring, NSArray **problems, NSArray **warnings) {
                return [list cancel:reminder ignoringWarnings:ignoring problems:problems warnings:warnings];
            } notDone:@"Not Cancelled" over:list then:nil];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showRescheduleOf:(Reminder *)reminder {
    LBRescheduleViewController *move = [[LBRescheduleViewController alloc] init];
    __weak LBRemindersViewController *weakSelf = self;
    __weak LBRescheduleViewController *weakMove = move;
    move.done = ^(NSDate *day, NSString *note) {
        LBRemindersViewController *list = weakSelf;
        [list tryChange:^BOOL(BOOL ignoring, NSArray **problems, NSArray **warnings) {
            return [list reschedule:reminder toDate:day mileage:nil note:note ignoringWarnings:ignoring problems:problems warnings:warnings];
        } notDone:@"Not Moved" over:weakMove then:^{
            [list.navigationController popViewControllerAnimated:YES];
        }];
    };
    [self.navigationController pushViewController:move animated:YES];
}

@end

#pragma mark - Vehicle

@interface LBVehicleViewController () <LBRecordFormDelegate>
@end

typedef NS_ENUM(NSInteger, LBVehicleSection) {
    LBVehicleSectionVehicle,
    LBVehicleSectionNumbers,
    LBVehicleSectionSharing,
    LBVehicleSectionSync,
    LBVehicleSectionStock,
    LBVehicleSectionAccount,
};

@implementation LBVehicleViewController {
    LBPhone *_phone;
    NSArray<NSNumber *> *_sections;
    LBVehicleSummary *_summary;
    /* Sync Now chosen: signed out once the sync is done, if it lost
       nothing. */
    BOOL _signOutAfterSync;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        self.title = @"Asset";
        for (NSNotificationName name in @[ LBLocalStoreDidChangeNotification, LBPhoneVehicleDidChangeNotification ]) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:name object:nil];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeDidChange:) name:LBLocalStoreDidChangeNotification
                                                   object:nil];
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (BOOL)showsSharing {
    return [_phone ownsVehicle];
}

- (void)reload {
    NSMutableArray *sections = [NSMutableArray arrayWithObject:@(LBVehicleSectionVehicle)];
    if (_phone.vehicle) [sections addObject:@(LBVehicleSectionNumbers)];
    if ([self showsSharing]) [sections addObject:@(LBVehicleSectionSharing)];
    [sections addObjectsFromArray:@[ @(LBVehicleSectionSync), @(LBVehicleSectionStock), @(LBVehicleSectionAccount) ]];
    _sections = sections;
    _summary = _phone.vehicle ? [[LBVehicleSummary alloc] initWithVehicle:_phone.vehicle] : nil;
    [self lb_showSyncStatus:_phone.store];
    if ([self isViewLoaded]) [self.tableView reloadData];
}

- (NSString *)titleOf:(LBVehicleSection)section {
    switch (section) {
        case LBVehicleSectionVehicle: return @"Asset";
        case LBVehicleSectionNumbers: return @"At a Glance";
        case LBVehicleSectionSharing: return @"Sharing";
        case LBVehicleSectionSync: return @"Sync";
        case LBVehicleSectionStock: return @"Stock";
        case LBVehicleSectionAccount: return @"Account";
    }
    return @"";
}

- (NSArray<NSString *> *)shownSections {
    NSMutableArray *titles = [NSMutableArray array];
    for (NSNumber *section in _sections) [titles addObject:[self titleOf:section.integerValue]];
    return titles;
}

- (NSArray<VehicleDriver *> *)drivers {
    NSMutableArray *drivers = [NSMutableArray array];
    for (VehicleDriver *sharing in _phone.vehicle.vehicleDrivers) {
        if (!sharing.isDeleted) [drivers addObject:sharing];
    }
    [drivers sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:[NSString stringWithFormat:@"%@.%@", NSStringFromSelector(@selector(user)),
                                                                                                   NSStringFromSelector(@selector(email))]
                                                                   ascending:YES] ]];
    return drivers;
}

/* Rows of a section: (title, detail) pairs. */
- (NSArray<NSArray<NSString *> *> *)rowsOf:(LBVehicleSection)section {
    Vehicle *vehicle = _phone.vehicle;
    LBLocalStore *store = _phone.store;
    switch (section) {
        case LBVehicleSectionVehicle: {
            NSMutableArray *rows = [NSMutableArray array];
            [rows addObject:@[ vehicle ? vehicle.lbTitle : @"No asset", [_phone vehicles].count > 1 ? @"Change" : @"" ]];
            if (vehicle) {
                /* Any asset's; a vehicle's year and registration only its
                   (another asset has none: -lb_manufactureYear). */
                [rows addObject:@[ @"Make and model", [NSString stringWithFormat:@"%@ %@", vehicle.lb_make ?: @"", vehicle.lb_model ?: @""] ]];
                if (vehicle.lb_kind.length) [rows addObject:@[ @"Kind", vehicle.lb_kind ]];
                /* What its class describes it by; its owner's to change. */
                for (LBAssetDetail *detail in vehicle.lb_details) [rows addObject:@[ detail.name, detail.lbText.length ? detail.lbText : @"—", @"detail" ]];
                if (vehicle.lb_serial.length)
                    [rows addObject:@[ [vehicle.lb_serialTitle stringByTrimmingCharactersInSet:[NSCharacterSet punctuationCharacterSet]], vehicle.lb_serial ]];
                if (vehicle.lb_manufactureYear) [rows addObject:@[ @"Year", vehicle.lb_manufactureYear.stringValue ]];
                if (vehicle.fuel.length) [rows addObject:@[ @"Fuel", vehicle.fuel ]];
                [rows addObject:@[ @"Meter", vehicle.hasNoMeter ? @"None" : vehicle.meterUnit.code ?: @"" ]];
                if (vehicle.lb_registrationNumber.length) [rows addObject:@[ @"Registration", vehicle.lb_registrationNumber ]];
                [rows addObject:@[ @"Owner", vehicle.owner.lbTitle ?: @"" ]];
                /* Where it is in the equipment hierarchy (docs/CSDP.md, A unit
                   that is an asset). */
                if (vehicle.parent) [rows addObject:@[ @"Fitted in", vehicle.parent.vehicleName ?: @"" ]];
                if (vehicle.lb_components) [rows addObject:@[ @"Components", vehicle.lb_components ]];
                [rows addObject:@[ @"State", vehicle.lb_state ]];
                if (vehicle.criticality) [rows addObject:@[ @"Criticality", vehicle.criticality ]];
                if (vehicle.stockUnit) [rows addObject:@[ @"Label", vehicle.stockUnit.label ? vehicle.stockUnit.lbLabelState : vehicle.stockUnit.assetTag ?: @"None" ]];
                [rows addObject:@[ @"Request Work…", @"", @"request" ]];
            }
            [rows addObject:@[ @"Add an Asset…", @"" ]];
            return rows;
        }
        case LBVehicleSectionNumbers:
            return @[ @[ @"Consumption", [_summary consumption] ?: @"after two full tanks" ],
                      @[ @"This month", [_summary costThisMonth] ?: @"nothing yet" ],
                      @[ @"Next due", [_summary nextDue] ?: @"nothing" ] ];
        case LBVehicleSectionSharing: {
            NSMutableArray *rows = [NSMutableArray array];
            for (VehicleDriver *sharing in [self drivers]) [rows addObject:@[ sharing.user.email ?: @"", @"drives it" ]];
            [rows addObject:@[ @"Share by Email…", @"" ]];
            return rows;
        }
        case LBVehicleSectionSync: {
            NSUInteger conflicts = [store pendingConflicts].count;
            return @[ @[ @"Sync", @"" ], @[ store.status, @"" ],
                      @[ @"Waiting to send", [NSString stringWithFormat:@"%lu", (unsigned long)[store pendingCount]] ],
                      @[ @"Refused by the server", [NSString stringWithFormat:@"%lu", (unsigned long)store.issues.count] ],
                      @[ @"Conflicts", [NSString stringWithFormat:@"%lu", (unsigned long)conflicts] ] ];
        }
        case LBVehicleSectionStock:
            return @[ @[ @"Open Stock", @"" ] ];
        case LBVehicleSectionAccount:
            return @[ @[ store.user.email ?: @"", @"" ], @[ @"Sign Out", @"" ] ];
    }
    return @[];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)_sections.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self titleOf:_sections[(NSUInteger)section].integerValue];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self rowsOf:_sections[(NSUInteger)section].integerValue].count;
}

- (void)syncSwitched:(UISwitch *)toggle {
    [self setSyncOn:toggle.isOn];
}

- (void)setSyncOn:(BOOL)on {
    _phone.store.syncEnabled = on;
    [self reload];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LBVehicleSection section = _sections[(NSUInteger)indexPath.section].integerValue;
    NSArray<NSArray<NSString *> *> *rows = [self rowsOf:section];
    NSArray<NSString *> *row = rows[(NSUInteger)indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = row[0];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = row[1];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    BOOL last = (NSUInteger)indexPath.row == rows.count - 1;
    if ((section == LBVehicleSectionVehicle && (indexPath.row == 0 || last || [row[0] isEqualToString:@"Label"])) || (section == LBVehicleSectionSharing && last)
        || (section == LBVehicleSectionAccount && last) || (section == LBVehicleSectionSync && indexPath.row >= 3)
        || section == LBVehicleSectionStock) {
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        if (last && section != LBVehicleSectionSync) cell.textLabel.textColor = section == LBVehicleSectionAccount ? [UIColor systemRedColor] : self.view.tintColor;
        else cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    if (section == LBVehicleSectionVehicle && row.count > 2) {
        BOOL asks = [row[2] isEqualToString:@"request"];
        if (asks) cell.textLabel.textColor = self.view.tintColor;
        if (asks || [_phone ownsVehicle]) cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        if (!asks && [_phone ownsVehicle]) cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    if (section == LBVehicleSectionVehicle && indexPath.row == 0) cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    if (section == LBVehicleSectionSync && indexPath.row == 0) {
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = _phone.store.syncEnabled;
        [toggle addTarget:self action:@selector(syncSwitched:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    }
    if (section == LBVehicleSectionSync && indexPath.row == 1) cell.textLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    LBVehicleSection section = _sections[(NSUInteger)indexPath.section].integerValue;
    NSUInteger count = [self rowsOf:section].count;
    BOOL last = (NSUInteger)indexPath.row == count - 1;
    NSArray<NSString *> *row = [self rowsOf:section][(NSUInteger)indexPath.row];
    if (section == LBVehicleSectionVehicle && row.count > 2) {
        if ([row[2] isEqualToString:@"request"]) LBPresentNewRequest(self, _phone, _phone.vehicle, nil);
        else if ([_phone ownsVehicle]) [self askDetail:row[0]];
        return;
    }
    if (section == LBVehicleSectionVehicle && indexPath.row == 0) [self chooseVehicle:[tableView cellForRowAtIndexPath:indexPath]];
    else if (section == LBVehicleSectionVehicle && last) [self addAsset:[tableView cellForRowAtIndexPath:indexPath]];
    else if (section == LBVehicleSectionVehicle && [[self rowsOf:section][(NSUInteger)indexPath.row][0] isEqualToString:@"Label"])
        [self.navigationController pushViewController:[[LBLabelViewController alloc] initWithThing:_phone.vehicle.stockUnit store:_phone.store] animated:YES];
    else if (section == LBVehicleSectionSharing && last) [self askEmail];
    else if (section == LBVehicleSectionSync && indexPath.row == 3) [self showIssues];
    else if (section == LBVehicleSectionSync && indexPath.row == 4)
        [self.navigationController pushViewController:[[LBConflictsViewController alloc] initWithPhone:_phone] animated:YES];
    else if (section == LBVehicleSectionStock) [[UIApplication sharedApplication] sendAction:@selector(showStock:) to:nil from:self forEvent:nil];
    else if (section == LBVehicleSectionAccount && last) [self signOut:nil];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return _sections[(NSUInteger)indexPath.section].integerValue == LBVehicleSectionSharing && (NSUInteger)indexPath.row < [self drivers].count;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    VehicleDriver *sharing = [self drivers][(NSUInteger)indexPath.row];
    [_phone.store.context deleteObject:sharing];
    NSError *error = nil;
    if (![_phone.store save:&error]) {
        [_phone.store.context rollback];
        LBTell(self, @"Not Saved", [LBLocalStore sentencesOfError:error]);
    }
    [self reload];
}

- (void)chooseVehicle:(UITableViewCell *)cell {
    NSArray<Vehicle *> *vehicles = [_phone vehicles];
    if (vehicles.count < 2) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Asset" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    LBPhone *phone = _phone;
    for (Vehicle *vehicle in vehicles) {
        [sheet addAction:[UIAlertAction actionWithTitle:vehicle.lbTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            phone.vehicle = vehicle;
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/* A detail's value typed in an alert. */
- (void)askDetail:(NSString *)name {
    LBAssetDetail *detail = [self detailNamed:name];
    if (!detail) return;
    UIAlertController *ask = [UIAlertController alertControllerWithTitle:name message:detail.unit.length ? [@"In " stringByAppendingString:detail.unit] : nil
                                                          preferredStyle:UIAlertControllerStyleAlert];
    [ask addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.text = detail.value ? [NSNumberFormatter localizedStringFromNumber:detail.value numberStyle:NSNumberFormatterDecimalStyle] : @"";
    }];
    __weak LBVehicleViewController *weakSelf = self;
    __weak UIAlertController *weakAsk = ask;
    [ask addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [ask addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray *problems = nil;
        if (![weakSelf setDetail:name to:weakAsk.textFields.firstObject.text problems:&problems] && weakSelf) LBTell(weakSelf, @"Not Saved", problems);
    }]];
    [self presentViewController:ask animated:YES completion:nil];
}

- (LBAssetDetail *)detailNamed:(NSString *)name {
    for (LBAssetDetail *detail in _phone.vehicle.lb_details) if ([detail.name isEqualToString:name]) return detail;
    return nil;
}

- (BOOL)setDetail:(NSString *)name to:(NSString *)typed problems:(NSArray<NSString *> **)problems {
    NSString *text = [typed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSDecimalNumber *value = LBNumberOf(text);
    LBAssetDetail *detail = [self detailNamed:name];
    if (!detail || (text.length && !value)) {
        if (problems) *problems = @[ @"A number, as 2.2." ];
        return NO;
    }
    detail.value = value;
    NSError *error = nil;
    BOOL saved = [_phone.store save:&error];
    if (!saved) {
        [_phone.store.context rollback];
        if (problems) *problems = [LBLocalStore sentencesOfError:error];
    }
    [self reload];
    return saved;
}

- (void)recordFormDidSave:(LBRecordFormViewController *)form {
    if ([form.object isKindOfClass:[Asset class]]) _phone.vehicle = (Vehicle *)form.object;
}

- (NSArray<NSString *> *)shownAssetRows {
    NSMutableArray *shown = [NSMutableArray array];
    for (NSArray<NSString *> *row in [self rowsOf:LBVehicleSectionVehicle]) {
        [shown addObject:row[1].length ? [NSString stringWithFormat:@"%@: %@", row[0], row[1]] : row[0]];
    }
    return shown;
}

- (void)addAsset:(UITableViewCell *)cell {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Add an Asset" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak LBVehicleViewController *weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Vehicle" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf addVehicle:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Other Asset" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf addOtherAsset:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = cell ?: self.view;
    sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : self.view.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (IBAction)addVehicle:(id)sender {
    LBRecordFormViewController *form = [[LBRecordFormViewController alloc] initWithObject:[LBRecordFormViewController newVehicleForPhone:_phone]
                                                                                    phone:_phone];
    form.delegate = self;
    LBPresentForm(self, form);
}

- (IBAction)addOtherAsset:(id)sender {
    NSManagedObject *asset = [LBRecordFormViewController newAssetForPhone:_phone];
    if (!asset) return;
    LBRecordFormViewController *form = [[LBRecordFormViewController alloc] initWithObject:asset phone:_phone];
    form.delegate = self;
    LBPresentForm(self, form);
}

- (BOOL)shareWithEmail:(NSString *)typed problems:(NSArray<NSString *> **)problems {
    Vehicle *vehicle = _phone.vehicle;
    LBLocalStore *store = _phone.store;
    NSError *refused = nil;
    if (![vehicle lb_shareWithEmail:typed error:&refused]) {
        if (problems) *problems = @[ refused.localizedDescription ?: @"An email, of whoever is to drive it." ];
        return NO;
    }
    NSError *error = nil;
    BOOL saved = [store save:&error];
    if (!saved) {
        [store.context rollback];
        if (problems) *problems = [LBLocalStore sentencesOfError:error];
    }
    [self reload];
    return saved;
}

- (void)askEmail {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Share" message:@"Whoever is to drive it, by their email."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"ben@example.org";
        field.keyboardType = UIKeyboardTypeEmailAddress;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak LBVehicleViewController *weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Share" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray *problems = nil;
        if (![weakSelf shareWithEmail:weakAlert.textFields.firstObject.text ?: @"" problems:&problems])
            LBTell(weakSelf, @"Not Shared", problems ?: @[]);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showIssues {
    NSArray<ODataSyncIssue *> *issues = _phone.store.issues;
    if (!issues.count) return;
    NSMutableArray *lines = [NSMutableArray array];
    for (ODataSyncIssue *issue in issues) [lines addObject:[NSString stringWithFormat:@"%@: %@", issue.entityName, issue.message]];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Refused by the Server" message:[lines componentsJoinedByString:@"\n\n"]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    LBLocalStore *store = _phone.store;
    __weak LBVehicleViewController *weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Send Again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        for (ODataSyncIssue *issue in store.issues) [store.engine retryIssue:issue];
        [store sync];
        [weakSelf reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Forget Them" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        for (ODataSyncIssue *issue in store.issues) [store.engine discardIssue:issue];
        [weakSelf reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark Signing out

- (IBAction)signOut:(id)sender {
    UIAlertController *warning = [self signOutWarning];
    if (warning) [self presentViewController:warning animated:YES completion:nil];
    else [self signOutNow];
}

/* "1 change not sent yet and 1 conflict not settled". */
static NSString *LBCounted(NSUInteger n, NSString *one, NSString *many) {
    return [NSString stringWithFormat:@"%lu %@", (unsigned long)n, n == 1 ? one : many];
}

- (UIAlertController *)signOutWarning {
    LBLocalStore *store = _phone.store;
    NSUInteger lost = [store changesLostOnSignOut];
    if (!lost) return nil;
    NSUInteger conflicts = [store pendingConflicts].count, waiting = lost - conflicts;
    NSMutableArray *what = [NSMutableArray array];
    if (waiting) [what addObject:LBCounted(waiting, @"change not sent to the server yet", @"changes not sent to the server yet")];
    if (conflicts) [what addObject:LBCounted(conflicts, @"conflict not settled", @"conflicts not settled")];
    NSString *message = [NSString stringWithFormat:@"%@ would be lost: signing out deletes the logbook on this phone.",
                                                   [what componentsJoinedByString:@" and "]];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LBCounted(lost, @"Change Would Be Lost", @"Changes Would Be Lost")
                                                                   message:message preferredStyle:UIAlertControllerStyleAlert];
    __weak LBVehicleViewController *weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Sync Now" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf signOutChoosing:LBSignOutSyncFirst];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Sign Out Anyway" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [weakSelf signOutChoosing:LBSignOutAnyway];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        [weakSelf signOutChoosing:LBSignOutCancel];
    }]];
    return alert;
}

- (void)signOutChoosing:(LBSignOutChoice)choice {
    _signOutAfterSync = choice == LBSignOutSyncFirst;
    if (choice == LBSignOutAnyway) [self signOutNow];
    else if (choice == LBSignOutSyncFirst) [_phone.store syncNow];
}

/* A sync done, Sync Now chosen: looked at once the store is done with it
   (a change set aside is sent again after it is said). */
- (void)storeDidChange:(NSNotification *)notification {
    if (!_signOutAfterSync || _phone.store.isSyncing) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(syncedBeforeSigningOut) object:nil];
    [self performSelector:@selector(syncedBeforeSigningOut) withObject:nil afterDelay:0];
}

- (void)syncedBeforeSigningOut {
    LBLocalStore *store = _phone.store;
    if (!_signOutAfterSync || store.isSyncing) return;
    _signOutAfterSync = NO;
    UIAlertController *warning = [self signOutWarning];
    if (!store.lastSyncError && !warning) {
        [self signOutNow];
        return;
    }
    /* Not synced, or something left to lose: said again. */
    if (store.lastSyncError) warning.message = [NSString stringWithFormat:@"Not synced: %@\n\n%@",
                                                                          store.lastSyncError.localizedDescription ?: @"no answer.",
                                                                          warning.message ?: @""];
    if (warning && !self.presentedViewController) [self presentViewController:warning animated:YES completion:nil];
}

- (void)signOutNow {
    _signOutAfterSync = NO;
    LBMainViewController *main = (LBMainViewController *)self.tabBarController;
    if ([main isKindOfClass:[LBMainViewController class]] && main.signOutTarget && main.signOutAction)
        [[UIApplication sharedApplication] sendAction:main.signOutAction to:main.signOutTarget from:self forEvent:nil];
}

@end

#pragma mark - Conflicts

@interface LBConflictsViewController () <LBRecordFormDelegate>
@end

@implementation LBConflictsViewController {
    LBPhone *_phone;
    NSArray<LBPendingConflict *> *_conflicts;
    NSMutableDictionary<NSManagedObjectID *, LBPendingConflict *> *_editing;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _editing = [NSMutableDictionary dictionary];
        self.title = @"Conflicts";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification object:nil];
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reload {
    _conflicts = [_phone.store pendingConflicts];
    if ([self isViewLoaded]) [self.tableView reloadData];
}

- (NSString *)kindOf:(LBPendingConflict *)conflict {
    return [Record lbKindOfEntityNamed:conflict.objectEntityName ?: @""];
}

- (NSArray<NSString *> *)linesOf:(LBPendingConflict *)conflict {
    LBLocalStore *store = _phone.store;
    NSMutableArray *lines = [NSMutableArray array];
    if (conflict.deletedThere) [lines addObject:@"Deleted on the server; changed here."];
    if (conflict.deletedHere) [lines addObject:@"Deleted here; changed on the server, and back."];
    for (NSString *name in conflict.properties) {
        NSString *mine = conflict.deletedHere ? @"deleted" : [store textOfValue:conflict.mine[name] property:name ofConflict:conflict];
        NSString *theirs = conflict.deletedThere ? @"deleted" : [store textOfValue:conflict.theirs[name] property:name ofConflict:conflict];
        [lines addObject:[NSString stringWithFormat:@"%@ — mine %@, theirs %@", name, mine, theirs]];
    }
    return lines;
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (LBPendingConflict *conflict in _conflicts) {
        for (NSString *line in [self linesOf:conflict]) [rows addObject:[NSString stringWithFormat:@"%@: %@", [self kindOf:conflict], line]];
    }
    return rows;
}

- (void)keepTheirs:(LBPendingConflict *)conflict {
    [_phone.store keepTheirs:conflict];
    [self reload];
}

- (BOOL)keepMine:(LBPendingConflict *)conflict problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    BOOL kept = [_phone.store keepMine:conflict error:&error];
    if (!kept && problems) *problems = [LBLocalStore sentencesOfError:error];
    [self reload];
    return kept;
}

- (LBRecordFormViewController *)editByHand:(LBPendingConflict *)conflict {
    NSManagedObject *object = [_phone.store objectOfConflict:conflict];
    if (!object) return nil;
    _editing[object.objectID] = conflict;
    LBRecordFormViewController *form = [[LBRecordFormViewController alloc] initWithObject:object phone:_phone];
    form.delegate = self;
    [self.navigationController pushViewController:form animated:YES];
    return form;
}

- (void)recordFormDidSave:(LBRecordFormViewController *)form {
    LBPendingConflict *conflict = _editing[form.object.objectID];
    if (conflict) {
        [_editing removeObjectForKey:form.object.objectID];
        [_phone.store settleConflict:conflict];
    }
    [self reload];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MAX((NSInteger)_conflicts.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!_conflicts.count) return nil;
    LBPendingConflict *conflict = _conflicts[(NSUInteger)section];
    NSDateFormatter *said = [[NSDateFormatter alloc] init];
    said.dateStyle = NSDateFormatterShortStyle;
    said.timeStyle = NSDateFormatterShortStyle;
    return [NSString stringWithFormat:@"%@, %@", [self kindOf:conflict], [said stringFromDate:conflict.when]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!_conflicts.count) return @"No conflicts. When a record is changed here and elsewhere before they meet, the server's stands, "
                                   @"and what you changed waits here for you to keep or let go.";
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!_conflicts.count) return 0;
    return (NSInteger)[self linesOf:_conflicts[(NSUInteger)section]].count + 3;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LBPendingConflict *conflict = _conflicts[(NSUInteger)indexPath.section];
    NSArray *lines = [self linesOf:conflict];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSUInteger row = (NSUInteger)indexPath.row;
    if (row < lines.count) {
        cell.textLabel.text = lines[row];
        cell.textLabel.numberOfLines = 0;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    NSArray *actions = @[ @"Keep Theirs", @"Keep Mine", @"Edit by Hand…" ];
    cell.textLabel.text = actions[row - lines.count];
    cell.textLabel.textColor = self.view.tintColor;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!_conflicts.count) return;
    LBPendingConflict *conflict = _conflicts[(NSUInteger)indexPath.section];
    NSUInteger lines = [self linesOf:conflict].count, row = (NSUInteger)indexPath.row;
    if (row < lines) return;
    if (row == lines) {
        [self keepTheirs:conflict];
    } else if (row == lines + 1) {
        NSArray *problems = nil;
        if (![self keepMine:conflict problems:&problems]) LBTell(self, @"Not Kept", problems ?: @[]);
    } else if (![self editByHand:conflict]) {
        LBTell(self, @"Gone", @[ @"The server deleted it: keep yours to make it again, or theirs to let it go." ]);
    }
}

@end
