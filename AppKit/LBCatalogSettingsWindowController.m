#import "LBCatalogSettingsWindowController.h"
#import "LBStore.h"
#import "LBStockDisplay.h"

static void *LBWarehouseChosen = &LBWarehouseChosen;

@interface LBCatalogSettingsWindowController ()
@property (nonatomic, readwrite, copy) NSArray<Warehouse *> *warehouses;
@property (nonatomic, readwrite, copy) NSArray<Location *> *warehouseLocations;
@property (nonatomic, readwrite, copy) NSArray<Category *> *categories;
@property (nonatomic, readwrite, copy) NSArray<Contact *> *contacts;
@property (nonatomic, readwrite, copy) NSArray<Printer *> *printers;
@property (nonatomic, readwrite, copy) NSArray<Label *> *labelsToStickOn;
@property (nonatomic, readwrite, copy) NSArray<WeightUnit *> *weightUnits;
@property (nonatomic, readwrite, copy) NSArray<SizeUnit *> *sizeUnits;
@end

@implementation LBCatalogSettingsWindowController {
    /* Every location of the catalog's: the chosen warehouse's are listed. */
    NSArray<Location *> *_locations;
}

- (instancetype)initWithStore:(LBStore *)store catalog:(Catalog *)catalog {
    if ((self = [super initWithStore:store nibName:@"CatalogSettings"])) {
        self.catalog = [self own:catalog];
        _warehouses = @[];
        _warehouseLocations = @[];
        _categories = @[];
        _contacts = @[];
        _printers = @[];
        _labelsToStickOn = @[];
        _weightUnits = @[];
        _sizeUnits = @[];
        _locations = @[];
    }
    return self;
}

- (void)showTab:(NSString *)identifier {
    [self view];
    [_tabs selectTabViewItemWithIdentifier:identifier];
    [self showWindow:nil];
}

- (void)dealloc {
    if (self.isWindowLoaded) [_warehouseList removeObserver:self forKeyPath:@"selectionIndexes" context:LBWarehouseChosen];
}

- (void)viewDidLoad {
    [_warehouseList addObserver:self forKeyPath:@"selectionIndexes" options:0 context:LBWarehouseChosen];
    [super viewDidLoad];
    self.titleKeyPath = @"catalog.catalogName";
    /* The inspector's page, its tab's at first. */
    if (self.tabs.selectedTabViewItem) [self.inspectorPages selectTabViewItemWithIdentifier:self.tabs.selectedTabViewItem.identifier];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == LBWarehouseChosen) [self listLocations];
    else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (NSArray<NSArrayController *> *)editedControllers {
    return @[ _warehouseList, _locationList, _categoryList, _contactList, _printerList ];
}

#pragma mark Reading

- (void)readAgain {
    Catalog *catalog = self.catalog;
    NSPredicate *ofCatalog = [NSPredicate predicateWithFormat:@"catalog == %@", catalog];
    [self fetch:[Catalog class] where:[NSPredicate predicateWithFormat:@"id == %@", catalog.id] sortedBy:nil];
    self.warehouses = catalog.lb_warehouses;
    _locations = catalog.lb_locations;
    [self listLocations];
    self.categories = [self fetch:[Category class] where:ofCatalog sortedBy:self.byTitle];
    self.contacts = [self fetch:[Contact class] where:ofCatalog sortedBy:self.byTitle];
    self.printers = [self fetch:[Printer class] where:ofCatalog sortedBy:self.byTitle];
    self.labelsToStickOn = catalog.lb_labelsToStickOn;
    NSArray *largest = @[ [NSSortDescriptor sortDescriptorWithKey:@"factor" ascending:NO] ];
    if (!_weightUnits.count) self.weightUnits = [self fetch:[WeightUnit class] where:nil sortedBy:largest];
    if (!_sizeUnits.count) self.sizeUnits = [self fetch:[SizeUnit class] where:nil sortedBy:largest];
    /* Its fields, bound through the catalog, read it again. */
    [self willChangeValueForKey:@"catalog"];
    [self didChangeValueForKey:@"catalog"];
}

/* The chosen warehouse's locations, those added here too. */
- (void)listLocations {
    Warehouse *chosen = _warehouseList.selectedObjects.count == 1 ? _warehouseList.selectedObjects[0] : nil;
    NSArray *its = [_locations filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"warehouse == %@ AND isDeleted == NO", chosen]];
    self.warehouseLocations = chosen ? its : @[];
}

#pragma mark Rows

/* A new object of the class, named so under the key, listed under the
   list's key, chosen, its name ready to be typed over in the table. */
- (id)add:(Class)cls named:(NSString *)name key:(NSString *)key list:(NSString *)list
       to:(NSArrayController *)controller table:(NSTableView *)table {
    if (![self commitEdits]) return nil;
    NSManagedObject *row = [self newOf:cls];
    [row setValue:name forKey:key];
    [self add:row list:list to:controller editing:0 of:table];
    return row;
}

- (IBAction)addWarehouse:(id)sender {
    Warehouse *warehouse = [self add:[Warehouse class] named:@"New Warehouse" key:@"warehouseName" list:@"warehouses" to:_warehouseList
                               table:_warehousesTable];
    warehouse.catalog = self.catalog;
}

- (IBAction)removeWarehouse:(id)sender {
    [self remove:_warehouseList list:@"warehouses"];
}

- (IBAction)addLocation:(id)sender {
    Warehouse *chosen = _warehouseList.selectedObjects.count == 1 ? _warehouseList.selectedObjects[0] : nil;
    if (!chosen) return;
    Location *place = [self add:[Location class] named:@"New Location" key:@"locationName" list:@"warehouseLocations" to:_locationList
                          table:_locationsTable];
    place.warehouse = chosen;
    _locations = [_locations arrayByAddingObject:place];
}

- (IBAction)removeLocation:(id)sender {
    [self remove:_locationList list:@"warehouseLocations"];
}

- (IBAction)addCategory:(id)sender {
    Category *category = [self add:[Category class] named:@"New Category" key:@"categoryName" list:@"categories" to:_categoryList
                             table:_categoriesTable];
    category.catalog = self.catalog;
}

- (IBAction)removeCategory:(id)sender {
    [self remove:_categoryList list:@"categories"];
}

- (IBAction)addContact:(id)sender {
    Contact *contact = [self add:[Contact class] named:@"New Contact" key:@"contactName" list:@"contacts" to:_contactList
                           table:_contactsTable];
    contact.catalog = self.catalog;
}

- (IBAction)removeContact:(id)sender {
    for (Contact *contact in _contactList.selectedObjects) {
        contact.lb_isCustomer = NO;
        contact.lb_isSupplier = NO;
    }
    [self remove:_contactList list:@"contacts"];
}

#pragma mark Printers and labels

- (IBAction)addPrinter:(id)sender {
    if (![self commitEdits]) return;
    [self add:[self.catalog lb_newPrinterNamed:@"New Printer"] list:@"printers" to:_printerList editing:0 of:_printersTable];
}

- (IBAction)removePrinter:(id)sender {
    [self remove:_printerList list:@"printers"];
}

- (IBAction)printTestLabel:(id)sender {
    if (![self commitEdits]) return;
    Printer *printer = _printerList.selectedObjects.firstObject;
    if (printer) [self print:^BOOL(LBPrinting *printing, NSError **error) { return [printing testPrinter:printer error:error]; }];
}

- (IBAction)printLocationLabels:(id)sender {
    [self chooseLabelsOf:_locationList.arrangedObjects titled:@"Print Labels"];
}

- (IBAction)printLabelsAgain:(id)sender {
    NSMutableArray *things = [NSMutableArray array];
    for (Label *label in _labelList.selectedObjects) if (label.lb_thing) [things addObject:label.lb_thing];
    if (things.count) [self printLabelsOf:things];
}

- (IBAction)markStuckOn:(id)sender {
    for (Label *label in _labelList.selectedObjects) [label lb_stuckOnAt:[NSDate date]];
    [self saveChanges];
}

- (void)showLocation:(Location *)location {
    [self showTab:@"warehouses"];
    Location *own = [self own:location];
    if (!own.warehouse) return;
    [_warehouseList setSelectedObjects:@[ own.warehouse ]];
    [_locationList setSelectedObjects:@[ own ]];
    [_locationsTable scrollRowToVisible:_locationsTable.selectedRow];
}

/* The inspector's page as its tab: the chosen row's form, where the tab
   has one. */
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    if (tabView == self.tabs) [self inspectorFollowTab:item];
}

@end
