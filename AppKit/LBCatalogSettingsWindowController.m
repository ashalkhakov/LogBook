#import "LBCatalogSettingsWindowController.h"
#import "LBStore.h"
#import "LBStockDisplay.h"
#import "LBStockProcedures.h"
#import "LBShelves.h"

static void *LBWarehouseChosen = &LBWarehouseChosen;

@interface LBCatalogSettingsWindowController ()
@property (nonatomic, readwrite, copy) NSArray<Warehouse *> *warehouses;
@property (nonatomic, readwrite, copy) NSArray<Location *> *warehouseLocations;
@property (nonatomic, readwrite, copy) NSArray<Category *> *categories;
@property (nonatomic, readwrite, copy) NSArray<Contact *> *contacts;
@property (nonatomic, readwrite, copy) NSArray<WeightUnit *> *weightUnits;
@property (nonatomic, readwrite, copy) NSArray<SizeUnit *> *sizeUnits;
@property (nonatomic, readwrite, strong) LBShelves *shelves;
@property (nonatomic, readwrite, copy) NSArray<Location *> *shelvesPlaces;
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
        _weightUnits = @[];
        _sizeUnits = @[];
        _shelvesPlaces = @[];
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
    return @[ _warehouseList, _locationList, _categoryList, _contactList ];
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

/* Add Shelves…: its sheet, within the chosen location at first. */
- (IBAction)addShelves:(id)sender {
    Warehouse *chosen = _warehouseList.selectedObjects.count == 1 ? _warehouseList.selectedObjects[0] : nil;
    if (!chosen || ![self commitEdits]) return;
    self.shelvesPlaces = [_warehouseLocations sortedArrayUsingDescriptors:[Location lb_inOrder]];
    self.shelves = [[LBShelves alloc] initInWarehouse:chosen within:_locationList.selectedObjects.firstObject];
    [self.window beginSheet:_shelvesPanel completionHandler:nil];
}

- (IBAction)makeShelves:(id)sender {
    if (![_shelvesPanel makeFirstResponder:nil]) return;
    NSArray<Location *> *made = [_shelves add];
    if (!made.count) return NSBeep();
    _locations = [[_locations arrayByAddingObjectsFromArray:made] sortedArrayUsingDescriptors:[Location lb_inOrder]];
    [self dismissShelves:sender];
    [self listLocations];
    [_locationsTable scrollRowToVisible:(NSInteger)[_locationList.arrangedObjects indexOfObjectIdenticalTo:made.firstObject]];
}

- (IBAction)dismissShelves:(id)sender {
    [self.window endSheet:_shelvesPanel];
    [_shelvesPanel orderOut:nil];
    self.shelves = nil;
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

- (IBAction)printLocationLabels:(id)sender {
    [self chooseLabelsOf:_locationList.arrangedObjects titled:@"Print Labels"];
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
