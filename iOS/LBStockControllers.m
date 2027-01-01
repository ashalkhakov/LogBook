#import "LBStockControllers.h"
#import "LBSyncStatus.h"
#import "LBDisplay.h"
#import "LBiOSControllers.h"
#import "LBFormRows.h"
#import "LBAreasPhone.h"
#import "LBLabelsPhone.h"
#import "StockUnit+CoreDataClass.h"

static NSString *LBNumber(NSDecimalNumber *number) {
    return number ? number.stringValue : @"0";
}

/* Each object's title offered in a sheet over the cell; the one chosen
   given to the target's action (with the object). */
static void LBOffer(UIViewController *over, UITableViewCell *cell, NSString *title, NSArray *objects, id target, SEL action) {
    LBOfferChoices(over, cell, title, objects, ^(id object) {
        ((void (*)(id, SEL, id))[target methodForSelector:action])(target, action, object);
    });
}

/* The same of places, whose labels may be scanned instead. */
static void LBOfferPlace(UIViewController *over, UITableViewCell *cell, NSString *title, NSArray *places, LBStockPhone *phone, id target, SEL action) {
    LBOfferPlaces(over, cell, title, places, phone, ^(id place) {
        ((void (*)(id, SEL, id))[target methodForSelector:action])(target, action, place);
    });
}

#pragma mark - The tabs

@implementation LBStockTabBarController

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _phone = phone;
        NSArray *tabs = @[ @[ [[LBStockItemsViewController alloc] initWithStockPhone:phone], @"Items", @"shippingbox" ],
                           @[ [[LBStockOrdersViewController alloc] initWithStockPhone:phone], @"Orders", @"doc.text" ],
                           @[ [[LBStockOverviewViewController alloc] initWithStockPhone:phone], @"Overview", @"chart.bar" ],
                           @[ [[LBStockSettingsViewController alloc] initWithStockPhone:phone], @"Settings", @"gearshape" ] ];
        NSMutableArray *controllers = [NSMutableArray array];
        for (NSUInteger i = 0; i < tabs.count; i++) {
            UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:tabs[i][0]];
            navigation.tabBarItem = [[UITabBarItem alloc] initWithTitle:tabs[i][1] image:[UIImage systemImageNamed:tabs[i][2]] tag:(NSInteger)i];
            [controllers addObject:navigation];
        }
        self.viewControllers = controllers;
    }
    return self;
}

- (UIViewController *)tabNamed:(NSString *)title {
    for (UINavigationController *navigation in self.viewControllers) {
        if ([navigation.tabBarItem.title isEqualToString:title]) return navigation.viewControllers.firstObject;
    }
    return nil;
}

@end

#pragma mark - Items

@interface LBStockItemsViewController ()
@property (nonatomic, readonly) LBStockPhone *phone;
@property (nonatomic, readwrite, copy) NSString *lastSaid;
@end

@implementation LBStockItemsViewController {
    NSArray<StockItem *> *_items;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _phone = phone;
        _searchText = @"";
        self.title = @"Items";
        UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(add:)];
        UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"barcode.viewfinder"]
                                                                 style:UIBarButtonItemStylePlain target:self action:@selector(scan:)];
        scan.accessibilityLabel = @"Scan a Code";
        self.navigationItem.rightBarButtonItems = @[ add, scan ];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UISearchBar *search = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 56)];
    search.placeholder = @"Name, SKU, serial number or code";
    search.delegate = self;
    self.tableView.tableHeaderView = search;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    _items = [_phone itemsMatching:_searchText];
    self.navigationItem.title = _phone.catalog.lbTitle ?: @"Items";
    [self lb_showSyncStatus:_phone.store];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (void)setSearchText:(NSString *)text {
    _searchText = [text copy] ?: @"";
    [self reload];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
    self.searchText = text;
}

- (NSArray<StockItem *> *)shownItems {
    return _items;
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (StockItem *item in _items) [rows addObject:[NSString stringWithFormat:@"%@ %@: %@", item.sku ?: @"", item.lbTitle, LBNumber(item.totalQuantity)]];
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    StockItem *item = _items[(NSUInteger)indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = item.lbTitle;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ on hand", item.sku ?: @"", LBNumber(item.totalQuantity)];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self openItem:_items[(NSUInteger)indexPath.row]];
}

- (void)add:(id)sender {
    [self addItem];
}

- (LBStockItemViewController *)addItem {
    if (!_phone.catalog) {
        LBTell(self, @"No Catalog", @[ @"A catalog is set up on the desktop: it comes here as the phone syncs." ]);
        return nil;
    }
    return [self openItem:[_phone newItem]];
}

- (IBAction)scan:(id)sender {
    __weak LBStockItemsViewController *weakSelf = self;
    LBPresentScanner(self, ^(NSString *text) { [weakSelf scanned:text]; });
}

- (UIViewController *)scanned:(NSString *)code {
    self.lastSaid = nil;
    NSManagedObjectContext *context = _phone.store.context;
    NSArray *found = [StockUnit lb_coded:code inContext:context];
    if (!found.count) found = [Location lb_coded:code inContext:context];
    if (!found.count) found = [StockItem lb_coded:code inContext:context];
    if (found.count == 1) return [self openFound:found.firstObject];
    if (found.count) {
        LBOffer(self, nil, [NSString stringWithFormat:@"%@: which?", code], found, self, @selector(openFound:));
        return nil;
    }
    self.lastSaid = [NSString stringWithFormat:@"No unit, location or item has the code %@.", code];
    if (!NSClassFromString(@"XCTestCase")) LBTell(self, @"Not Found", @[ self.lastSaid ]);
    return nil;
}

- (UIViewController *)openFound:(NSManagedObject *)found {
    if ([found isKindOfClass:[StockItem class]]) return [self openItem:(StockItem *)found];
    UIViewController *screen = [found isKindOfClass:[Location class]]
        ? [[LBStockLocationViewController alloc] initWithLocation:(Location *)found phone:_phone]
        : [[LBStockUnitViewController alloc] initWithUnit:(StockUnit *)found phone:_phone];
    [self.navigationController pushViewController:screen animated:NO];
    return screen;
}

- (LBStockItemViewController *)openItem:(StockItem *)item {
    LBStockItemViewController *screen = [[LBStockItemViewController alloc] initWithItem:item phone:_phone];
    [self.navigationController pushViewController:screen animated:NO];
    return screen;
}

@end

#pragma mark - An item

typedef NS_ENUM(NSInteger, LBItemSection) {
    LBItemSectionDetails,
    LBItemSectionQuantities,
    LBItemSectionStock,
    LBItemSectionUnits,
    LBItemSectionHoldings,
    LBItemSectionMoves,
};

@implementation LBStockItemViewController {
    LBStockPhone *_phone;
    NSArray<Holding *> *_holdings;
    NSArray<Move *> *_moves;
    NSArray<StockUnit *> *_units;
}

/* Its fields: title, key, whether a number. */
static NSArray<NSArray *> *LBItemFields(void) {
    return @[ @[ @"Name", @"itemName", @NO ], @[ @"SKU", @"sku", @NO ], @[ @"Description", @"descriptionValue", @NO ],
              @[ @"Price", @"priceAmount", @YES ], @[ @"Unit cost", @"unitCostAmount", @YES ], @[ @"Note", @"note", @NO ] ];
}

- (instancetype)initWithItem:(StockItem *)item phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _item = item;
        _phone = phone;
        self.title = item.lbTitle;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self
                                                                                               action:@selector(save:)];
        if (item.isInserted) {
            self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                                  action:@selector(cancel:)];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reload {
    if (_item.isDeleted || !_item.managedObjectContext) return;
    _holdings = _item.isInserted ? @[] : [_phone holdingsOf:_item];
    _moves = _item.isInserted ? @[] : [_phone movesOf:_item];
    _units = _item.isInserted ? @[] : [_phone unitsOf:_item];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)fieldTitles {
    return [LBItemFields() valueForKey:@"firstObject"];
}

- (BOOL)enter:(NSString *)text intoField:(NSString *)title {
    for (NSArray *field in LBItemFields()) {
        if (![field[0] isEqualToString:title]) continue;
        if ([field[2] boolValue]) {
            NSDecimalNumber *number = LBNumberOf(text);
            if (text.length && !number) return NO;
            [_item setValue:number forKey:field[1]];
        } else {
            [_item setValue:text.length ? text : nil forKey:field[1]];
        }
        return YES;
    }
    return NO;
}

- (BOOL)saveProblems:(NSArray<NSString *> **)problems {
    [self.view endEditing:YES];
    if (![_phone saveProblems:problems]) return NO;
    self.title = _item.lbTitle;
    self.navigationItem.leftBarButtonItem = nil;
    [self reload];
    return YES;
}

- (IBAction)save:(id)sender {
    NSArray *problems = nil;
    if (![self saveProblems:&problems]) LBTell(self, @"Not Saved", problems ?: @[]);
}

- (void)cancel:(id)sender {
    [_phone.store.context rollback];
    [self.navigationController popViewControllerAnimated:YES];
}

- (NSArray<NSString *> *)quantityRows {
    return @[ [NSString stringWithFormat:@"On hand: %@", LBNumber(_item.totalQuantity)],
              [NSString stringWithFormat:@"Available: %@", LBNumber(_item.available)],
              [NSString stringWithFormat:@"Committed: %@", LBNumber(_item.committed)],
              [NSString stringWithFormat:@"Incoming: %@", LBNumber(_item.incoming)] ];
}

- (NSArray<NSString *> *)holdingRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Holding *holding in _holdings) [rows addObject:[NSString stringWithFormat:@"%@: %@", holding.lbLocationTitle, LBNumber(holding.quantity)]];
    return rows;
}

- (NSArray<NSString *> *)moveRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (Move *move in _moves) [rows addObject:[NSString stringWithFormat:@"%@: %@", move.lbWhat, LBNumber(move.moved)]];
    return rows;
}

- (BOOL)adjust:(NSString *)quantity at:(Location *)location reason:(NSString *)reason problems:(NSArray<NSString *> **)problems {
    NSDecimalNumber *number = LBNumberOf(quantity);
    if (!number || !location) {
        if (problems) *problems = @[ number ? @"Choose where." : @"Say how many: a number." ];
        return NO;
    }
    if (![_phone adjust:_item by:number at:location reason:reason problems:problems]) return NO;
    [self reload];
    return YES;
}

- (BOOL)transfer:(NSString *)quantity from:(Location *)from to:(Location *)to problems:(NSArray<NSString *> **)problems {
    NSDecimalNumber *number = LBNumberOf(quantity);
    if (!number || !from || !to) {
        if (problems) *problems = @[ number ? @"Choose where from, and where to." : @"Say how many: a number." ];
        return NO;
    }
    if (![_phone transfer:_item quantity:number from:from to:to problems:problems]) return NO;
    [self reload];
    return YES;
}

#pragma mark Its table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _item.isInserted ? 1 : 6;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[ @"Item", @"Quantities", @"Stock", @"Units", @"Held at", @"Moves" ][(NSUInteger)section];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ((LBItemSection)section) {
        case LBItemSectionDetails: return (NSInteger)LBItemFields().count;
        case LBItemSectionQuantities: return 4;
        case LBItemSectionStock: return 2;
        case LBItemSectionUnits: return (NSInteger)_units.count + 1;
        case LBItemSectionHoldings: return (NSInteger)_holdings.count;
        case LBItemSectionMoves: return (NSInteger)MIN(_moves.count, 20u);
    }
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    switch ((LBItemSection)indexPath.section) {
        case LBItemSectionDetails: {
            NSArray *field = LBItemFields()[row];
            UITableViewCell *cell = LBValueCell(field[0], @"");
            UITextField *text = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 200, 30)];
            text.textAlignment = NSTextAlignmentRight;
            id value = [_item valueForKey:field[1]];
            text.text = [value isKindOfClass:[NSDecimalNumber class]] ? [value stringValue] : value;
            text.keyboardType = [field[2] boolValue] ? UIKeyboardTypeDecimalPad : UIKeyboardTypeDefault;
            text.tag = (NSInteger)row;
            text.delegate = self;
            [text addTarget:self action:@selector(typed:) forControlEvents:UIControlEventEditingChanged];
            cell.accessoryView = text;
            return cell;
        }
        case LBItemSectionQuantities: {
            NSArray *parts = [[self quantityRows][row] componentsSeparatedByString:@": "];
            return LBValueCell(parts[0], parts[1]);
        }
        case LBItemSectionStock:
            return LBActionCell(row == 0 ? @"Adjust…" : @"Transfer…", YES);
        case LBItemSectionUnits: {
            if (row >= _units.count) return LBActionCell(@"Add Unit…", YES);
            StockUnit *unit = _units[row];
            return LBOpeningCell(LBValueCell(unit.lbCode.length ? unit.lbCode : @"No serial number", unit.lbWhereTitle));
        }
        case LBItemSectionHoldings: {
            Holding *holding = _holdings[row];
            return LBOpeningCell(LBValueCell(holding.lbLocationTitle, LBNumber(holding.quantity)));
        }
        case LBItemSectionMoves: {
            Move *move = _moves[row];
            UITableViewCell *cell = LBOpeningCell(LBValueCell(move.lbWhat, LBNumber(move.moved)));
            cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
            return cell;
        }
    }
    return LBValueCell(@"", @"");
}

- (void)typed:(UITextField *)field {
    [self enter:field.text intoField:LBItemFields()[(NSUInteger)field.tag][0]];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSUInteger row = (NSUInteger)indexPath.row;
    if (indexPath.section == LBItemSectionUnits) {
        [self openUnit:row < _units.count ? _units[row] : nil];
        return;
    }
    if (indexPath.section == LBItemSectionHoldings) {
        [self openHoldingAt:row];
        return;
    }
    if (indexPath.section == LBItemSectionMoves) {
        [self openMoveAt:row];
        return;
    }
    if (indexPath.section != LBItemSectionStock) return;
    LBStockMoveViewController *move = [[LBStockMoveViewController alloc] initWithItemController:self transfer:indexPath.row == 1];
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:move] animated:YES completion:nil];
}

- (NSArray<NSString *> *)unitRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (StockUnit *unit in _units) [rows addObject:[NSString stringWithFormat:@"%@: %@", unit.lbCode, unit.lbWhereTitle]];
    return rows;
}

- (LBStockUnitViewController *)openUnit:(StockUnit *)unit {
    /* The item's own changes first: the unit's page saves, or lets go,
       what is unsaved. */
    NSArray *problems = nil;
    if (_phone.store.context.hasChanges && ![self saveProblems:&problems]) {
        LBTell(self, @"Not Saved", problems ?: @[]);
        return nil;
    }
    LBStockUnitViewController *screen = [[LBStockUnitViewController alloc] initWithUnit:unit ?: [_item lb_newUnitWithSerial:nil] phone:_phone];
    [self.navigationController pushViewController:screen animated:YES];
    return screen;
}

- (UIViewController *)openHoldingAt:(NSUInteger)row {
    if (row >= _holdings.count) return nil;
    UIViewController *screen = [[LBStockHoldingViewController alloc] initWithHolding:_holdings[row] phone:_phone];
    [self.navigationController pushViewController:screen animated:YES];
    return screen;
}

- (UIViewController *)openMoveAt:(NSUInteger)row {
    if (row >= _moves.count) return nil;
    UIViewController *screen = LBStockScreenOfMove(_moves[row], _phone);
    [self.navigationController pushViewController:screen animated:YES];
    return screen;
}

- (LBStockPhone *)phone {
    return _phone;
}

@end

#pragma mark - A unit

/* Its fields: title, key. */
static NSArray<NSArray<NSString *> *> *LBUnitFields(void) {
    return @[ @[ @"Serial number", @"serialNumber" ], @[ @"Tag (QR)", @"assetTag" ], @[ @"Note", @"note" ] ];
}

@implementation LBStockUnitViewController {
    LBStockPhone *_phone;
    LBFormRows *_rows;
}

- (instancetype)initWithUnit:(StockUnit *)unit phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _unit = unit;
        _phone = phone;
        _rows = [[LBFormRows alloc] initWithForm:nil];
        _rows.object = unit;
        for (NSArray<NSString *> *field in LBUnitFields()) [_rows addField:field[1] title:field[0]];
        self.title = unit.isInserted ? @"New Unit" : unit.lbCode.length ? unit.lbCode : @"Unit";
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self
                                                                                               action:@selector(save:)];
        if (unit.isInserted) {
            self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                                  action:@selector(cancel:)];
        }
    }
    return self;
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"Item: %@", _unit.stockItem.lbTitle]];
    [rows addObject:[NSString stringWithFormat:@"Where: %@", _unit.lbWhereTitle]];
    [rows addObject:[NSString stringWithFormat:@"Label: %@", [self labelText]]];
    for (NSArray<NSString *> *field in LBUnitFields()) [rows addObject:[NSString stringWithFormat:@"%@: %@", field[0], [_unit valueForKey:field[1]] ?: @""]];
    return rows;
}

- (NSString *)labelText {
    return _unit.label ? _unit.lbLabelState : @"Not printed";
}

- (BOOL)enter:(NSString *)text intoField:(NSString *)title {
    for (NSArray<NSString *> *field in LBUnitFields()) {
        if (![field[0] isEqualToString:title]) continue;
        NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [_unit setValue:trimmed.length ? trimmed : nil forKey:field[1]];
        return YES;
    }
    return NO;
}

- (BOOL)saveProblems:(NSArray<NSString *> **)problems {
    [self.view endEditing:YES];
    /* One of those in stock already, where it can only be that. */
    [_unit.stockItem lb_placeUnitsBy:_phone.store.user at:LBNow()];
    NSError *error = nil;
    BOOL saved = [_phone.store save:&error];
    /* What a field breaks said at it; the rest, for an alert. */
    NSArray *rest = [_rows showRefusal:saved ? nil : error in:self.isViewLoaded ? self.tableView : nil section:1];
    if (problems) *problems = rest;
    if (!saved) return NO;
    self.title = _unit.lbCode.length ? _unit.lbCode : @"Unit";
    self.navigationItem.leftBarButtonItem = nil;
    [self.tableView reloadData];
    return YES;
}

- (IBAction)save:(id)sender {
    NSArray *problems = nil;
    if (![self saveProblems:&problems] && problems.count) LBTell(self, @"Not Saved", problems);
}

- (void)cancel:(id)sender {
    [_phone.store.context rollback];
    [self.navigationController popViewControllerAnimated:YES];
}

/* Left with the back button: what was typed and not saved let go. */
- (void)didMoveToParentViewController:(UIViewController *)parent {
    [super didMoveToParentViewController:parent];
    if (!parent && _unit.managedObjectContext.hasChanges && _unit.hasChanges) [_phone.store.context rollback];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 2 ? @"Scan reads a QR code or a bar code into the field; then Save. Printing saves it, and gives it a tag where it has none." : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 1 ? _rows.count : 3;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        if (indexPath.row == 0) return LBOpeningCell(LBValueCell(@"Item", _unit.stockItem.lbTitle));
        return indexPath.row == 1 ? LBValueCell(@"Where", _unit.lbWhereTitle) : LBValueCell(@"Label", [self labelText]);
    }
    if (indexPath.section == 2) return LBActionCell(@[ @"Scan Serial Number…", @"Scan Tag…", @"Print Label" ][(NSUInteger)indexPath.row], YES);
    BOOL note = NO;
    NSUInteger index = [_rows fieldAt:indexPath.row note:&note];
    if (note) return [_rows noteCellAt:indexPath.row];
    NSArray<NSString *> *field = LBUnitFields()[index];
    UITableViewCell *cell = LBFieldCell(field[0], [_unit valueForKey:field[1]], nil, UIKeyboardTypeDefault, (NSInteger)index, self);
    [_rows styleTitleOf:cell field:index];
    return cell;
}

- (void)fieldChanged:(UITextField *)field {
    [self enter:field.text intoField:LBUnitFields()[(NSUInteger)field.tag][0]];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 0) {
        /* Back to the item's page where it came from it; else one opened. */
        for (UIViewController *below in self.navigationController.viewControllers) {
            if ([below isKindOfClass:[LBStockItemViewController class]] && ((LBStockItemViewController *)below).item == _unit.stockItem) {
                [self.navigationController popToViewController:below animated:YES];
                return;
            }
        }
        [self.navigationController pushViewController:[[LBStockItemViewController alloc] initWithItem:_unit.stockItem phone:_phone] animated:YES];
    } else if (indexPath.section == 2 && indexPath.row == 2) {
        NSArray *problems = nil;
        if (![self saveProblems:&problems]) {
            if (problems.count) LBTell(self, @"Not Saved", problems);
            return;
        }
        __weak LBStockUnitViewController *weakSelf = self;
        LBPrintLabel(self, [tableView cellForRowAtIndexPath:indexPath], _phone.store, _unit, ^{ [weakSelf.tableView reloadData]; });
    } else if (indexPath.section == 2 && indexPath.row == 1 && !_unit.isInserted) {
        __weak LBStockUnitViewController *weakSelf = self;
        LBScanCodeOnto(self, _phone.store, _unit, ^{ [weakSelf.tableView reloadData]; });
    } else if (indexPath.section == 2) {
        NSString *title = LBUnitFields()[(NSUInteger)indexPath.row][0];
        __weak LBStockUnitViewController *weakSelf = self;
        LBPresentScanner(self, ^(NSString *text) {
            [weakSelf enter:text intoField:title];
            [weakSelf.tableView reloadData];
        });
    }
}

@end

#pragma mark - A holding, and a move

/* The order a move is of: its receipt's or line's purchase, its
   shipment's or line's sale. */
static NSManagedObject *LBOrderOfMove(Move *move) {
    return move.receipt.purchaseOrder ?: move.purchaseLine.purchaseOrder ?: move.shipment.saleOrder ?: move.saleLine.saleOrder;
}

UIViewController *LBStockScreenOfMove(Move *move, LBStockPhone *phone) {
    NSManagedObject *order = LBOrderOfMove(move);
    if (order) return [[LBStockOrderViewController alloc] initWithOrder:order phone:phone];
    return [[LBStockMoveDetailViewController alloc] initWithMove:move phone:phone];
}

@implementation LBStockHoldingViewController {
    LBStockPhone *_phone;
}

- (instancetype)initWithHolding:(Holding *)holding phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _holding = holding;
        _phone = phone;
        self.title = holding.lbLocationTitle;
        NSMutableArray *there = [NSMutableArray array];
        for (Move *move in [phone movesOf:holding.stockItem]) {
            if (move.source == holding.location || move.destination == holding.location) [there addObject:move];
        }
        _moves = [there copy];
    }
    return self;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? _holding.stockItem.lbTitle : @"Moves";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : (NSInteger)_moves.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return LBValueCell(@"Held here", LBNumber(_holding.quantity));
    Move *move = _moves[(NSUInteger)indexPath.row];
    BOOL in = move.destination == _holding.location;
    NSString *detail = [NSString stringWithFormat:@"%@%@", in ? @"+" : @"−", LBNumber(move.moved)];
    UITableViewCell *cell = LBOpeningCell(LBValueCell(move.lbWhat, detail));
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    [self.navigationController pushViewController:LBStockScreenOfMove(_moves[(NSUInteger)indexPath.row], _phone) animated:YES];
}

@end

@implementation LBStockMoveDetailViewController {
    LBStockPhone *_phone;
}

- (instancetype)initWithMove:(Move *)move phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _move = move;
        _phone = phone;
        _order = LBOrderOfMove(move);
        self.title = move.lbWhat;
    }
    return self;
}

- (NSArray<NSString *> *)detailRows {
    Move *move = _move;
    NSMutableArray *rows = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"What: %@", move.lbWhat]];
    if (move.moment) {
        [rows addObject:[NSString stringWithFormat:@"When: %@", [NSDateFormatter localizedStringFromDate:move.moment dateStyle:NSDateFormatterMediumStyle
                                                                                               timeStyle:NSDateFormatterShortStyle]]];
    }
    [rows addObject:[NSString stringWithFormat:@"Moved: %@", LBNumber(move.moved)]];
    if (move.source) [rows addObject:[NSString stringWithFormat:@"From: %@", move.source.lbTitle]];
    if (move.destination) [rows addObject:[NSString stringWithFormat:@"To: %@", move.destination.lbTitle]];
    if (move.stockUnit.serialNumber.length) [rows addObject:[NSString stringWithFormat:@"Unit: %@", move.stockUnit.serialNumber]];
    if (move.stockTransfer.transferState.length) [rows addObject:[NSString stringWithFormat:@"Transfer: %@", move.stockTransfer.transferState]];
    NSString *who = move.user.personName.length ? move.user.personName : move.user.email;
    if (who.length) [rows addObject:[NSString stringWithFormat:@"By: %@", who]];
    if (move.note.length) [rows addObject:[NSString stringWithFormat:@"Note: %@", move.note]];
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _order ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)[self detailRows].count : 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1) return LBOpeningCell(LBValueCell(@"Its order", [_order valueForKey:@"lb_number"] ?: @""));
    NSString *row = [self detailRows][(NSUInteger)indexPath.row];
    NSRange colon = [row rangeOfString:@": "];
    return LBValueCell([row substringToIndex:colon.location], [row substringFromIndex:NSMaxRange(colon)]);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1 || !_order) return;
    [self.navigationController pushViewController:[[LBStockOrderViewController alloc] initWithOrder:_order phone:_phone] animated:YES];
}

@end

#pragma mark - Moving an item's stock

@implementation LBStockMoveViewController {
    __weak LBStockItemViewController *_item;
    BOOL _transfer;
    NSString *_quantity;
    Location *_at, *_to;
    NSString *_reason;
    NSArray<Location *> *_locations;
    LBFormRows *_rows;
}

- (instancetype)initWithItemController:(LBStockItemViewController *)item transfer:(BOOL)transfer {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _item = item;
        _transfer = transfer;
        _reason = @"Found";
        _locations = [item.phone locations];
        _at = _locations.firstObject;
        _to = _locations.count > 1 ? _locations[1] : nil;
        /* A transfer as its form (RequestTransfer) has it; an adjustment
           as the move it makes. */
        _rows = [[LBFormRows alloc] initWithForm:transfer ? @"RequestTransfer" : nil];
        NSArray<NSString *> *elements = transfer ? @[ @"transferQuantity", @"transferFrom", @"transferTo" ] : @[ @"moved", @"destination", @"adjustmentReason" ];
        NSArray<NSString *> *titles = transfer ? @[ @"Quantity", @"From", @"To" ] : @[ @"Quantity (less than none: out)", @"At", @"Reason" ];
        for (NSUInteger i = 0; i < elements.count; i++) [_rows addField:elements[i] title:titles[i]];
        self.title = transfer ? @"Transfer" : @"Adjust";
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self
                                                                                              action:@selector(cancel:)];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self
                                                                                               action:@selector(done:)];
    }
    return self;
}

- (LBFormRows *)formRows {
    return _rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return [_rows noteCellAt:indexPath.row];
    UITableViewCell *cell;
    if (field == 0) {
        cell = LBValueCell(@"", nil);
        UITextField *text = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 120, 30)];
        text.textAlignment = NSTextAlignmentRight;
        text.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        text.text = _quantity;
        text.delegate = self;
        [text addTarget:self action:@selector(typed:) forControlEvents:UIControlEventEditingChanged];
        cell.accessoryView = text;
    } else {
        NSString *detail = field == 1 ? _at.lbTitle : _transfer ? _to.lbTitle : _reason;
        cell = LBOpeningCell(LBValueCell(@"", detail ?: @"Choose"));
    }
    [_rows styleTitleOf:cell field:field];
    return cell;
}

- (void)typed:(UITextField *)field {
    _quantity = field.text;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    BOOL note = NO;
    NSUInteger field = [_rows fieldAt:indexPath.row note:&note];
    if (note) return;
    if (field == 1) LBOfferPlace(self, cell, _transfer ? @"From" : @"At", _locations, _item.phone, self, @selector(chooseAt:));
    else if (field == 2 && _transfer) LBOfferPlace(self, cell, @"To", _locations, _item.phone, self, @selector(chooseTo:));
    else if (field == 2) LBOffer(self, cell, @"Why", @[ @"Opening", @"Found", @"Damaged", @"Lost", @"Expired", @"Other" ], self,
                                         @selector(chooseReason:));
}

- (void)chooseAt:(Location *)location {
    _at = location;
    [self.tableView reloadData];
}

- (void)chooseTo:(Location *)location {
    _to = location;
    [self.tableView reloadData];
}

- (void)chooseReason:(NSString *)reason {
    _reason = reason;
    [self.tableView reloadData];
}

- (void)cancel:(id)sender {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)done:(id)sender {
    [self.view endEditing:YES];
    NSArray<NSString *> *elements = _rows.elements;
    NSMutableDictionary *missing = [NSMutableDictionary dictionary];
    if (!LBNumberOf(_quantity)) missing[elements[0]] = @[ @"Say how many: a number." ];
    if (!_at) missing[elements[1]] = @[ _transfer ? @"Choose where from." : @"Choose where." ];
    if (_transfer && !_to) missing[elements[2]] = @[ @"Choose where to." ];
    [_rows showIssues:missing in:self.tableView section:0];
    if (missing.count) return;
    NSArray *problems = nil;
    BOOL moved = _transfer ? [_item transfer:_quantity from:_at to:_to problems:&problems]
                           : [_item adjust:_quantity at:_at reason:_reason problems:&problems];
    if (moved) [self dismissViewControllerAnimated:YES completion:nil];
    else LBTell(self, @"Not Moved", problems ?: @[]);
}

@end

#pragma mark - Orders

@implementation LBStockOrdersViewController {
    LBStockPhone *_phone;
    NSArray *_orders;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _phone = phone;
        _showsSales = YES;
        self.title = @"Orders";
        UISegmentedControl *kinds = [[UISegmentedControl alloc] initWithItems:@[ @"Sales", @"Purchases" ]];
        kinds.selectedSegmentIndex = 0;
        [kinds addTarget:self action:@selector(kindChosen:) forControlEvents:UIControlEventValueChanged];
        self.navigationItem.titleView = kinds;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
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

- (void)kindChosen:(UISegmentedControl *)kinds {
    self.showsSales = kinds.selectedSegmentIndex == 0;
}

- (void)setShowsSales:(BOOL)sales {
    _showsSales = sales;
    ((UISegmentedControl *)self.navigationItem.titleView).selectedSegmentIndex = sales ? 0 : 1;
    [self reload];
}

- (void)reload {
    _orders = _showsSales ? (NSArray *)[_phone saleOrders] : (NSArray *)[_phone purchaseOrders];
    [self lb_showSyncStatus:_phone.store];
    if (self.isViewLoaded) [self.tableView reloadData];
}

static NSString *LBPartyOf(NSManagedObject *order) {
    return [order respondsToSelector:@selector(lbParty)] ? [(id)order lbParty] : @"";
}

- (NSArray<NSString *> *)shownRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (id order in _orders) {
        NSString *filled = [order lbFilled];
        [rows addObject:[NSString stringWithFormat:@"%@ %@: %@%@", [order lb_number], LBPartyOf(order), [order orderState] ?: @"",
                                                   filled.length ? [@", " stringByAppendingString:filled] : @""]];
    }
    return rows;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_orders.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    id order = _orders[(NSUInteger)indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", [order lb_number], LBPartyOf(order)];
    NSString *filled = [order lbFilled];
    cell.detailTextLabel.text = filled.length ? [NSString stringWithFormat:@"%@, %@", [order orderState], filled] : [order orderState];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self openOrder:_orders[(NSUInteger)indexPath.row]];
}

- (LBStockOrderViewController *)openOrder:(NSManagedObject *)order {
    LBStockOrderViewController *screen = [[LBStockOrderViewController alloc] initWithOrder:order phone:_phone];
    [self.navigationController pushViewController:screen animated:NO];
    return screen;
}

@end

#pragma mark - An order

@implementation LBStockOrderViewController {
    LBStockPhone *_phone;
    BOOL _sale;
    NSArray *_lines;
    NSArray *_documents;
}

- (instancetype)initWithOrder:(NSManagedObject *)order phone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _order = order;
        _phone = phone;
        _sale = [order isKindOfClass:[SaleOrder class]];
        _moveAt = [phone locations].firstObject;
        self.title = [(id)order lb_number];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reload {
    NSSortDescriptor *inOrder = [NSSortDescriptor sortDescriptorWithKey:@"lbLineOrder" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)];
    NSSet *lines = [_order valueForKey:_sale ? @"saleLines" : @"purchaseLines"];
    _lines = [[lines.allObjects filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"isDeleted == NO"]] sortedArrayUsingDescriptors:@[ inOrder ]];
    NSSet *documents = [_order valueForKey:_sale ? @"shipments" : @"receipts"];
    _documents = [documents.allObjects sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"runningNumber" ascending:NO] ]];
    [self lb_showSyncStatus:_phone.store];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray *)lines {
    return _lines;
}

- (NSString *)rowOf:(id)line {
    NSDecimalNumber *done = [line valueForKey:_sale ? @"shippedQuantity" : @"receivedQuantity"];
    return [NSString stringWithFormat:@"%@: %@, %@ %@", [line stockItem].lbTitle, LBNumber([line quantity]), _sale ? @"shipped" : @"received",
                                      LBNumber(done)];
}

- (NSArray<NSString *> *)lineRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (id line in _lines) [rows addObject:[self rowOf:line]];
    return rows;
}

- (BOOL)move:(NSDictionary<NSUUID *, NSDecimalNumber *> *)quantities problems:(NSArray<NSString *> **)problems {
    if (!_moveAt) {
        if (problems) *problems = @[ @"Choose where." ];
        return NO;
    }
    BOOL moved = _sale ? [_phone ship:(SaleOrder *)_order lines:quantities from:_moveAt problems:problems]
                       : [_phone receive:(PurchaseOrder *)_order lines:quantities at:_moveAt problems:problems];
    [self reload];
    return moved;
}

- (BOOL)mayConfirm {
    return [[(id)_order orderState] isEqualToString:LBOrderDraft];
}

/* Whether its lines may be shipped (received) now: its own to say. */
- (BOOL)mayMove {
    return _sale ? [(SaleOrder *)_order lb_mayBeShipped:NULL] : [(PurchaseOrder *)_order lb_mayBeReceived:NULL];
}

- (BOOL)confirmProblems:(NSArray<NSString *> **)problems {
    BOOL confirmed = [_phone confirm:_order problems:problems];
    [self reload];
    return confirmed;
}

- (BOOL)moveLine:(NSManagedObject *)line quantity:(NSString *)quantity problems:(NSArray<NSString *> **)problems {
    NSDecimalNumber *number = LBNumberOf(quantity);
    if (!number) {
        if (problems) *problems = @[ @"Say how many: a number." ];
        return NO;
    }
    return [self move:@{ [line valueForKey:@"id"]: number } problems:problems];
}

- (BOOL)moveAllProblems:(NSArray<NSString *> **)problems {
    NSMutableDictionary *quantities = [NSMutableDictionary dictionary];
    for (id line in _lines) {
        NSDecimalNumber *left = [line valueForKey:_sale ? @"backorderedQuantity" : @"outstandingQuantity"];
        if (!left || [left compare:[NSDecimalNumber zero]] != NSOrderedDescending) continue;
        if (_sale) {
            if ([line stockItem].isAPhantomKit) continue;
            NSDecimalNumber *held = [_moveAt lb_heldOf:[line stockItem]];
            if ([held compare:left] == NSOrderedAscending) left = held;
            if ([left compare:[NSDecimalNumber zero]] != NSOrderedDescending) continue;
        }
        quantities[[line valueForKey:@"id"]] = left;
    }
    if (!quantities.count) {
        if (problems) *problems = @[ _sale ? @"Nothing outstanding is held there." : @"Nothing is outstanding." ];
        return NO;
    }
    return [self move:quantities problems:problems];
}

#pragma mark Its table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[ @"Order", @"Lines", _sale ? @"Ship" : @"Receive", _sale ? @"Shipments" : @"Receipts" ][(NSUInteger)section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0 && self.mayConfirm) return _sale ? @"A draft: confirm it, then ship it." : @"A draft: confirm it, then receive it.";
    return section == 1 && self.mayMove ? (_sale ? @"Tap a line to ship some of it." : @"Tap a line to receive some of it.") : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [@[ @(self.mayConfirm ? 5 : 4), @(_lines.count), @2, @(_documents.count) ][(NSUInteger)section] integerValue];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    id order = _order;
    switch (indexPath.section) {
        case 0: {
            if (row == 4) return LBActionCell(@"Confirm the Order", YES);
            NSArray *rows = @[ @[ @"Number", [order lb_number] ], @[ _sale ? @"Customer" : @"Supplier", LBPartyOf(order) ],
                               @[ @"State", [order orderState] ?: @"" ], @[ @"Filled", [order lbFilled] ?: @"" ] ];
            return LBValueCell(rows[row][0], rows[row][1]);
        }
        case 1: {
            id line = _lines[row];
            NSDecimalNumber *done = [line valueForKey:_sale ? @"shippedQuantity" : @"receivedQuantity"];
            UITableViewCell *cell = LBValueCell([line stockItem].lbTitle,
                                                [NSString stringWithFormat:@"%@ of %@", LBNumber(done), LBNumber([line quantity])]);
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            return cell;
        }
        case 2: {
            if (row == 0) {
                UITableViewCell *cell = LBValueCell(_sale ? @"From" : @"At", _moveAt.lbTitle ?: @"Choose");
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                return cell;
            }
            return LBActionCell(_sale ? @"Ship All Outstanding" : @"Receive All Outstanding", self.mayMove);
        }
        default: {
            id document = _documents[row];
            NSDate *day = [document valueForKey:_sale ? @"shipped" : @"received"];
            return LBValueCell([NSString stringWithFormat:@"%d", [[document valueForKey:@"runningNumber"] intValue]],
                               [NSDateFormatter localizedStringFromDate:day dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle]);
        }
    }
}

- (void)chooseAt:(Location *)location {
    _moveAt = location;
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    NSArray *problems = nil;
    if (indexPath.section == 0 && indexPath.row == 4) {
        BOOL confirmed = [self confirmProblems:&problems];
        if (problems.count) LBTell(self, confirmed ? @"Confirmed, But" : @"Not Confirmed", problems);
    } else if (indexPath.section == 2 && indexPath.row == 0) {
        LBOfferPlace(self, cell, _sale ? @"Ship from" : @"Receive at", [_phone locations], _phone, self, @selector(chooseAt:));
    } else if (indexPath.section == 2) {
        if (![self moveAllProblems:&problems]) LBTell(self, _sale ? @"Not Shipped" : @"Not Received", problems ?: @[]);
    } else if (indexPath.section == 1) {
        id line = _lines[(NSUInteger)indexPath.row];
        UIAlertController *ask = [UIAlertController alertControllerWithTitle:[line stockItem].lbTitle message:@"How many?"
                                                              preferredStyle:UIAlertControllerStyleAlert];
        [ask addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeDecimalPad;
        }];
        __weak LBStockOrderViewController *weakSelf = self;
        __weak UIAlertController *weakAsk = ask;
        [ask addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [ask addAction:[UIAlertAction actionWithTitle:_sale ? @"Ship" : @"Receive" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSArray *refused = nil;
            if (![weakSelf moveLine:line quantity:weakAsk.textFields.firstObject.text problems:&refused]) {
                LBTell(weakSelf, @"Not Done", refused ?: @[]);
            }
        }]];
        [self presentViewController:ask animated:YES completion:nil];
    }
}

@end

#pragma mark - The overview

@implementation LBStockOverviewViewController {
    LBStockPhone *_phone;
    NSArray<NSArray<NSString *> *> *_figures;
    NSArray<ReorderRule *> *_due;
    NSArray<NSManagedObject *> *_open;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        self.title = @"Overview";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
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

- (void)reload {
    LBStockFigures *figures = [_phone figures];
    _figures = @[ @[ @"Items", [NSString stringWithFormat:@"%lu", (unsigned long)[_phone itemsMatching:nil].count] ],
                  @[ @"On hand", LBNumber(figures.quantity) ], @[ @"Value at price", figures.valueAtPrice ],
                  @[ @"Value at cost", figures.valueAtCost ], @[ @"Weight", figures.totals.weightText ],
                  @[ @"Volume", figures.totals.volumeText ] ];
    _due = [_phone rulesDue];
    _open = [_phone ordersOpen];
    [self lb_showSyncStatus:_phone.store];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)figureRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *figure in _figures) [rows addObject:[NSString stringWithFormat:@"%@: %@", figure[0], figure[1]]];
    return rows;
}

- (NSArray<NSString *> *)dueRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (ReorderRule *rule in _due) [rows addObject:[NSString stringWithFormat:@"%@ at %@", rule.stockItem.lbTitle, rule.warehouse.lbTitle]];
    return rows;
}

- (NSArray<NSString *> *)openRows {
    return [_open valueForKey:@"lb_number"];
}

- (LBStockCountViewController *)beginCount {
    LBStockCountViewController *count = [[LBStockCountViewController alloc] initWithStockPhone:_phone];
    [self.navigationController pushViewController:count animated:NO];
    return count;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[ @"At a Glance", @"Due for Reorder", @"Open Orders", @"Count", @"Locations and Labels" ][(NSUInteger)section];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [@[ @(_figures.count), @(_due.count), @(_open.count), @1, @2 ][(NSUInteger)section] integerValue];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    switch (indexPath.section) {
        case 0: return LBValueCell(_figures[row][0], _figures[row][1]);
        case 1: {
            ReorderRule *rule = _due[row];
            return LBValueCell(rule.stockItem.lbTitle, [NSString stringWithFormat:@"%@ available at %@", LBNumber(rule.stockItem.available),
                                                                                   rule.warehouse.lbTitle]);
        }
        case 2: {
            id order = _open[row];
            UITableViewCell *cell = LBValueCell([order lb_number], LBPartyOf(order));
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        case 3: return LBActionCell(@"Count Stock…", YES);
        default: {
            NSUInteger count = row == 0 ? [_phone locations].count : [_phone labelsToStickOn].count;
            return LBOpeningCell(LBValueCell(row == 0 ? @"Locations" : @"Labels to Stick On", [NSString stringWithFormat:@"%lu", (unsigned long)count]));
        }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2) {
        LBStockOrderViewController *order = [[LBStockOrderViewController alloc] initWithOrder:_open[(NSUInteger)indexPath.row] phone:_phone];
        [self.navigationController pushViewController:order animated:YES];
    } else if (indexPath.section == 3) {
        [self beginCount];
    } else if (indexPath.section == 4) {
        UIViewController *screen = indexPath.row == 0 ? [[LBStockLocationsViewController alloc] initWithStockPhone:_phone]
                                                      : [[LBStockLabelsViewController alloc] initWithStockPhone:_phone];
        [self.navigationController pushViewController:screen animated:YES];
    }
}

@end

#pragma mark - A count

@implementation LBPhoneCountRow
@end

@implementation LBStockCountViewController {
    LBStockPhone *_phone;
    /* An item found, chosen, its location to be. */
    StockItem *_pendingItem;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        _rows = @[];
        self.title = @"Count";
        self.countPlace = [phone countPlaces].firstObject;
    }
    return self;
}

- (void)setCountPlace:(LBCountPlace *)place {
    _countPlace = place;
    NSMutableArray *rows = [NSMutableArray array];
    for (Location *location in place.locations) {
        for (Holding *holding in location.holdings) {
            if (holding.isDeleted || !holding.stockItem) continue;
            LBPhoneCountRow *row = [[LBPhoneCountRow alloc] init];
            row.item = holding.stockItem;
            row.location = location;
            row.expected = holding.quantity ?: [NSDecimalNumber zero];
            [rows addObject:row];
        }
    }
    [rows sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"item.itemName" ascending:YES],
                                  [NSSortDescriptor sortDescriptorWithKey:@"location.lbTitle" ascending:YES] ]];
    _rows = rows;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (void)setShowsExpected:(BOOL)shows {
    _showsExpected = shows;
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (LBPhoneCountRow *)addRowOf:(StockItem *)item at:(Location *)location {
    LBPhoneCountRow *row = [[LBPhoneCountRow alloc] init];
    row.item = item;
    row.location = location;
    row.expected = [location lb_heldOf:item];
    _rows = [_rows arrayByAddingObject:row];
    if (self.isViewLoaded) [self.tableView reloadData];
    return row;
}

- (StockCount *)postProblems:(NSArray<NSString *> **)problems {
    [self.view endEditing:YES];
    NSMutableArray *found = [NSMutableArray array];
    for (LBPhoneCountRow *row in _rows) {
        NSDecimalNumber *number = LBNumberOf(row.found);
        if (!number) {
            if (problems) *problems = @[ @"Type what was found of each (0 for none)." ];
            return nil;
        }
        [found addObject:[LBCounted countedItem:row.item at:row.location quantity:number]];
    }
    if (!_countPlace) {
        if (problems) *problems = @[ @"Choose what to count." ];
        return nil;
    }
    StockCount *count = [_phone count:_countPlace found:found problems:problems];
    if (count) self.countPlace = _countPlace;
    return count;
}

#pragma mark Its table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[ @"Of", @"Found", @"" ][(NSUInteger)section];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [@[ @2, @(_rows.count + 1), @1 ][(NSUInteger)section] integerValue];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger row = (NSUInteger)indexPath.row;
    if (indexPath.section == 0 && row == 0) {
        UITableViewCell *cell = LBValueCell(@"Place", _countPlace.lbTitle ?: @"Choose");
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 0) {
        UITableViewCell *cell = LBValueCell(@"Show what is held", @"");
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = _showsExpected;
        [toggle addTarget:self action:@selector(expectedSwitched:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    if (indexPath.section == 2) return LBActionCell(@"Post Count", YES);
    if (row == _rows.count) return LBActionCell(@"Add an Item Found…", YES);
    LBPhoneCountRow *counted = _rows[row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = counted.item.lbTitle;
    cell.detailTextLabel.text = _showsExpected ? [NSString stringWithFormat:@"%@ · %@ held", counted.location.lbTitle, LBNumber(counted.expected)]
                                               : counted.location.lbTitle;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UITextField *text = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 80, 30)];
    text.textAlignment = NSTextAlignmentRight;
    text.keyboardType = UIKeyboardTypeDecimalPad;
    text.placeholder = @"found";
    text.text = counted.found;
    text.tag = (NSInteger)row;
    text.delegate = self;
    [text addTarget:self action:@selector(typed:) forControlEvents:UIControlEventEditingChanged];
    cell.accessoryView = text;
    return cell;
}

- (void)typed:(UITextField *)field {
    if ((NSUInteger)field.tag < _rows.count) _rows[(NSUInteger)field.tag].found = field.text;
}

- (void)expectedSwitched:(UISwitch *)toggle {
    self.showsExpected = toggle.isOn;
}

- (void)choosePlace:(LBCountPlace *)place {
    self.countPlace = place;
}

/* An item found, then where. */
- (void)chooseFoundItem:(StockItem *)item {
    _pendingItem = item;
    LBOfferPlace(self, nil, @"Where", _countPlace.locations, _phone, self, @selector(chooseFoundAt:));
}

- (void)chooseFoundAt:(Location *)location {
    if (_pendingItem) [self addRowOf:_pendingItem at:location];
    _pendingItem = nil;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if (indexPath.section == 0 && indexPath.row == 0) {
        LBOfferPlace(self, cell, @"Count", [_phone countPlaces], _phone, self, @selector(choosePlace:));
    } else if (indexPath.section == 1 && (NSUInteger)indexPath.row == _rows.count) {
        LBOffer(self, cell, @"Found", [_phone itemsMatching:nil], self, @selector(chooseFoundItem:));
    } else if (indexPath.section == 2) {
        NSArray *problems = nil;
        StockCount *count = [self postProblems:&problems];
        if (count) LBTell(self, @"Counted", @[ [NSString stringWithFormat:@"%@: %lu adjusted.", count.lbNumber, (unsigned long)count.moves.count] ]);
        else LBTell(self, @"Not Counted", problems ?: @[]);
    }
}

@end

#pragma mark - Settings

typedef NS_ENUM(NSInteger, LBStockSettingsSection) {
    LBStockSettingsCatalog,
    LBStockSettingsSync,
    LBStockSettingsLogbook,
};

@implementation LBStockSettingsViewController {
    LBStockPhone *_phone;
    NSArray<Catalog *> *_catalogs;
}

- (instancetype)initWithStockPhone:(LBStockPhone *)phone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _phone = phone;
        self.title = @"Settings";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LBLocalStoreDidChangeNotification
                                                   object:phone.store];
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

- (void)reload {
    _catalogs = [_phone catalogs];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (NSArray<NSString *> *)shownSections {
    return @[ @"Catalog", @"Sync", @"Logbook" ];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self shownSections][(NSUInteger)section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == LBStockSettingsCatalog ? @"Catalogs are set up on the desktop: their warehouses, contacts, recipes and suppliers." : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ((LBStockSettingsSection)section) {
        case LBStockSettingsCatalog: return (NSInteger)MAX(_catalogs.count, 1u);
        case LBStockSettingsSync: return 2;
        case LBStockSettingsLogbook: return 1;
    }
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch ((LBStockSettingsSection)indexPath.section) {
        case LBStockSettingsCatalog: {
            if (!_catalogs.count) return LBValueCell(@"No catalog yet", @"");
            Catalog *catalog = _catalogs[(NSUInteger)indexPath.row];
            UITableViewCell *cell = LBValueCell(catalog.lbTitle, @"");
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryType = catalog == _phone.catalog ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            return cell;
        }
        case LBStockSettingsSync:
            if (indexPath.row == 0) {
                UITableViewCell *cell = LBValueCell(_phone.store.status, @"");
                cell.textLabel.textColor = [UIColor secondaryLabelColor];
                return cell;
            }
            return LBActionCell(@"Sync Now", YES);
        case LBStockSettingsLogbook:
            return LBActionCell(@"Back to the Logbook", YES);
    }
    return LBValueCell(@"", @"");
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    switch ((LBStockSettingsSection)indexPath.section) {
        case LBStockSettingsCatalog:
            if (_catalogs.count) _phone.catalog = _catalogs[(NSUInteger)indexPath.row];
            [[NSNotificationCenter defaultCenter] postNotificationName:LBLocalStoreDidChangeNotification object:_phone.store];
            break;
        case LBStockSettingsSync:
            if (indexPath.row == 1) [_phone.store syncNow];
            break;
        case LBStockSettingsLogbook:
            [[UIApplication sharedApplication] sendAction:@selector(showLogbook:) to:nil from:self forEvent:nil];
            break;
    }
}

@end
