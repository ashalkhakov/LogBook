#import "LBStockWindowController.h"
#import "LBWorkspace.h"
#import "LBTags.h"
#import "LBSelectors.h"
#import "StockUnit+CoreDataClass.h"
#import "LBStore.h"
#import "LBStockDisplay.h"
#import "LBStockItemWindowController.h"
#import "LBStockOrderWindowController.h"
#import "LBStockCountWindowController.h"
#import "LBCatalogSettingsWindowController.h"

@interface LBStockWindowController () <NSTabViewDelegate>
@property (nonatomic, readwrite, copy) NSArray<Catalog *> *catalogs;
@property (nonatomic, readwrite, copy) NSArray<StockItem *> *items;
@property (nonatomic, readwrite, copy) NSArray *saleOrders;
@property (nonatomic, readwrite, copy) NSArray *purchaseOrders;
@property (nonatomic, readwrite, copy) NSArray<Move *> *catalogMoves;
@property (nonatomic, readwrite, copy) NSArray<LBChange *> *catalogChanges;
@property (nonatomic, readwrite, copy) NSArray<Location *> *locations;
@property (nonatomic, readwrite, copy) NSArray<StockCount *> *catalogCounts;
@property (nonatomic, readwrite, strong) NSNumber *overviewItems;
@property (nonatomic, readwrite, strong) NSDecimalNumber *overviewQuantity;
@property (nonatomic, readwrite, copy) NSString *overviewValueAtPrice;
@property (nonatomic, readwrite, copy) NSString *overviewValueAtCost;
@property (nonatomic, readwrite, strong) NSNumber *overviewCategories;
@property (nonatomic, readwrite, strong) NSNumber *overviewLocations;
@property (nonatomic, readwrite, strong) NSNumber *overviewSuppliers;
@property (nonatomic, readwrite, strong) NSNumber *overviewCustomers;
@property (nonatomic, readwrite, strong, nullable) LBStockTotals *overviewTotals;
@property (nonatomic, readwrite, copy) NSString *overviewWeight;
@property (nonatomic, readwrite, copy) NSString *overviewVolume;
@property (nonatomic, readwrite, copy) NSArray<ReorderRule *> *rulesDue;
@property (nonatomic, readwrite, copy) NSArray<NSManagedObject *> *ordersOpen;
@property (nonatomic, readwrite, copy) NSArray<Warehouse *> *warehouses;
@end

@implementation LBStockWindowController {
    /* What has been read since stock last changed: each tab's lists. */
    NSMutableSet<NSString *> *_read;
    /* The windows it opened that are open. */
    NSMutableArray<LBStockEditor *> *_opened;
}

- (instancetype)initWithStore:(LBStore *)store {
    if ((self = [super initWithStore:store nibName:@"StockWindow"])) {
        _read = [NSMutableSet set];
        _opened = [NSMutableArray array];
        _catalogs = @[];
        _items = @[];
        _saleOrders = @[];
        _purchaseOrders = @[];
        _catalogMoves = @[];
        _catalogChanges = @[];
        _locations = @[];
        _catalogCounts = @[];
        _rulesDue = @[];
        _ordersOpen = @[];
        _warehouses = @[];
        _changeKinds = [@[ @"All" ] arrayByAddingObjectsFromArray:[Move lbKinds]];
        _changeKind = @"All";
    }
    return self;
}

- (void)viewDidLoad {
    /* Its title its catalog's name, as it is renamed too. */
    self.titleKeyPath = @"catalog.catalogName";
    _itemsTable.doubleAction = @selector(openItem:);
    _itemsTable.target = self;
    _salesTable.doubleAction = @selector(openSale:);
    _salesTable.target = self;
    _purchasesTable.doubleAction = @selector(openPurchase:);
    _purchasesTable.target = self;
    _openOrdersTable.doubleAction = @selector(showOrder:);
    _openOrdersTable.target = self;
    _changesTable.doubleAction = @selector(openChange:);
    _changesTable.target = self;
    [super viewDidLoad];
    if (_tabs.selectedTabViewItem) [self.inspectorPages selectTabViewItemWithIdentifier:_tabs.selectedTabViewItem.identifier];
}

- (NSArray<NSSortDescriptor *> *)byItem {
    return @[ [NSSortDescriptor sortDescriptorWithKey:@"stockItem.itemName" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)] ];
}

#pragma mark Reading

/* The catalogs, and the shown tab's lists: the others' as they are shown. */
- (void)readAgain {
    [_read removeAllObjects];
    self.catalogs = [self fetch:[Catalog class] where:nil sortedBy:self.byTitle];
    if (![_catalogs containsObject:self.catalog]) self.catalog = _catalogs.firstObject;
    [self readShown];
}

- (void)setCatalog:(Catalog *)catalog {
    BOOL other = catalog != self.catalog;
    [super setCatalog:catalog];
    if (!other) return;
    [[LBWorkspace current] screenChangedPlace:self];
    [_read removeAllObjects];
    self.changeItem = nil;
    self.changeLocation = nil;
    if (self.isWindowLoaded) [self readShown];
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    [self readShown];
    [[LBWorkspace current] screenChangedPlace:self];
    /* The inspector: a quick look at the list's chosen row. */
    [self inspectorFollowTab:item];
}

- (void)readShown {
    NSString *shown = _tabs.selectedTabViewItem.identifier;
    if ([shown isEqual:@"items"]) [self need:@"items"];
    else if ([shown isEqual:@"saleOrders"]) [self need:@"sales"];
    else if ([shown isEqual:@"purchaseOrders"]) [self need:@"purchases"];
    else if ([shown isEqual:@"changes"]) {
        [self need:@"items"];
        [self need:@"locations"];
        [self need:@"moves"];
    } else if ([shown isEqual:@"counts"]) [self need:@"counts"];
    else if ([shown isEqual:@"overview"]) {
        [self need:@"items"];
        [self need:@"sales"];
        [self need:@"purchases"];
        [self need:@"locations"];
        [self need:@"overview"];
    }
}

/* One of the lists read, unless it has been since stock changed. */
- (void)need:(NSString *)list {
    if ([_read containsObject:list]) return;
    [_read addObject:list];
    Catalog *catalog = self.catalog;
    NSPredicate *ofCatalog = [NSPredicate predicateWithFormat:@"catalog == %@", catalog];
    if (!catalog) {
        if ([list isEqual:@"items"]) self.items = @[];
        return;
    }
    if ([list isEqual:@"items"]) {
        NSSortDescriptor *byName = [NSSortDescriptor sortDescriptorWithKey:@"itemName" ascending:YES
                                                                  selector:@selector(localizedCaseInsensitiveCompare:)];
        self.items = [self fetch:[StockItem class] where:ofCatalog sortedBy:@[ byName ]];
    } else if ([list isEqual:@"sales"]) {
        self.saleOrders = [self fetch:[SaleOrder class] where:ofCatalog sortedBy:LBLatestNumberFirst()];
    } else if ([list isEqual:@"purchases"]) {
        self.purchaseOrders = [self fetch:[PurchaseOrder class] where:ofCatalog sortedBy:LBLatestNumberFirst()];
    } else if ([list isEqual:@"locations"]) {
        self.locations = catalog.lb_locations;
    } else if ([list isEqual:@"moves"]) {
        NSSortDescriptor *latest = [NSSortDescriptor sortDescriptorWithKey:@"moment" ascending:NO];
        self.catalogMoves = [self fetch:[Move class] where:[NSPredicate predicateWithFormat:@"stockItem.catalog == %@", catalog]
                               sortedBy:@[ latest ]];
        self.catalogChanges = [LBChange changesOf:_catalogMoves];
        [self applyChangeFilters];
    } else if ([list isEqual:@"counts"]) {
        NSSortDescriptor *latest = [NSSortDescriptor sortDescriptorWithKey:@"countedOn" ascending:NO];
        self.catalogCounts = [self fetch:[StockCount class] where:[NSPredicate predicateWithFormat:@"warehouse.catalog == %@", catalog]
                                sortedBy:[@[ latest ] arrayByAddingObjectsFromArray:LBLatestNumberFirst()]];
    } else if ([list isEqual:@"overview"]) {
        [self overviewOf:catalog];
    }
}

- (void)overviewOf:(Catalog *)catalog {
    NSPredicate *ofCatalog = [NSPredicate predicateWithFormat:@"catalog == %@", catalog];
    LBStockFigures *figures = [LBStockFigures figuresOf:_items currency:catalog.currency weightIn:catalog.weightUnit sizeIn:catalog.sizeUnit];
    self.overviewItems = @(_items.count);
    self.overviewQuantity = figures.quantity;
    self.overviewValueAtPrice = figures.valueAtPrice;
    self.overviewValueAtCost = figures.valueAtCost;
    self.overviewCategories = @([self fetch:[Category class] where:ofCatalog sortedBy:nil].count);
    self.overviewLocations = @(_locations.count);
    self.overviewSuppliers = @([self fetch:[Supplier class] where:ofCatalog sortedBy:nil].count);
    self.overviewCustomers = @([self fetch:[Customer class] where:ofCatalog sortedBy:nil].count);
    self.overviewTotals = figures.totals;
    self.overviewWeight = _overviewTotals.weightText;
    self.overviewVolume = _overviewTotals.volumeText;
    self.rulesDue = catalog.lb_reorderRulesDue;
    self.warehouses = catalog.lb_warehouses;
    self.ordersOpen = [LBStockFigures openOf:_saleOrders purchases:_purchaseOrders];
}

#pragma mark The changelog

- (void)setChangeItem:(StockItem *)item {
    _changeItem = item;
    [self applyChangeFilters];
}

- (void)setChangeLocation:(Location *)location {
    _changeLocation = location;
    [self applyChangeFilters];
}

- (void)setChangeKind:(NSString *)kind {
    _changeKind = [kind copy] ?: @"All";
    [self applyChangeFilters];
}

- (void)setChangeSince:(NSDate *)day {
    _changeSince = [day copy];
    [self applyChangeFilters];
}

- (void)applyChangeFilters {
    NSMutableArray *each = [NSMutableArray array];
    if (_changeItem) [each addObject:[NSPredicate predicateWithFormat:@"move.stockItem == %@", _changeItem]];
    if (_changeLocation) {
        [each addObject:[NSPredicate predicateWithFormat:@"move.source == %@ OR move.destination == %@", _changeLocation, _changeLocation]];
    }
    if (![_changeKind isEqualToString:@"All"]) [each addObject:[NSPredicate predicateWithFormat:@"move.lbKind == %@", _changeKind]];
    if (_changeSince) {
        NSDate *start = [[NSCalendar currentCalendar] startOfDayForDate:_changeSince];
        [each addObject:[NSPredicate predicateWithFormat:@"move.moment >= %@", start]];
    }
    _changeList.filterPredicate = each.count ? [NSCompoundPredicate andPredicateWithSubpredicates:each] : nil;
}

#pragma mark Windows

- (LBStockEditor *)windowOf:(NSManagedObject *)object {
    for (LBStockEditor *editor in _opened) {
        NSManagedObject *of = [editor isKindOfClass:[LBStockItemWindowController class]] ? ((LBStockItemWindowController *)editor).item
                              : [editor isKindOfClass:[LBStockOrderWindowController class]] ? ((LBStockOrderWindowController *)editor).order
                                                                                             : nil;
        if (object && [of.objectID isEqual:object.objectID]) return editor;
    }
    return nil;
}

- (LBStockEditor *)windowOfClass:(Class)cls {
    for (LBStockEditor *editor in _opened) {
        if ([editor isKindOfClass:cls] && editor.catalog.objectID && [editor.catalog.objectID isEqual:self.catalog.objectID]) return editor;
    }
    return nil;
}

/* Shown, and kept while it is open. */
- (void)show:(LBStockEditor *)editor {
    editor.quiet = self.quiet;
    if (![_opened containsObject:editor]) {
        [_opened addObject:editor];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(openedWillClose:) name:LBScreenWillCloseNotification
                                                   object:editor];
    }
    [editor showWindow:self];
}

- (void)openedWillClose:(NSNotification *)note {
    for (LBStockEditor *editor in [_opened copy]) {
        if (editor == note.object) {
            [[NSNotificationCenter defaultCenter] removeObserver:self name:LBScreenWillCloseNotification object:editor];
            [_opened removeObject:editor];
        }
    }
}

- (void)openOrder:(NSManagedObject *)order {
    if (!order) return;
    LBStockEditor *editor = [self windowOf:order] ?: [[LBStockOrderWindowController alloc] initWithStore:self.store order:order];
    [self show:editor];
}

#pragma mark Catalogs

- (IBAction)newCatalog:(id)sender {
    if (![self commitEdits]) return;
    Catalog *catalog = [Catalog lb_newCatalogNamed:@"New Catalog" owner:self.user inContext:self.context];
    if (![self saveChanges]) {
        [self.context rollback];
        return;
    }
    self.catalog = catalog;
    [self readAgain];
    [self showSettings:sender];
}

- (LBCatalogSettingsWindowController *)settings {
    return (LBCatalogSettingsWindowController *)[self windowOfClass:[LBCatalogSettingsWindowController class]]
           ?: [[LBCatalogSettingsWindowController alloc] initWithStore:self.store catalog:self.catalog];
}

- (IBAction)showSettings:(id)sender {
    if (!self.catalog) return;
    LBCatalogSettingsWindowController *editor = [self settings];
    /* At its own page: the catalog's name, currency, prefix and units. */
    [editor view];
    [editor.tabs selectTabViewItemWithIdentifier:@"settings"];
    [self show:editor];
}

#pragma mark Items

- (IBAction)addItem:(id)sender {
    if (!self.catalog) return;
    [self show:[[LBStockItemWindowController alloc] initWithStore:self.store item:nil catalog:self.catalog]];
}

- (IBAction)openItem:(id)sender {
    StockItem *item = _itemList.selectedObjects.firstObject;
    if (!item) return;
    [self show:[self windowOf:item] ?: [[LBStockItemWindowController alloc] initWithStore:self.store item:item catalog:self.catalog]];
}

- (IBAction)removeItem:(id)sender {
    for (StockItem *item in _itemList.selectedObjects) [self.context deleteObject:item];
    if (![self saveChanges]) [self.context rollback];
    [self readAgain];
}

- (IBAction)search:(id)sender {
    NSString *text = _itemSearch.stringValue;
    /* By name, SKU or description; and by a code scanned (or typed): one
       of the item's barcodes, or a unit's serial number. */
    _itemList.filterPredicate = [StockItem lb_matching:text];
}

/* Return in the search, as a scanner ends what it reads: the unit of that
   tag or serial shown, in its item's window; else the location of that
   code, in the settings; else the place of it, in Maintenance; else the
   item of it, or the one item found. */
- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    if (control != _itemSearch || !LBSameSelector(command, @selector(insertNewline:))) return NO;
    return [self openCoded:editor.string];
}

- (BOOL)openCoded:(NSString *)code {
    NSArray<StockUnit *> *units = [StockUnit lb_coded:code inContext:self.context];
    Location *place = units.count ? nil : [Location lb_coded:code inContext:self.context].firstObject;
    if (place.warehouse.catalog == self.catalog && place) {
        [self search:nil];
        [[self settings] showLocation:place];
        return YES;
    }
    /* A place's label (maintenance's): its page there. */
    FunctionalLocation *site = units.count || place ? nil : [LBTags placeTagged:code inContext:self.context];
    if (site) {
        [self search:nil];
        return [[LBWorkspace current] showPlace:site];
    }
    NSArray<StockItem *> *items = units.count ? @[] : [StockItem lb_coded:code inContext:self.context];
    [self search:nil];
    /* Of several items, those listed: one is chosen there. */
    if (units.count > 1 || items.count > 1) return NO;
    NSArray<StockItem *> *listed = _itemList.arrangedObjects;
    StockItem *item = units.firstObject.stockItem ?: items.firstObject ?: (code.length && listed.count == 1 ? listed.firstObject : nil);
    if (!item) return NO;
    [self show:[self windowOf:item] ?: [[LBStockItemWindowController alloc] initWithStore:self.store item:item catalog:item.catalog]];
    if (units.count) [(LBStockItemWindowController *)[self windowOf:item] showUnit:units.firstObject];
    return YES;
}

#pragma mark Orders

- (IBAction)newSale:(id)sender {
    Catalog *catalog = self.catalog;
    if (!catalog) return;
    Customer *customer = [[self fetch:[Customer class] where:[NSPredicate predicateWithFormat:@"catalog == %@", catalog] sortedBy:self.byTitle]
                          firstObject];
    if (!customer) return [self refuse:@"No customer to sell to: make a contact a customer in the catalog's settings."];
    SaleOrder *sale = [catalog lb_newSaleOrderTo:customer on:[NSDate date]];
    if (![self saveChanges]) return [self.context rollback];
    [self openOrder:sale];
}

- (IBAction)newPurchase:(id)sender {
    Catalog *catalog = self.catalog;
    if (!catalog) return;
    Supplier *supplier = [[self fetch:[Supplier class] where:[NSPredicate predicateWithFormat:@"catalog == %@", catalog] sortedBy:self.byTitle]
                          firstObject];
    if (!supplier) return [self refuse:@"No supplier to buy from: make a contact a supplier in the catalog's settings."];
    PurchaseOrder *purchase = [catalog lb_newPurchaseOrderFrom:supplier on:[NSDate date]];
    if (![self saveChanges]) return [self.context rollback];
    [self openOrder:purchase];
}

- (IBAction)openSale:(id)sender {
    [self openOrder:_saleList.selectedObjects.firstObject];
}

- (IBAction)openPurchase:(id)sender {
    [self openOrder:_purchaseList.selectedObjects.firstObject];
}

#pragma mark Counts and the overview

- (IBAction)newCount:(id)sender {
    if (!self.catalog) return;
    LBStockEditor *editor = [self windowOfClass:[LBStockCountWindowController class]]
                            ?: [[LBStockCountWindowController alloc] initWithStore:self.store catalog:self.catalog];
    [self show:editor];
}

- (IBAction)reorder:(id)sender {
    NSMutableOrderedSet *due = [NSMutableOrderedSet orderedSet];
    for (ReorderRule *rule in _rulesDue) {
        if (rule.warehouse) [due addObject:rule.warehouse];
    }
    NSMutableArray *drafts = [NSMutableArray array];
    for (Warehouse *warehouse in due) {
        id made = [self performAction:@"Reorder" on:warehouse parameters:nil];
        if (!made) return;
        if ([made isKindOfClass:[NSArray class]]) [drafts addObjectsFromArray:made];
    }
    [_tabs selectTabViewItemWithIdentifier:@"purchaseOrders"];
    NSMutableArray *chosen = [NSMutableArray array];
    for (NSManagedObject *draft in drafts) {
        NSManagedObject *own = [self own:draft];
        if (own) [chosen addObject:own];
    }
    [_purchaseList setSelectedObjects:chosen];
}

- (IBAction)showOrder:(id)sender {
    [self openOrder:_openList.selectedObjects.firstObject];
}

/* What made the change chosen, shown. */
- (IBAction)openChange:(id)sender {
    NSInteger row = sender == _changesTable ? _changesTable.clickedRow : -1;
    LBChange *change = row >= 0 && row < (NSInteger)[self.changeList.arrangedObjects count] ? self.changeList.arrangedObjects[(NSUInteger)row]
                                                                                         : self.changeList.selectedObjects.firstObject;
    if (change) [self openSourceOfMove:change.move];
}

@end
