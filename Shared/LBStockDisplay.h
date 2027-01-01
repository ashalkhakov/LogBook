// How stock is shown (docs/STOCK.md): what a pick list calls each object
// (lbTitle, as LBDisplay.h has it for the logbook's), and a move as the
// changelog shows it. Categories on the generated classes, so that windows
// bind to them.

#pragma once
#import <Foundation/Foundation.h>
#import "LBDisplay.h"
#import "LBStockProcedures.h"
#import "Category+CoreDataClass.h"
#import "WeightUnit+CoreDataClass.h"
#import "SizeUnit+CoreDataClass.h"
#import "EquipmentClass+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

@interface EquipmentClass (LBStockDisplay)
// The names of the context's classes: the kinds of vehicle, or the others;
// in order.
+ (NSArray<NSString *> *)lb_namesOfVehicles:(BOOL)vehicles inContext:(NSManagedObjectContext *)context;
@end


@interface Catalog (LBStockDisplay) <LBTitled>
// Its items a search takes (StockItem lb_matching:; nil or none: all), by
// name.
- (NSArray<StockItem *> *)lb_itemsMatching:(nullable NSString *)text;
// Its warehouses, and the locations in them, by title.
@property (nonatomic, readonly) NSArray<Warehouse *> *lb_warehouses;
@property (nonatomic, readonly) NSArray<Location *> *lb_locations;
// Its warehouses' reorder rules due, by item.
@property (nonatomic, readonly) NSArray<ReorderRule *> *lb_reorderRulesDue;
@end
@interface StockItem (LBStockDisplay) <LBTitled>
// Its title, with its catalog's name ("Corner Workshop: Bolt") where an item
// of another catalog has the same: as a list of every catalog's says it.
@property (nonatomic, readonly) NSString *lbToldTitle;
// What a search of the text takes: an item of that name, SKU or
// description, or with a barcode, or a unit's serial number or tag; nil for
// no text.
+ (nullable NSPredicate *)lb_matching:(nullable NSString *)text;
// The items whose SKU, or one of whose codes, a scan read (upper or lower
// case, trimmed), in every catalog.
+ (NSArray<StockItem *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context;
// Whether a reorder rule of it is due.
@property (nonatomic, readonly) BOOL lbIsDue;
@end
@interface Category (LBStockDisplay) <LBTitled>
@end
@interface Contact (LBStockDisplay) <LBTitled>
@end
@interface Customer (LBStockDisplay) <LBTitled>
@end
@interface Supplier (LBStockDisplay) <LBTitled>
@end
@interface Warehouse (LBStockDisplay) <LBTitled>
@end
// A location by its warehouse and where it is within: "Garage / Shelf A".
@interface Location (LBStockDisplay) <LBTitled>
// Its title, with its catalog's name ("Corner Workshop: Main / Default")
// where a location of another catalog has the same.
@property (nonatomic, readonly) NSString *lbToldTitle;
// The location a scan read the code of (LBTags.h), as an array: one or none.
+ (NSArray<Location *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context;
// What it is within and it, without the warehouse: "Main rack / B3".
@property (nonatomic, readonly, copy) NSString *lbPath;
// By title, each after what it is within, its numbers by what they are: A2
// before A10.
+ (NSArray<NSSortDescriptor *> *)lb_inOrder;
// What it may be within: its warehouse's others, not those within it.
@property (nonatomic, readonly, copy) NSArray<Location *> *lbContainerChoices;
@end
// Where a unit is, as its item's Units list shows it: its location's
// title in stock; out of stock, the asset it is fitted to ("Fitted to
// Damas '21"), else the asset it is ("In service: Damas '21", "Disposed:
// …"), else what took it out last ("Out: Shipment SO-GAR-0002/1").
@interface StockUnit (LBStockDisplay)
// The units a scan read, in every catalog: the one of that tag, else those
// of that serial number (unique within an item, so of two items perhaps).
+ (NSArray<StockUnit *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context;
// Which one of its item it is: its serial number, else its tag, else
// nothing.
@property (nonatomic, readonly, copy) NSString *lbCode;
@property (nonatomic, readonly, copy) NSString *lbWhereTitle;
// The asset a double-click opens: the one it is fitted to, else the one it
// is; nil, neither.
@property (nonatomic, readonly, nullable) Asset *lbShownAsset;
@end
@interface Holding (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbLocationTitle;
@end

// An order as the overview lists sales and purchases together: which it
// is, and to whom or from whom.
@interface SaleOrder (LBStockDisplay)
// How far it is shipped: "Shipped", "Partly", or nothing.
@property (nonatomic, readonly, copy) NSString *lbFilled;
@property (nonatomic, readonly, copy) NSString *lbKind;
@property (nonatomic, readonly, copy) NSString *lbParty;
@end
@interface PurchaseOrder (LBStockDisplay)
// How far it is received: "Received", "Partly", or nothing.
@property (nonatomic, readonly, copy) NSString *lbFilled;
@property (nonatomic, readonly, copy) NSString *lbKind;
@property (nonatomic, readonly, copy) NSString *lbParty;
@end
// The order an order's lines are listed in: by item, a phantom kit's
// components under its line.
@interface SaleLine (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbLineOrder;
@end
@interface PurchaseLine (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbLineOrder;
@end

// A return as its order's lists show it: "SO-GAR-0002/1", and where the
// goods came back to or went back from.
@interface CustomerReturn (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbNumber;
@property (nonatomic, readonly, copy) NSString *lbPlaceTitle;
@end
@interface SupplierReturn (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbNumber;
@property (nonatomic, readonly, copy) NSString *lbPlaceTitle;
@end

@interface Move (LBStockDisplay)
// Where it went from and to: a location's title, or nothing.
@property (nonatomic, readonly, copy) NSString *lbFromTitle;
@property (nonatomic, readonly, copy) NSString *lbToTitle;
// What made it: "Receipt PO-GAR-0001/1", "Shipment SO-GAR-0002/1",
// "Return SO-GAR-0002/1: Damaged", "Assembly", "Count CT-0003",
// "Adjustment: Lost", "Transfer".
@property (nonatomic, readonly, copy) NSString *lbWhat;
// What kind of thing made it, as the changelog filters by: one of
// +lbKinds.
@property (nonatomic, readonly, copy) NSString *lbKind;
+ (NSArray<NSString *> *)lbKinds;
// Where an adjustment was (its one location), and what it changed there:
// so many more, or (out) less.
@property (nonatomic, readonly, copy) NSString *lbPlaceTitle;
@property (nonatomic, readonly, nullable) NSDecimalNumber *lbChange;
@end

// A move as the changelog shows it: with what each of its locations held
// of its item before it and after, "Main / Default: 20 → 15".
@interface LBChange : NSObject
@property (nonatomic, readonly, strong) Move *move;
@property (nonatomic, readonly, copy) NSString *fromTitle;
@property (nonatomic, readonly, copy) NSString *toTitle;
// The moves' changes, in the order given; worked out from the oldest, so
// the moves are to be all of their items' (a catalog's).
+ (NSArray<LBChange *> *)changesOf:(NSArray<Move *> *)moves;
@end

// What the items given weigh and take up, held: in the units given (none,
// kg and m), as numbers and as text ("12.5 kg", "0.03 m³"). An item with
// no weight, or not every size, adds nothing to that total.
@interface LBStockTotals : NSObject
+ (instancetype)totalsOf:(NSArray<StockItem *> *)items weightIn:(nullable WeightUnit *)weightUnit sizeIn:(nullable SizeUnit *)sizeUnit;
@property (nonatomic, readonly, strong) NSDecimalNumber *weight;
@property (nonatomic, readonly, strong) NSDecimalNumber *volume;
@property (nonatomic, readonly, copy) NSString *weightText;
@property (nonatomic, readonly, copy) NSString *volumeText;
@end

// What a catalog holds, in figures: how many in all, worth so much at
// price and at cost (in the currency given), weighing and taking up so
// much (in the units given: LBStockTotals). The overview's, on the desktop
// and the phone.
@interface LBStockFigures : NSObject
+ (instancetype)figuresOf:(NSArray<StockItem *> *)items currency:(nullable NSString *)currency
                 weightIn:(nullable WeightUnit *)weightUnit sizeIn:(nullable SizeUnit *)sizeUnit;
@property (nonatomic, readonly, strong) NSDecimalNumber *quantity;
@property (nonatomic, readonly, copy) NSString *valueAtPrice;
@property (nonatomic, readonly, copy) NSString *valueAtCost;
@property (nonatomic, readonly, strong) LBStockTotals *totals;
// The orders of these open (drafts and confirmed): the sales first, each
// kind the latest number first.
+ (NSArray<NSManagedObject *> *)openOf:(NSArray<SaleOrder *> *)sales purchases:(NSArray<PurchaseOrder *> *)purchases;
@end

// What a count may be of: a warehouse, all of it, or one of its locations.
@interface LBCountPlace : NSObject
// Of the warehouse, all of it (location nil: its locations given), or of
// the location.
- (instancetype)initWithWarehouse:(Warehouse *)warehouse location:(nullable Location *)location locations:(NSArray<Location *> *)locations;
@property (nonatomic, readonly, strong) Warehouse *warehouse;
@property (nonatomic, readonly, strong, nullable) Location *location;
@property (nonatomic, readonly, copy) NSString *lbTitle;
// Its locations: the one, or every one of the warehouse.
@property (nonatomic, readonly, copy) NSArray<Location *> *locations;
// Every place of the warehouses, of these locations: each warehouse, then
// each of its locations.
+ (NSArray<LBCountPlace *> *)placesOf:(NSArray<Warehouse *> *)warehouses locations:(NSArray<Location *> *)locations;
@end

@interface ReorderRule (LBStockDisplay)
// "Due" when it is, else nothing.
@property (nonatomic, readonly, copy) NSString *lbDue;
@end

// A count as the Counts tab lists it: its number (CT-GAR-0001), and where:
// its location, or its whole warehouse.
@interface StockCount (LBStockDisplay)
@property (nonatomic, readonly, copy) NSString *lbNumber;
@property (nonatomic, readonly, copy) NSString *lbWhere;
@end

// Where an event's parts are taken from, as this device last chose.
@interface Event (LBPartsChoice)
// Where its parts are taken from: its parts sale's location; else where
// parts were last taken from, of the locations; else the first of them.
- (nullable Location *)lb_partsLocationAmong:(NSArray<Location *> *)locations;
// Parts taken from the location from now on: kept for the next time, and
// its parts sale's where the location is of the sale's catalog.
- (void)lb_takePartsFrom:(Location *)location;
// So many of the item used: taken from where its parts are taken from, or
// where that is of another catalog, the item's catalog's first location of
// those. The line, or nil and why.
- (nullable SaleLine *)lb_usePart:(StockItem *)item quantity:(NSDecimalNumber *)quantity among:(NSArray<Location *> *)locations
                            error:(NSError **)error;
@end

// A stock document's sort: the latest number first.
FOUNDATION_EXPORT NSArray<NSSortDescriptor *> *LBLatestNumberFirst(void);

NS_ASSUME_NONNULL_END
