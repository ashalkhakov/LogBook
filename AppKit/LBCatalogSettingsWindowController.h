// A catalog's settings (CatalogSettings.xib; docs/STOCK.md, Setup), a page
// each: its warehouses and their locations; its contacts, which are its
// customers and suppliers; its categories; its name, currency, prefix and
// units. One Save saves them all. It reads the catalog and what is of it.

#import "LBStockEditor.h"

@class LBShelves, Warehouse, Location, Category, Contact, WeightUnit, SizeUnit;

NS_ASSUME_NONNULL_BEGIN

@interface LBCatalogSettingsWindowController : LBStockEditor <NSTabViewDelegate>

- (instancetype)initWithStore:(LBStore *)store catalog:(Catalog *)catalog;
// Shown in the main pane, at its page of that identifier.
- (void)showTab:(NSString *)identifier;

// Its warehouses, the chosen one's locations, its categories, its
// contacts; each by title.
@property (nonatomic, readonly, copy) NSArray<Warehouse *> *warehouses;
@property (nonatomic, readonly, copy) NSArray<Location *> *warehouseLocations;
@property (nonatomic, readonly, copy) NSArray<Category *> *categories;
@property (nonatomic, readonly, copy) NSArray<Contact *> *contacts;
@property (nonatomic, strong) IBOutlet NSArrayController *warehouseList;
@property (nonatomic, strong) IBOutlet NSArrayController *locationList;
@property (nonatomic, strong) IBOutlet NSArrayController *categoryList;
@property (nonatomic, strong) IBOutlet NSArrayController *contactList;
@property (nonatomic, strong) IBOutlet NSTableView *warehousesTable;
@property (nonatomic, strong) IBOutlet NSTableView *locationsTable;
@property (nonatomic, strong) IBOutlet NSTableView *categoriesTable;
@property (nonatomic, strong) IBOutlet NSTableView *contactsTable;
// Its pages, each shown alone (the sidebar's rows under a catalog):
// warehouses (and the chosen one's locations), contacts, categories,
// and settings (the catalog's name, currency, prefix and units).
@property (nonatomic, strong) IBOutlet NSTabView *tabs;
// The units its weights and sizes are given in.
@property (nonatomic, readonly, copy) NSArray<WeightUnit *> *weightUnits;
@property (nonatomic, readonly, copy) NSArray<SizeUnit *> *sizeUnits;

// A new row of each, named to be typed over, chosen; the chosen ones
// removed (refused at save where something is of them; a contact no
// longer a customer or supplier first).
- (IBAction)addWarehouse:(nullable id)sender;
- (IBAction)removeWarehouse:(nullable id)sender;
- (IBAction)addLocation:(nullable id)sender;
- (IBAction)removeLocation:(nullable id)sender;
- (IBAction)addCategory:(nullable id)sender;
- (IBAction)removeCategory:(nullable id)sender;
- (IBAction)addContact:(nullable id)sender;
- (IBAction)removeContact:(nullable id)sender;
// Add Shelves… (LBShelves.h): a sheet for the chosen warehouse, a rack's
// sections and shelves each made a location; Add lists them, to be saved
// with the rest; Cancel (and Escape) makes none.
- (IBAction)addShelves:(nullable id)sender;
- (IBAction)makeShelves:(nullable id)sender;
- (IBAction)dismissShelves:(nullable id)sender;
@property (nonatomic, strong) IBOutlet NSWindow *shelvesPanel;
@property (nonatomic, readonly, strong, nullable) LBShelves *shelves;
// What they may be within: the warehouse's locations.
@property (nonatomic, readonly, copy) NSArray<Location *> *shelvesPlaces;
// The chosen warehouse's locations' labels, those to print chosen.
- (IBAction)printLocationLabels:(nullable id)sender;
// Shown at the location, its row chosen (its code scanned).
- (void)showLocation:(Location *)location;

@end

NS_ASSUME_NONNULL_END
