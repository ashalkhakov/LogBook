#import "LBAreasPhone.h"
#import "LBWorkOrdersPhone.h"
#import "LBLabelsPhone.h"
#import "LBFormRows.h"
#import "LBPlaceLists.h"
#import "LBJobLists.h"
#import "LBTags.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBLocalStore.h"
#import "LBProcedures.h"
#import "Vehicle+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import <AVFoundation/AVFoundation.h>

/* The place and the places within it, of those listed. */
static NSArray<FunctionalLocation *> *LBPlaceAndWithin(FunctionalLocation *place, NSArray<FunctionalLocation *> *places) {
    NSMutableArray *found = [NSMutableArray array];
    for (FunctionalLocation *each in places) {
        for (FunctionalLocation *up = each; up; up = up.container) {
            if (up == place) {
                [found addObject:each];
                break;
            }
        }
    }
    return found;
}

/* The camera over the controller; what it reads, handed on. */
void LBPresentScanner(UIViewController *over, void (^read)(NSString *tag)) {
    LBScanViewController *scanner = [[LBScanViewController alloc] initWithCompletion:^(NSString *text) {
        [over dismissViewControllerAnimated:YES completion:^{
            if (text.length) read(text);
        }];
    }];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:scanner];
    [over presentViewController:navigation animated:YES completion:nil];
}

#pragma mark - Areas

@interface LBAreasViewController ()
@property (nonatomic, readwrite, copy) NSArray<FunctionalLocation *> *places;
@property (nonatomic, readwrite, copy) NSArray<Job *> *jobs;
@property (nonatomic, readwrite, copy) NSArray<Service *> *placeWork;
@property (nonatomic, readwrite, copy) NSString *lastSaid;
@end

@implementation LBAreasViewController {
    LBPhone *_phone;
}

- (instancetype)initWithPhone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _places = @[];
        _jobs = @[];
        _placeWork = @[];
        self.title = @"Areas";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:LBLocalStoreDidChangeNotification object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"qrcode.viewfinder"]
                                                                              style:UIBarButtonItemStylePlain target:self action:@selector(scan:)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = @"Scan a Label";
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)changed:(NSNotification *)note {
    [self reload];
}

- (void)reload {
    NSManagedObjectContext *context = _phone.store.context;
    User *user = _phone.store.user;
    self.places = [LBPlaceLists placesOfUser:user inContext:context];
    NSMutableSet *assets = [NSMutableSet setWithArray:[LBPlaceLists assetsOfUser:user inContext:context]];
    [assets addObjectsFromArray:[_phone vehicles]];
    self.jobs = [Job lbOpenJobsOfAssets:assets.allObjects];
    self.placeWork = _places.count ? [LBMaintenance workOrdersAtPlaces:_places inContext:context filter:LBWorkOrdersOpen] : @[];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSString *)detailOfPlace:(FunctionalLocation *)place {
    NSArray *assets = place.lbAssets;
    NSUInteger open = [LBMaintenance workOrdersOfAssets:assets filter:LBWorkOrdersOpen].count;
    NSArray *here = LBPlaceAndWithin(place, _places);
    for (Service *work in _placeWork) {
        if ([here containsObject:work.workPlace]) open++;
    }
    return [NSString stringWithFormat:@"%lu %@ · %lu open %@", (unsigned long)assets.count, assets.count == 1 ? @"asset" : @"assets",
                                      (unsigned long)open, open == 1 ? @"order" : @"orders"];
}

- (NSString *)detailOfJob:(Job *)job {
    return [NSString stringWithFormat:@"%@ · %@", job.plannedDate ? LBDayText(job.plannedDate) : @"Not planned", job.lbProgressText];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (FunctionalLocation *place in _places) [rows addObject:[NSString stringWithFormat:@"%@ — %@", place.lbTitle, [self detailOfPlace:place]]];
    for (Service *work in _placeWork) {
        [rows addObject:[NSString stringWithFormat:@"Work: %@ — %@ · %@", work.lbOrderTitle, work.lbAssetText, work.lbStateText]];
    }
    for (Job *job in _jobs) [rows addObject:[NSString stringWithFormat:@"Job: %@ — %@", job.lbTitle, [self detailOfJob:job]]];
    return rows;
}

- (NSArray<Label *> *)labelsToStickOn {
    return [Label lb_toStickOnInContext:_phone.store.context];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Your Areas" : section == 1 ? @"Work at Places" : section == 2 ? @"Jobs" : @"Labels";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0 && !_places.count) return @"None: a crew's places are its members' while their membership is in force.";
    if (section == 1 && !_placeWork.count) return @"No open work at your places.";
    if (section == 2 && !_jobs.count) return @"No open jobs.";
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)(section == 0 ? _places.count : section == 1 ? _placeWork.count : section == 2 ? _jobs.count : 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 3)
        return LBOpeningCell(LBValueCell(@"Labels to Stick On", [NSString stringWithFormat:@"%lu", (unsigned long)[self labelsToStickOn].count]));
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"area"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"area"];
    cell.accessoryType = indexPath.section == 0 ? UITableViewCellAccessoryDetailDisclosureButton : UITableViewCellAccessoryDisclosureIndicator;
    if (indexPath.section == 0) {
        FunctionalLocation *place = _places[(NSUInteger)indexPath.row];
        cell.textLabel.text = place.lbTitle;
        cell.detailTextLabel.text = [self detailOfPlace:place];
        cell.indentationLevel = (NSInteger)place.lbDepth;
        cell.imageView.image = [UIImage systemImageNamed:place.lbDepth == 0 ? @"building.2" : @"square.dashed"];
    } else if (indexPath.section == 1) {
        Service *work = _placeWork[(NSUInteger)indexPath.row];
        cell.textLabel.text = work.lbOrderTitle;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", work.lbAssetText, work.lbStateText];
        cell.indentationLevel = 0;
        cell.imageView.image = [UIImage systemImageNamed:@"hammer"];
    } else {
        Job *job = _jobs[(NSUInteger)indexPath.row];
        cell.textLabel.text = job.lbTitle;
        cell.detailTextLabel.text = [self detailOfJob:job];
        cell.indentationLevel = 0;
        cell.imageView.image = [UIImage systemImageNamed:@"checklist"];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) [self choosePlace:_places[(NSUInteger)indexPath.row]];
    else if (indexPath.section == 1) [self showOrder:_placeWork[(NSUInteger)indexPath.row]];
    else if (indexPath.section == 2) [self showJob:_jobs[(NSUInteger)indexPath.row]];
    else {
        __weak LBAreasViewController *weakSelf = self;
        UIViewController *labels = [[LBStockLabelsViewController alloc] initWithStore:_phone.store labels:^{ return [weakSelf labelsToStickOn] ?: @[]; }];
        [self.navigationController pushViewController:labels animated:YES];
    }
}

- (void)tableView:(UITableView *)tableView accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) [self showPlace:_places[(NSUInteger)indexPath.row]];
}

- (UIViewController *)showPlace:(FunctionalLocation *)place {
    LBPlaceViewController *page = [[LBPlaceViewController alloc] initWithPlace:place phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (void)choosePlace:(FunctionalLocation *)place {
    NSMutableArray<Vehicle *> *assets = [NSMutableArray array];
    for (Asset *asset in place.lbAssets) {
        if ([asset isKindOfClass:[Vehicle class]]) [assets addObject:(Vehicle *)asset];
    }
    _phone.chosenAssets = assets;
    [self.navigationController popViewControllerAnimated:YES];
}

- (UIViewController *)showOrder:(Service *)order {
    LBWorkOrderViewController *page = [[LBWorkOrderViewController alloc] initWithOrder:order phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (UIViewController *)showJob:(Job *)job {
    LBJobViewController *page = [[LBJobViewController alloc] initWithJob:job phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (IBAction)scan:(id)sender {
    __weak LBAreasViewController *weakSelf = self;
    LBPresentScanner(self, ^(NSString *tag) { [weakSelf scanned:tag]; });
}

- (UIViewController *)scanned:(NSString *)tag {
    FunctionalLocation *place = [LBTags placeTagged:tag inContext:_phone.store.context];
    if (place) {
        self.lastSaid = nil;
        return [self showPlace:place];
    }
    StockUnit *unit = [LBTags unitTagged:tag inContext:_phone.store.context];
    Asset *asset = unit.asset;
    if (!asset) {
        self.lastSaid = [NSString stringWithFormat:@"No asset or place has the tag %@.", tag];
        if (!NSClassFromString(@"XCTestCase")) LBTell(self, @"Not Found", @[ self.lastSaid ]);
        return nil;
    }
    self.lastSaid = nil;
    for (Job *job in _jobs) {
        Service *order = [job lbOrderTagged:tag];
        if (order && !order.lb_isFinishedWorkOrder) {
            /* The job's page, and its order's over it, in one step. */
            LBJobViewController *page = [[LBJobViewController alloc] initWithJob:job phone:_phone];
            LBWorkOrderViewController *orderPage = [[LBWorkOrderViewController alloc] initWithOrder:order phone:_phone];
            UINavigationController *navigation = self.navigationController;
            NSMutableArray *stack = [navigation.viewControllers mutableCopy];
            NSUInteger at = [stack indexOfObject:self];
            if (at != NSNotFound) [stack removeObjectsInRange:NSMakeRange(at + 1, stack.count - at - 1)];
            [stack addObjectsFromArray:@[ page, orderPage ]];
            [navigation setViewControllers:stack animated:YES];
            return orderPage;
        }
    }
    if ([asset isKindOfClass:[Vehicle class]]) _phone.chosenAssets = @[ (Vehicle *)asset ];
    [self.navigationController popViewControllerAnimated:YES];
    return self.navigationController.topViewController;
}

@end

#pragma mark - A place

@implementation LBPlaceViewController {
    LBPhone *_phone;
    NSArray<Asset *> *_assets;
    NSArray<Service *> *_work;
}

- (instancetype)initWithPlace:(FunctionalLocation *)place phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _place = place;
        _phone = phone;
        self.title = place.lbTitle;
        [self read];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* The assets in it, and the open work: theirs, and at it or within it. */
- (void)read {
    NSManagedObjectContext *context = _phone.store.context;
    _assets = _place.lbAssets;
    NSMutableOrderedSet *work = [NSMutableOrderedSet orderedSetWithArray:
        [LBMaintenance workOrdersAtPlaces:LBPlaceAndWithin(_place, [LBPlaceLists placesInContext:context]) inContext:context filter:LBWorkOrdersOpen]];
    [work addObjectsFromArray:[LBMaintenance workOrdersOfAssets:_assets filter:LBWorkOrdersOpen]];
    _work = work.array;
}

- (void)reload {
    /* Removed elsewhere: nothing left to show. */
    if (_place.isDeleted || !_place.managedObjectContext) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    [self read];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSArray<NSString *> *> *)facts {
    return [@[ @[ @"Where", _place.lbPath ] ] arrayByAddingObjectsFromArray:LBLabelFacts(_place)];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *fact in [self facts]) [rows addObject:[fact componentsJoinedByString:@": "]];
    for (Asset *asset in _assets) [rows addObject:asset.lbTitle ?: @""];
    for (Service *order in _work) [rows addObject:order.lbOrderTitle ?: @""];
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 2 ? @"Installed Here" : section == 3 ? @"Open Work" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return LBLabelNote;
    return (section == 2 && !_assets.count) || (section == 3 && !_work.count) ? @"Nothing." : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)(section == 0 ? [self facts].count : section == 1 ? 2 : section == 2 ? _assets.count : _work.count);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    if (indexPath.section == 0) return LBValueCell([self facts][row][0], [self facts][row][1]);
    if (indexPath.section == 1) return LBActionCell(row == 0 ? @"Print Label" : @"Scan the Code on It…", YES);
    if (indexPath.section == 3) return LBOpeningCell(LBValueCell(_work[row].lbOrderTitle, _work[row].lbStateText));
    UITableViewCell *cell = LBValueCell(_assets[row].lbTitle, _assets[row].stockUnit.assetTag);
    return _assets[row].stockUnit ? LBOpeningCell(cell) : cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSUInteger row = (NSUInteger)indexPath.row;
    __weak LBPlaceViewController *weakSelf = self;
    void (^done)(void) = ^{ [weakSelf reload]; };
    UIViewController *page = nil;
    if (indexPath.section == 1 && row == 0) LBPrintLabel(self, [tableView cellForRowAtIndexPath:indexPath], _phone.store, _place, done);
    else if (indexPath.section == 1) LBScanCodeOnto(self, _phone.store, _place, done);
    else if (indexPath.section == 2 && _assets[row].stockUnit) page = [[LBLabelViewController alloc] initWithThing:_assets[row].stockUnit store:_phone.store];
    else if (indexPath.section == 3) page = [[LBWorkOrderViewController alloc] initWithOrder:_work[row] phone:_phone];
    if (page) [self.navigationController pushViewController:page animated:YES];
}

@end

#pragma mark - A job

@interface LBJobViewController ()
@property (nonatomic, readwrite, copy) NSString *lastSaid;
@end

@implementation LBJobViewController {
    LBPhone *_phone;
    NSArray<Service *> *_orders;
}

- (instancetype)initWithJob:(Job *)job phone:(LBPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _job = job;
        _phone = phone;
        _orders = job.lbOrders;
        self.title = job.lbTitle;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:LBLocalStoreDidChangeNotification object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"qrcode.viewfinder"]
                                                                              style:UIBarButtonItemStylePlain target:self action:@selector(scan:)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = @"Scan a Label";
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self changed:nil];
}

- (void)changed:(NSNotification *)note {
    _orders = _job.lbOrders;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSArray<NSString *> *> *)facts {
    return @[ @[ @"Planned for", _job.plannedDate ? LBDayText(_job.plannedDate) : @"Not planned" ],
              @[ @"Crew", _job.crew.crewName ?: @"None" ],
              @[ @"Assigned to", _job.assignee.lbTitle ?: @"Nobody" ],
              @[ @"Done", _job.lbProgressText ] ];
}

- (NSString *)lineOf:(Service *)order {
    NSString *area = order.lbAreaText;
    return area.length ? [NSString stringWithFormat:@"%@ · %@", area, order.workState ?: @""] : order.workState ?: @"";
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray<NSString *> *fact in [self facts]) [rows addObject:[NSString stringWithFormat:@"%@: %@", fact[0], fact[1]]];
    for (Service *order in _orders) {
        [rows addObject:[NSString stringWithFormat:@"%@ %@ — %@", order.lb_isFinishedWorkOrder ? @"✓" : @"○", order.lbAssetText, [self lineOf:order]]];
    }
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"Units" : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)(section == 0 ? [self facts].count : _orders.count);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"fact"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"fact"];
        NSArray<NSString *> *fact = [self facts][(NSUInteger)indexPath.row];
        cell.textLabel.text = fact[0];
        cell.detailTextLabel.text = fact[1];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"unit"]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"unit"];
    Service *order = _orders[(NSUInteger)indexPath.row];
    BOOL finished = order.lb_isFinishedWorkOrder;
    cell.textLabel.text = order.lbAssetText;
    cell.detailTextLabel.text = [self lineOf:order];
    cell.imageView.image = [UIImage systemImageNamed:finished ? @"checkmark.circle.fill" : @"circle"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) [self showOrder:_orders[(NSUInteger)indexPath.row]];
}

- (UIViewController *)showOrder:(Service *)order {
    LBWorkOrderViewController *page = [[LBWorkOrderViewController alloc] initWithOrder:order phone:_phone];
    [self.navigationController pushViewController:page animated:YES];
    return page;
}

- (IBAction)scan:(id)sender {
    __weak LBJobViewController *weakSelf = self;
    LBPresentScanner(self, ^(NSString *tag) { [weakSelf scanned:tag]; });
}

- (UIViewController *)scanned:(NSString *)tag {
    Service *order = [_job lbOrderTagged:tag];
    if (!order) {
        BOOL known = [LBTags unitTagged:tag inContext:_phone.store.context] != nil;
        self.lastSaid = known ? [NSString stringWithFormat:@"%@ is not in this job.", [LBTags unitTagged:tag inContext:_phone.store.context].asset.lbTitle]
                              : [NSString stringWithFormat:@"No asset has the tag %@.", tag];
        if (!NSClassFromString(@"XCTestCase")) LBTell(self, @"Not in the Job", @[ self.lastSaid ]);
        return nil;
    }
    self.lastSaid = nil;
    return [self showOrder:order];
}

@end

#pragma mark - The camera

@interface LBScanViewController () <AVCaptureMetadataOutputObjectsDelegate>
@end

@implementation LBScanViewController {
    void (^_completion)(NSString *);
    AVCaptureSession *_session;
}

- (instancetype)initWithCompletion:(void (^)(NSString *))completion {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _completion = [completion copy];
        self.title = @"Scan a Label";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                          action:@selector(cancel:)];
    AVCaptureDevice *camera = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    AVCaptureDeviceInput *input = camera ? [AVCaptureDeviceInput deviceInputWithDevice:camera error:NULL] : nil;
    if (!input) {
        UILabel *none = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 20, 20)];
        none.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        none.text = @"No camera to read the label with.";
        none.textColor = [UIColor whiteColor];
        none.textAlignment = NSTextAlignmentCenter;
        none.numberOfLines = 0;
        [self.view addSubview:none];
        return;
    }
    _session = [[AVCaptureSession alloc] init];
    [_session addInput:input];
    AVCaptureMetadataOutput *output = [[AVCaptureMetadataOutput alloc] init];
    [_session addOutput:output];
    [output setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
    /* A label's QR code, and the codes makers print serial numbers and
       products in. */
    NSMutableArray *kinds = [NSMutableArray array];
    for (AVMetadataObjectType kind in @[ AVMetadataObjectTypeQRCode, AVMetadataObjectTypeDataMatrixCode, AVMetadataObjectTypeCode128Code,
                                         AVMetadataObjectTypeCode39Code, AVMetadataObjectTypeCode93Code, AVMetadataObjectTypeITF14Code,
                                         AVMetadataObjectTypeEAN13Code, AVMetadataObjectTypeEAN8Code, AVMetadataObjectTypeUPCECode ]) {
        if ([output.availableMetadataObjectTypes containsObject:kind]) [kinds addObject:kind];
    }
    output.metadataObjectTypes = kinds;
    AVCaptureVideoPreviewLayer *preview = [AVCaptureVideoPreviewLayer layerWithSession:_session];
    preview.videoGravity = AVLayerVideoGravityResizeAspectFill;
    preview.frame = self.view.layer.bounds;
    [self.view.layer addSublayer:preview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    for (CALayer *layer in self.view.layer.sublayers) {
        if ([layer isKindOfClass:[AVCaptureVideoPreviewLayer class]]) layer.frame = self.view.layer.bounds;
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    AVCaptureSession *session = _session;
    if (session) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [session startRunning]; });
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    AVCaptureSession *session = _session;
    if (session) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [session stopRunning]; });
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)objects
       fromConnection:(AVCaptureConnection *)connection {
    for (AVMetadataObject *object in objects) {
        if (![object isKindOfClass:[AVMetadataMachineReadableCodeObject class]]) continue;
        NSString *text = ((AVMetadataMachineReadableCodeObject *)object).stringValue;
        if (text.length) return [self read:text];
    }
}

- (void)read:(NSString *)text {
    void (^completion)(NSString *) = _completion;
    _completion = nil;
    if (completion) completion(text);
}

- (void)cancel:(id)sender {
    void (^completion)(NSString *) = _completion;
    _completion = nil;
    if (completion) completion(nil);
}

@end
