#import "LBStockDisplay.h"
#import "VehicleKind+CoreDataClass.h"
#import "LBProcedures.h"
#import "LBTags.h"

@implementation Catalog (LBStockDisplay)

- (NSArray<StockItem *> *)lb_itemsMatching:(NSString *)text {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"catalog == %@", self];
    NSPredicate *matching = [StockItem lb_matching:text];
    if (matching) predicate = [NSCompoundPredicate andPredicateWithSubpredicates:@[ predicate, matching ]];
    NSArray *byName = @[ [NSSortDescriptor sortDescriptorWithKey:@"itemName" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)] ];
    return [StockItem lb_where:predicate sortedBy:byName inContext:self.managedObjectContext error:NULL] ?: @[];
}

- (NSArray<Warehouse *> *)lb_warehouses {
    return [Warehouse lb_where:[NSPredicate predicateWithFormat:@"catalog == %@", self] sortedBy:LBByTitle()
                     inContext:self.managedObjectContext error:NULL] ?: @[];
}

- (NSArray<Location *> *)lb_locations {
    return [Location lb_where:[NSPredicate predicateWithFormat:@"warehouse.catalog == %@", self] sortedBy:[Location lb_inOrder]
                    inContext:self.managedObjectContext error:NULL] ?: @[];
}

- (NSArray<ReorderRule *> *)lb_reorderRulesDue {
    return [ReorderRule lb_where:[NSPredicate predicateWithFormat:@"warehouse.catalog == %@ AND isDue == YES", self]
                        sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"stockItem.itemName" ascending:YES
                                                                          selector:@selector(localizedCaseInsensitiveCompare:)] ]
                       inContext:self.managedObjectContext error:NULL] ?: @[];
}
- (NSString *)lbTitle { return self.catalogName ?: @""; }
@end

/* An object's title, with its catalog's name where another of the entity
   in another catalog has the same title. */
static NSString *LBToldTitle(NSManagedObject *object, NSString *title, Catalog *catalog, Catalog * (^catalogOf)(id)) {
    NSManagedObjectContext *context = object.managedObjectContext;
    if (!context || !catalog.catalogName.length) return title;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:object.entity.name];
    for (id other in [context executeFetchRequest:fetch error:NULL] ?: @[]) {
        if (other != object && catalogOf(other) != catalog && [[other lbTitle] isEqualToString:title])
            return [NSString stringWithFormat:@"%@: %@", catalog.catalogName, title];
    }
    return title;
}

@implementation StockItem (LBStockDisplay)

+ (NSPredicate *)lb_matching:(NSString *)text {
    if (!text.length) return nil;
    return [NSPredicate predicateWithFormat:@"itemName CONTAINS[cd] %@ OR sku CONTAINS[cd] %@ OR descriptionValue CONTAINS[cd] %@ "
                                            @"OR ANY itemCodes.codeText ==[c] %@ OR ANY stockUnits.serialNumber ==[c] %@ "
                                            @"OR ANY stockUnits.assetTag ==[c] %@",
                                            text, text, text, text, text, text];
}
+ (NSArray<StockItem *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length) return @[];
    return [self lb_where:[NSPredicate predicateWithFormat:@"sku ==[c] %@ OR ANY itemCodes.codeText ==[c] %@", read, read] sortedBy:LBByTitle()
                inContext:context error:NULL] ?: @[];
}
- (NSString *)lbToldTitle {
    return LBToldTitle(self, self.lbTitle ?: @"", self.catalog, ^Catalog *(StockItem *other) { return other.catalog; });
}
- (NSString *)lbTitle { return self.itemName ?: @""; }

- (BOOL)lbIsDue {
    for (ReorderRule *rule in self.reorderRules) {
        if (rule.isDue) return YES;
    }
    return NO;
}
@end

@implementation Category (LBStockDisplay)
- (NSString *)lbTitle {
    return self.parent ? [NSString stringWithFormat:@"%@ / %@", self.parent.lbTitle, self.categoryName ?: @""] : self.categoryName ?: @"";
}
@end

@implementation Contact (LBStockDisplay)
- (NSString *)lbTitle { return self.contactName ?: @""; }
@end

@implementation Customer (LBStockDisplay)
- (NSString *)lbTitle { return self.contact.lbTitle ?: @""; }
@end

@implementation Supplier (LBStockDisplay)
- (NSString *)lbTitle { return self.contact.lbTitle ?: @""; }
@end

@implementation Warehouse (LBStockDisplay)
- (NSString *)lbTitle { return self.warehouseName ?: @""; }
@end

@implementation Location (LBStockDisplay)
+ (NSArray<Location *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context {
    Location *tagged = [LBTags locationTagged:code inContext:context];
    return tagged ? @[ tagged ] : @[];
}
- (NSString *)lbToldTitle {
    return LBToldTitle(self, self.lbTitle ?: @"", self.warehouse.catalog, ^Catalog *(Location *other) { return other.warehouse.catalog; });
}
- (NSString *)lbPath {
    NSMutableArray *names = [NSMutableArray array];
    for (Location *at = self; at; at = at.container) [names insertObject:at.locationName ?: @"" atIndex:0];
    return [names componentsJoinedByString:@" / "];
}
- (NSString *)lbTitle {
    return self.warehouse ? [NSString stringWithFormat:@"%@ / %@", self.warehouse.lbTitle, self.lbPath] : self.lbPath;
}
+ (NSArray<NSSortDescriptor *> *)lb_inOrder {
    return @[ [NSSortDescriptor sortDescriptorWithKey:@"lbTitle" ascending:YES selector:@selector(localizedStandardCompare:)] ];
}
- (NSArray<Location *> *)lbContainerChoices {
    NSMutableArray *choices = [NSMutableArray array];
    for (Location *each in self.warehouse.locations) {
        if (!each.isDeleted && ![each lb_isIn:self]) [choices addObject:each];
    }
    return [choices sortedArrayUsingDescriptors:[Location lb_inOrder]];
}
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbContainerChoices {
    return [NSSet setWithObjects:@"warehouse", @"warehouse.locations", nil];
}
@end

@implementation StockUnit (LBStockDisplay)
+ (NSArray<StockUnit *> *)lb_coded:(NSString *)code inContext:(NSManagedObjectContext *)context {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length) return @[];
    NSArray *byItem = @[ [NSSortDescriptor sortDescriptorWithKey:@"stockItem.itemName" ascending:YES] ];
    /* A tag is one unit's; a serial, one of each item's. */
    StockUnit *tagged = [LBTags unitTagged:read inContext:context];
    if (tagged) return @[ tagged ];
    return [self lb_where:[NSPredicate predicateWithFormat:@"serialNumber ==[c] %@", read] sortedBy:byItem inContext:context error:NULL] ?: @[];
}
- (NSString *)lbCode {
    return self.serialNumber.length ? self.serialNumber : self.assetTag ?: @"";
}
- (NSString *)lbWhereTitle {
    if (self.location) return self.location.lbTitle;
    Asset *host = [self lb_fittedTo];
    if (host) return [NSString stringWithFormat:@"Fitted to %@", host.lbTitle.length ? host.lbTitle : @"New Asset"];
    Asset *asset = self.asset;
    if (asset && !asset.isDeleted) {
        NSString *name = asset.lbTitle.length ? asset.lbTitle : @"New Asset";
        return [NSString stringWithFormat:asset.disposalDate ? @"Disposed: %@" : @"In service: %@", name];
    }
    Move *last = nil;
    for (Move *move in self.moves) {
        if (move.isDeleted || !move.moment) continue;
        if (!last || [move.moment compare:last.moment] == NSOrderedDescending) last = move;
    }
    return last ? [NSString stringWithFormat:@"Out: %@", last.lbWhat] : @"Not in stock";
}
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbWhereTitle {
    return [NSSet setWithObjects:@"location", @"location.lbTitle", @"asset", @"asset.vehicleName", @"asset.disposalDate", @"componentChanges", @"wasRemovedByComponentChanges", @"moves", nil];
}
- (Asset *)lbShownAsset {
    if (self.location) return nil;
    Asset *asset = [self lb_fittedTo] ?: self.asset;
    return asset.isDeleted ? nil : asset;
}
@end

@implementation Holding (LBStockDisplay)
- (NSString *)lbLocationTitle { return self.location.lbTitle ?: @""; }
@end

@implementation SaleOrder (LBStockDisplay)
- (NSString *)lbFilled { return self.isFullyShipped ? @"Shipped" : self.isPartlyShipped ? @"Partly" : @""; }
- (NSString *)lbKind { return @"Sale"; }
- (NSString *)lbParty { return self.customer.lbTitle ?: @""; }
@end

@implementation PurchaseOrder (LBStockDisplay)
- (NSString *)lbFilled { return self.isFullyReceived ? @"Received" : self.isPartlyReceived ? @"Partly" : @""; }
- (NSString *)lbKind { return @"Purchase"; }
- (NSString *)lbParty { return self.supplier.lbTitle ?: @""; }
@end

@implementation SaleLine (LBStockDisplay)
- (NSString *)lbLineOrder {
    NSString *own = self.stockItem.itemName ?: @"";
    if (!self.expandedFrom) return [own stringByAppendingString:@" 0"];
    return [NSString stringWithFormat:@"%@ 1 %@", self.expandedFrom.stockItem.itemName ?: @"", own];
}
@end

@implementation PurchaseLine (LBStockDisplay)
- (NSString *)lbLineOrder { return self.stockItem.itemName ?: @""; }
@end

@implementation Move (LBStockDisplay)

- (NSString *)lbFromTitle { return self.source.lbTitle ?: @""; }
- (NSString *)lbToTitle { return self.destination.lbTitle ?: @""; }

- (NSString *)lbWhat {
    if (self.receipt) {
        return [NSString stringWithFormat:@"Receipt %@/%d", self.receipt.purchaseOrder.lb_number ?: @"", self.receipt.runningNumber];
    }
    if (self.shipment) {
        return [NSString stringWithFormat:@"Shipment %@/%d", self.shipment.saleOrder.lb_number ?: @"", self.shipment.runningNumber];
    }
    if (self.customerReturn) return [NSString stringWithFormat:@"Return %@: %@", self.customerReturn.lbNumber, self.customerReturn.returnReason ?: @""];
    if (self.supplierReturn) return [NSString stringWithFormat:@"Return %@: %@", self.supplierReturn.lbNumber, self.supplierReturn.returnReason ?: @""];
    if (self.assembly) return self.assembly.isADisassembly ? @"Taken apart" : @"Assembly";
    if (self.stockCount) return [NSString stringWithFormat:@"Count %@", self.stockCount.lbNumber];
    if (self.adjustmentReason) return [NSString stringWithFormat:@"Adjustment: %@", self.adjustmentReason];
    return @"Transfer";
}

+ (NSArray<NSString *> *)lbKinds {
    return @[ @"Receipt", @"Shipment", @"Return", @"Assembly", @"Count", @"Adjustment", @"Transfer" ];
}

- (NSString *)lbKind {
    if (self.receipt) return @"Receipt";
    if (self.shipment) return @"Shipment";
    if (self.customerReturn || self.supplierReturn) return @"Return";
    if (self.assembly) return @"Assembly";
    if (self.stockCount) return @"Count";
    if (self.adjustmentReason) return @"Adjustment";
    return @"Transfer";
}

- (NSString *)lbPlaceTitle {
    return (self.destination ?: self.source).lbTitle ?: @"";
}

- (NSDecimalNumber *)lbChange {
    if (self.destination || !self.moved) return self.moved;
    return [[NSDecimalNumber zero] decimalNumberBySubtracting:self.moved];
}

@end

@implementation CustomerReturn (LBStockDisplay)
- (NSString *)lbNumber { return [NSString stringWithFormat:@"%@/%d", self.saleOrder.lb_number ?: @"", self.runningNumber]; }
- (NSString *)lbPlaceTitle { return self.returnedTo.lbTitle ?: @""; }
@end

@implementation SupplierReturn (LBStockDisplay)
- (NSString *)lbNumber { return [NSString stringWithFormat:@"%@/%d", self.purchaseOrder.lb_number ?: @"", self.runningNumber]; }
- (NSString *)lbPlaceTitle { return self.returnedFrom.lbTitle ?: @""; }
@end

@implementation ReorderRule (LBStockDisplay)
- (NSString *)lbDue { return self.isDue ? @"Due" : @""; }
@end

@implementation StockCount (LBStockDisplay)

- (NSString *)lbNumber {
    return [self.warehouse.catalog lb_numberOfKind:@"CT" running:self.runningNumber] ?: @"";
}

- (NSString *)lbWhere {
    if (self.countedLocation) return self.countedLocation.lbTitle;
    return [NSString stringWithFormat:@"%@ (all of it)", self.warehouse.lbTitle ?: @""];
}

@end

@implementation LBChange

- (instancetype)initWithMove:(Move *)move from:(NSString *)from to:(NSString *)to {
    if ((self = [super init])) {
        _move = move;
        _fromTitle = [from copy];
        _toTitle = [to copy];
    }
    return self;
}

/* "Place: before → after", what the move does to the place's count of its
   item, kept in held. */
static NSString *LBStep(Location *place, Move *move, BOOL in, NSMutableDictionary *held) {
    if (!place) return @"";
    NSArray *key = @[ move.stockItem.objectID ?: [NSNull null], place.objectID ];
    NSDecimalNumber *before = held[key] ?: [NSDecimalNumber zero];
    NSDecimalNumber *moved = move.moved ?: [NSDecimalNumber zero];
    NSDecimalNumber *after = in ? [before decimalNumberByAdding:moved] : [before decimalNumberBySubtracting:moved];
    held[key] = after;
    return [NSString stringWithFormat:@"%@: %@ \u2192 %@", place.lbTitle, before, after];
}

+ (NSArray<LBChange *> *)changesOf:(NSArray<Move *> *)moves {
    NSSortDescriptor *oldest = [NSSortDescriptor sortDescriptorWithKey:NSStringFromSelector(@selector(moment)) ascending:YES];
    NSMutableDictionary *held = [NSMutableDictionary dictionary];
    NSMapTable *made = [NSMapTable strongToStrongObjectsMapTable];
    for (Move *move in [moves sortedArrayUsingDescriptors:@[ oldest ]]) {
        NSString *from = LBStep(move.source, move, NO, held);
        NSString *to = LBStep(move.destination, move, YES, held);
        [made setObject:[[LBChange alloc] initWithMove:move from:from to:to] forKey:move];
    }
    NSMutableArray *changes = [NSMutableArray arrayWithCapacity:moves.count];
    for (Move *move in moves) [changes addObject:[made objectForKey:move]];
    return changes;
}

@end

@implementation LBStockTotals

/* So many of the unit's factor (kg, or m, of one). */
static NSDecimalNumber *LBInBase(NSDecimalNumber *quantity, NSDecimalNumber *factor) {
    return factor ? [quantity decimalNumberByMultiplyingBy:factor] : quantity;
}

static NSDecimalNumber *LBRounded(NSDecimalNumber *number) {
    NSDecimalNumberHandler *three = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain scale:3 raiseOnExactness:NO
                                                                                    raiseOnOverflow:NO raiseOnUnderflow:NO
                                                                                 raiseOnDivideByZero:NO];
    return [number decimalNumberByRoundingAccordingToBehavior:three];
}

+ (instancetype)totalsOf:(NSArray<StockItem *> *)items weightIn:(WeightUnit *)weightUnit sizeIn:(SizeUnit *)sizeUnit {
    NSDecimalNumber *kilograms = [NSDecimalNumber zero], *cubicMetres = [NSDecimalNumber zero];
    for (StockItem *item in items) {
        NSDecimalNumber *held = item.totalQuantity;
        if (!held) continue;
        if (item.weightQuantity) {
            kilograms = [kilograms decimalNumberByAdding:[held decimalNumberByMultiplyingBy:LBInBase(item.weightQuantity, item.weightWeightUnit.factor)]];
        }
        if (item.lengthQuantity && item.widthQuantity && item.heightQuantity) {
            NSDecimalNumber *each = [[LBInBase(item.lengthQuantity, item.lengthSizeUnit.factor)
                decimalNumberByMultiplyingBy:LBInBase(item.widthQuantity, item.widthSizeUnit.factor)]
                decimalNumberByMultiplyingBy:LBInBase(item.heightQuantity, item.heightSizeUnit.factor)];
            cubicMetres = [cubicMetres decimalNumberByAdding:[held decimalNumberByMultiplyingBy:each]];
        }
    }
    LBStockTotals *totals = [[self alloc] init];
    NSDecimalNumber *perWeight = weightUnit.factor, *perSize = sizeUnit.factor;
    totals->_weight = LBRounded(perWeight ? [kilograms decimalNumberByDividingBy:perWeight] : kilograms);
    NSDecimalNumber *perVolume = perSize ? [[perSize decimalNumberByMultiplyingBy:perSize] decimalNumberByMultiplyingBy:perSize] : nil;
    totals->_volume = LBRounded(perVolume ? [cubicMetres decimalNumberByDividingBy:perVolume] : cubicMetres);
    totals->_weightText = [NSString stringWithFormat:@"%@ %@", totals->_weight, weightUnit.code ?: @"kg"];
    totals->_volumeText = [NSString stringWithFormat:@"%@ %@\u00B3", totals->_volume, sizeUnit.code ?: @"m"];
    return totals;
}

@end

@implementation LBStockFigures

+ (instancetype)figuresOf:(NSArray<StockItem *> *)items currency:(NSString *)currency weightIn:(WeightUnit *)weightUnit sizeIn:(SizeUnit *)sizeUnit {
    NSDecimalNumber *quantity = [NSDecimalNumber zero], *atPrice = [NSDecimalNumber zero], *atCost = [NSDecimalNumber zero];
    for (StockItem *item in items) {
        NSDecimalNumber *held = item.totalQuantity ?: [NSDecimalNumber zero];
        quantity = [quantity decimalNumberByAdding:held];
        if (item.priceAmount) atPrice = [atPrice decimalNumberByAdding:[held decimalNumberByMultiplyingBy:item.priceAmount]];
        if (item.unitCostAmount) atCost = [atCost decimalNumberByAdding:[held decimalNumberByMultiplyingBy:item.unitCostAmount]];
    }
    LBStockFigures *figures = [[self alloc] init];
    figures->_quantity = quantity;
    figures->_valueAtPrice = [NSString stringWithFormat:@"%@ %@", atPrice, currency ?: @""];
    figures->_valueAtCost = [NSString stringWithFormat:@"%@ %@", atCost, currency ?: @""];
    figures->_totals = [LBStockTotals totalsOf:items weightIn:weightUnit sizeIn:sizeUnit];
    return figures;
}

+ (NSArray<NSManagedObject *> *)openOf:(NSArray<SaleOrder *> *)sales purchases:(NSArray<PurchaseOrder *> *)purchases {
    NSPredicate *open = [NSPredicate predicateWithFormat:@"orderState IN %@", @[ @"Draft", @"Confirmed" ]];
    NSArray *latest = @[ [NSSortDescriptor sortDescriptorWithKey:@"runningNumber" ascending:NO] ];
    NSArray<NSManagedObject *> *openSales = [[sales filteredArrayUsingPredicate:open] sortedArrayUsingDescriptors:latest];
    NSArray<NSManagedObject *> *openPurchases = [[purchases filteredArrayUsingPredicate:open] sortedArrayUsingDescriptors:latest];
    return [openSales arrayByAddingObjectsFromArray:openPurchases];
}

@end

@implementation LBCountPlace

- (instancetype)initWithWarehouse:(Warehouse *)warehouse location:(Location *)location locations:(NSArray<Location *> *)locations {
    if ((self = [super init])) {
        _warehouse = warehouse;
        _location = location;
        _locations = location ? @[ location ] : [locations copy];
    }
    return self;
}

+ (NSArray<LBCountPlace *> *)placesOf:(NSArray<Warehouse *> *)warehouses locations:(NSArray<Location *> *)locations {
    NSMutableArray *places = [NSMutableArray array];
    for (Warehouse *warehouse in warehouses) {
        NSArray *its = [locations filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"warehouse == %@", warehouse]];
        [places addObject:[[LBCountPlace alloc] initWithWarehouse:warehouse location:nil locations:its]];
        for (Location *place in its) [places addObject:[[LBCountPlace alloc] initWithWarehouse:warehouse location:place locations:its]];
    }
    return places;
}

- (NSString *)lbTitle {
    return _location ? _location.lbTitle : [NSString stringWithFormat:@"%@ (all of it)", _warehouse.lbTitle];
}

/* The same place however often the list is made: a pop-up keeps it. */
- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[LBCountPlace class]] && ((LBCountPlace *)other).warehouse == _warehouse
           && ((LBCountPlace *)other).location == _location;
}

- (NSUInteger)hash {
    return _warehouse.hash ^ _location.hash;
}

@end

/* Defaults: where parts were last taken from (a location's id). */
static NSString * const LBPartsLocationDefaultsKey = @"LBPartsLocation";

@implementation Event (LBPartsChoice)

- (Location *)lb_partsLocationAmong:(NSArray<Location *> *)locations {
    Location *from = self.lb_partsSale.shipsFrom;
    if (from) return from;
    return LBKeptAmong(locations, LBPartsLocationDefaultsKey);
}

- (void)lb_takePartsFrom:(Location *)location {
    [[NSUserDefaults standardUserDefaults] setObject:location.id.UUIDString forKey:LBPartsLocationDefaultsKey];
    SaleOrder *sale = self.lb_partsSale;
    if (sale && location.warehouse.catalog == sale.catalog) sale.shipsFrom = location;
}

- (SaleLine *)lb_usePart:(StockItem *)item quantity:(NSDecimalNumber *)quantity among:(NSArray<Location *> *)locations error:(NSError **)error {
    Location *from = [self lb_partsLocationAmong:locations];
    if (from.warehouse.catalog != item.catalog) {
        from = nil;
        for (Location *location in locations) {
            if (!from && location.warehouse.catalog == item.catalog) from = location;
        }
    }
    if (!from) {
        LBFail(error, @"Its catalog has no location to take it from.");
        return nil;
    }
    return [self lb_usePart:item quantity:quantity from:from error:error];
}

@end

NSArray<NSSortDescriptor *> *LBLatestNumberFirst(void) {
    return @[ [NSSortDescriptor sortDescriptorWithKey:@"runningNumber" ascending:NO] ];
}

@implementation EquipmentClass (LBStockDisplay)
+ (NSArray<NSString *> *)lb_namesOfVehicles:(BOOL)vehicles inContext:(NSManagedObjectContext *)context {
    NSMutableArray *names = [NSMutableArray array];
    for (EquipmentClass *each in [self lb_where:nil sortedBy:nil inContext:context error:NULL]) {
        if (each.name && [each isKindOfClass:[VehicleKind class]] == vehicles) [names addObject:each.name];
    }
    return [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
@end
