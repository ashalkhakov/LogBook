#import "LBLabelsPhone.h"
#import "LBStockControllers.h"
#import "LBiOSControllers.h"
#import "LBAreasPhone.h"
#import "LBFormRows.h"
#import "LBSyncStatus.h"
#import "LBDisplay.h"
#import "Holding+CoreDataClass.h"

#pragma mark - Choosing

static UIAlertController *LBSheetOf(UIViewController *over, UITableViewCell *cell, NSString *title) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.popoverPresentationController.sourceView = cell ?: over.view;
    sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : over.view.bounds;
    return sheet;
}

static void LBAddChoices(UIAlertController *sheet, NSArray *objects, void (^chosen)(id)) {
    for (id object in objects) {
        NSString *name = [object respondsToSelector:@selector(lbTitle)] ? [object lbTitle] : [object description];
        [sheet addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { chosen(object); }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
}

void LBOfferChoices(UIViewController *over, UITableViewCell *cell, NSString *title, NSArray *objects, void (^chosen)(id)) {
    UIAlertController *sheet = LBSheetOf(over, cell, title);
    LBAddChoices(sheet, objects, chosen);
    [over presentViewController:sheet animated:YES completion:nil];
}

void LBOfferPlaces(UIViewController *over, UITableViewCell *cell, NSString *title, NSArray *places, LBStockPhone *phone, void (^chosen)(id)) {
    UIAlertController *sheet = LBSheetOf(over, cell, title);
    __weak UIViewController *weakOver = over;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Scan Its Label…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIViewController *controller = weakOver;
        if (!controller) return;
        LBPresentScanner(controller, ^(NSString *text) {
            id place = [phone placeAmong:places coded:text];
            if (place) chosen(place);
            else if (weakOver) LBTell(weakOver, @"Not Found", @[ [NSString stringWithFormat:@"None of these has the code %@.", text] ]);
        });
    }]];
    LBAddChoices(sheet, places, chosen);
    [over presentViewController:sheet animated:YES completion:nil];
}

void LBPrintLabel(UIViewController *over, UITableViewCell *cell, LBStockPhone *phone, NSManagedObject<LBLabelled> *thing, void (^done)(void)) {
    NSArray<Printer *> *printers = thing.lb_labelCatalog.lb_printers;
    if (!printers.count) {
        return LBTell(over, @"No Printer", @[ @"A printer is set up on the desktop, on the catalog's Printers page: it comes here as the phone syncs." ]);
    }
    void (^on)(Printer *) = ^(Printer *printer) {
        NSArray *problems = nil;
        BOOL printed = [phone printLabelsOf:@[ thing ] on:printer problems:&problems];
        done();
        LBTell(over, printed ? @"Printed" : @"Not Printed", printed ? @[ @"Stick it on, then scan it from Overview, Labels to Stick On." ] : problems ?: @[]);
    };
    if (printers.count == 1) return on(printers[0]);
    LBOfferChoices(over, cell, @"Print On", printers, on);
}

static UIBarButtonItem *LBScanButton(id target) {
    UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"barcode.viewfinder"]
                                                             style:UIBarButtonItemStylePlain target:target action:@selector(scan:)];
    scan.accessibilityLabel = @"Scan a Label";
    return scan;
}

#pragma mark - The locations

@implementation LBStockLocationsViewController {
    LBStockPhone *_phone;
    NSArray<Location *> *_locations;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _phone = phone;
        _locations = [phone locations];
        self.title = @"Locations";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification object:phone.store];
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

- (void)reload {
    _locations = [_phone locations];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Location *location in _locations) [rows addObject:[NSString stringWithFormat:@"%@: %@", location.lbTitle, location.lbLabelState]];
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_locations.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    Location *location = _locations[(NSUInteger)indexPath.row];
    return LBOpeningCell(LBValueCell(location.lbTitle, location.lbLabelState));
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UIViewController *screen = [[LBStockLocationViewController alloc] initWithLocation:_locations[(NSUInteger)indexPath.row] phone:_phone];
    [self.navigationController pushViewController:screen animated:YES];
}

@end

#pragma mark - A location

@implementation LBStockLocationViewController {
    LBStockPhone *_phone;
    NSArray<Holding *> *_held;
}

- (instancetype)initWithLocation:(Location *)location phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _location = location;
        _phone = phone;
        _held = [phone holdingsAt:location];
        self.title = location.locationName;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification object:phone.store];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reload {
    /* Removed elsewhere: nothing left to show. */
    if (_location.isDeleted || !_location.managedObjectContext) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    _held = [_phone holdingsAt:_location];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSArray<NSString *> *> *)rows {
    return @[ @[ @"Where", _location.lbTitle ?: @"" ], @[ @"Code", _location.assetTag ?: @"None yet" ],
              @[ @"Label", _location.label ? _location.lbLabelState : @"Not printed" ] ];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *row in [self rows]) [rows addObject:[row componentsJoinedByString:@": "]];
    return rows;
}

- (NSArray<NSString *> *)heldRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Holding *holding in _held) [rows addObject:[NSString stringWithFormat:@"%@: %@", holding.stockItem.lbTitle, holding.quantity ?: @0]];
    return rows;
}

- (BOOL)takeCode:(NSString *)code problems:(NSArray<NSString *> **)problems {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length) return NO;
    _location.assetTag = read;
    if ([_phone saveProblems:problems]) return YES;
    [_phone.store.context rollback];
    return NO;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 2 ? @"Held Here" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"Printing gives it a code where it has none. A code already on the shelf can be scanned instead.";
    return section == 2 && !_held.count ? @"Nothing." : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)[self rows].count : section == 1 ? 2 : (NSInteger)_held.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    if (indexPath.section == 0) return LBValueCell([self rows][row][0], [self rows][row][1]);
    if (indexPath.section == 1) return LBActionCell(row == 0 ? @"Print Label" : @"Scan the Code on It…", YES);
    Holding *holding = _held[row];
    return LBOpeningCell(LBValueCell(holding.stockItem.lbTitle, (holding.quantity ?: [NSDecimalNumber zero]).stringValue));
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak LBStockLocationViewController *weakSelf = self;
    if (indexPath.section == 2) {
        UIViewController *item = [[LBStockItemViewController alloc] initWithItem:_held[(NSUInteger)indexPath.row].stockItem phone:_phone];
        [self.navigationController pushViewController:item animated:YES];
    } else if (indexPath.section == 1 && indexPath.row == 0) {
        LBPrintLabel(self, [tableView cellForRowAtIndexPath:indexPath], _phone, _location, ^{ [weakSelf reload]; });
    } else if (indexPath.section == 1) {
        LBPresentScanner(self, ^(NSString *text) {
            LBStockLocationViewController *page = weakSelf;
            NSArray *problems = nil;
            if (page && ![page takeCode:text problems:&problems]) LBTell(page, @"Not Saved", problems ?: @[]);
            [page reload];
        });
    }
}

@end

#pragma mark - Labels to stick on

@interface LBStockLabelsViewController ()
@property (nonatomic, readwrite, copy) NSString *lastSaid;
@end

@implementation LBStockLabelsViewController {
    LBStockPhone *_phone;
    NSArray<Label *> *_labels;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _labels = [phone labelsToStickOn];
        self.title = @"Labels to Stick On";
        self.navigationItem.rightBarButtonItem = LBScanButton(self);
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification object:phone.store];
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

- (void)reload {
    _labels = [_phone labelsToStickOn];
    self.navigationItem.rightBarButtonItem.enabled = _labels.count > 0;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Label *label in _labels) [rows addObject:[NSString stringWithFormat:@"%@: %@", label.lbTitle, label.lbCode]];
    return rows;
}

- (IBAction)scan:(id)sender {
    __weak LBStockLabelsViewController *weakSelf = self;
    LBPresentScanner(self, ^(NSString *text) {
        LBStockLabelsViewController *page = weakSelf;
        if ([page scanned:text]) {
            if (page->_labels.count) [page scan:nil];
        } else if (page) {
            LBTell(page, @"Not Ticked Off", @[ page.lastSaid ?: @"" ]);
        }
    });
}

- (BOOL)scanned:(NSString *)code {
    NSArray *problems = nil;
    BOOL stuck = [_phone stuckOnCoded:code problems:&problems];
    self.lastSaid = stuck ? nil : [problems componentsJoinedByString:@"\n"];
    [self reload];
    return stuck;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _labels.count ? @"Stick each one on, then scan it there: it is ticked off." : @"None: every label printed is stuck on.";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_labels.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    Label *label = _labels[(NSUInteger)indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = label.lbTitle;
    cell.detailTextLabel.text = label.lbDetail.length ? [NSString stringWithFormat:@"%@ · %@", label.lbDetail, label.lbCode] : label.lbCode;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

@end
