// A catalog's settings (CatalogSettings.xib; docs/STOCK.md, Setup), a page
// each: its warehouses and their locations; its contacts, which are its
// customers and suppliers; its categories; its label printers, and the
// labels printed and not stuck on yet; its name, currency, prefix and
// units. One Save saves them all. It reads the catalog and what is of it.

#import "LBStockEditor.h"

@class Warehouse, Location, Category, Contact, WeightUnit, SizeUnit;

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
// Its label printers, and the labels to stick on (LBLabels.h).
@property (nonatomic, readonly, copy) NSArray<Printer *> *printers;
@property (nonatomic, readonly, copy) NSArray<Label *> *labelsToStickOn;
@property (nonatomic, strong) IBOutlet NSArrayController *printerList;
@property (nonatomic, strong) IBOutlet NSArrayController *labelList;
@property (nonatomic, strong) IBOutlet NSTableView *printersTable;
@property (nonatomic, strong) IBOutlet NSTableView *labelsTable;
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
// printers (and the labels to stick on), and
// settings (the catalog's name, currency, prefix and units).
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
- (IBAction)addPrinter:(nullable id)sender;
- (IBAction)removePrinter:(nullable id)sender;
// A label that says it is a test, on the chosen printer.
- (IBAction)printTestLabel:(nullable id)sender;
// The chosen warehouse's locations' labels, those to print chosen; the
// chosen labels to stick on printed once more, or said to be stuck on.
- (IBAction)printLocationLabels:(nullable id)sender;
- (IBAction)printLabelsAgain:(nullable id)sender;
- (IBAction)markStuckOn:(nullable id)sender;
// Shown at the location, its row chosen (its code scanned).
- (void)showLocation:(Location *)location;

@end

NS_ASSUME_NONNULL_END
