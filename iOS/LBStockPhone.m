#import "LBStockPhone.h"
#import "LBProcedures.h"
#import "User+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "LBTasks.h"
#import "LBPrinting.h"

NSString * const LBCatalogDefaultsKey = @"LBCatalog";

@implementation LBStockPhone
@synthesize catalog = _catalog;

- (instancetype)init {
    [self doesNotRecognizeSelector:_cmd];
    return nil;
}

- (instancetype)initWithStore:(LBLocalStore *)store {
    if ((self = [super init])) _store = store;
    return self;
}

#pragma mark Reading

/* The objects of the class the predicate takes, those deleted here left
   out, sorted so. */
- (NSArray *)fetch:(Class)cls where:(NSPredicate *)predicate sortedBy:(NSArray<NSSortDescriptor *> *)order {
    return [cls lb_where:predicate sortedBy:order inContext:_store.context error:NULL] ?: @[];
}

- (NSPredicate *)ofCatalog {
    return [NSPredicate predicateWithFormat:@"catalog == %@", _catalog];
}

- (NSArray<Catalog *> *)catalogs {
    return [self fetch:[Catalog class] where:nil sortedBy:LBByTitle()];
}

- (Catalog *)catalog {
    if (_catalog && !_catalog.isDeleted && _catalog.managedObjectContext) return _catalog;
    return _catalog = LBKeptAmong([self catalogs], LBCatalogDefaultsKey);
}

- (void)setCatalog:(Catalog *)catalog {
    _catalog = catalog;
    [[NSUserDefaults standardUserDefaults] setObject:catalog.id.UUIDString forKey:LBCatalogDefaultsKey];
}

- (NSArray<StockItem *> *)itemsMatching:(NSString *)text {
    return [self.catalog lb_itemsMatching:text] ?: @[];
}

- (NSArray<Location *> *)locations {
    return self.catalog.lb_locations ?: @[];
}

- (NSArray<Warehouse *> *)warehouses {
    return self.catalog.lb_warehouses ?: @[];
}

- (NSArray<SaleOrder *> *)saleOrders {
    if (!self.catalog) return @[];
    return [self fetch:[SaleOrder class] where:self.ofCatalog sortedBy:LBLatestNumberFirst()];
}

- (NSArray<PurchaseOrder *> *)purchaseOrders {
    if (!self.catalog) return @[];
    return [self fetch:[PurchaseOrder class] where:self.ofCatalog sortedBy:LBLatestNumberFirst()];
}

- (NSArray<LBCountPlace *> *)countPlaces {
    return [LBCountPlace placesOf:[self warehouses] locations:[self locations]];
}

- (NSArray<Holding *> *)holdingsOf:(StockItem *)item {
    return [self fetch:[Holding class] where:[NSPredicate predicateWithFormat:@"stockItem == %@", item]
              sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"lbLocationTitle" ascending:YES] ]];
}

- (NSArray<Move *> *)movesOf:(StockItem *)item {
    return [self fetch:[Move class] where:[NSPredicate predicateWithFormat:@"stockItem == %@", item]
              sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"moment" ascending:NO] ]];
}

- (NSArray<Holding *> *)holdingsAt:(Location *)location {
    return [self fetch:[Holding class] where:[NSPredicate predicateWithFormat:@"location == %@ AND quantity != 0", location]
              sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"stockItem.itemName" ascending:YES] ]];
}

- (id)placeAmong:(NSArray *)places coded:(NSString *)code {
    Location *location = [Location lb_coded:code inContext:_store.context].firstObject;
    for (id place in location ? places : @[]) {
        if (place == location || ([place isKindOfClass:[LBCountPlace class]] && ((LBCountPlace *)place).location == location)) return place;
    }
    return nil;
}

- (NSArray<Label *> *)labelsToStickOn {
    return self.catalog.lb_labelsToStickOn ?: @[];
}

- (NSArray<StockUnit *> *)unitsOf:(StockItem *)item {
    return [self fetch:[StockUnit class] where:[NSPredicate predicateWithFormat:@"stockItem == %@", item]
              sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"serialNumber" ascending:YES] ]];
}

- (LBStockFigures *)figures {
    Catalog *catalog = self.catalog;
    return [LBStockFigures figuresOf:[self itemsMatching:nil] currency:catalog.currency weightIn:catalog.weightUnit sizeIn:catalog.sizeUnit];
}

- (NSArray<ReorderRule *> *)rulesDue {
    return self.catalog.lb_reorderRulesDue ?: @[];
}

- (NSArray<NSManagedObject *> *)ordersOpen {
    return [LBStockFigures openOf:[self saleOrders] purchases:[self purchaseOrders]];
}

#pragma mark Changing

- (StockItem *)newItem {
    return [self.catalog lb_newItemNamed:@"New Item"];
}

/* An amount typed with no currency: the catalog's, else the user's. */
- (void)completeMoney {
    NSMutableSet *changed = [NSMutableSet setWithSet:_store.context.insertedObjects];
    [changed unionSet:_store.context.updatedObjects];
    for (StockItem *item in changed) {
        if (![item isKindOfClass:[StockItem class]]) continue;
        NSString *currency = item.catalog.currency ?: _store.user.currency;
        if (item.priceAmount && !item.priceCurrency) item.priceCurrency = currency;
        if (item.unitCostAmount && !item.unitCostCurrency) item.unitCostCurrency = currency;
    }
}

- (BOOL)saveProblems:(NSArray<NSString *> **)problems {
    [self completeMoney];
    NSError *error = nil;
    if ([_store save:&error]) return YES;
    if (problems) *problems = [LBLocalStore sentencesOfError:error];
    return NO;
}

/* What a procedure made saved; nothing kept of it when it, or the save,
   refused. */
- (BOOL)did:(id)made error:(NSError *)error problems:(NSArray<NSString *> **)problems {
    if (made && [self saveProblems:problems]) return YES;
    if (!made && problems) *problems = error ? [LBLocalStore sentencesOfError:error] : @[ @"Refused." ];
    [_store.context rollback];
    return NO;
}

- (BOOL)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer problems:(NSArray<NSString *> **)problems {
    if (_store.context.hasChanges && ![self saveProblems:problems]) return NO;
    NSError *error = nil;
    if ([[[LBPrinting alloc] initWithStore:_store] printLabelsOf:things on:printer error:&error]) return YES;
    if (problems) *problems = @[ error.localizedDescription ?: @"Not printed." ];
    return NO;
}

- (BOOL)stuckOnCoded:(NSString *)code problems:(NSArray<NSString *> **)problems {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    for (Label *label in [self labelsToStickOn]) {
        if (![label.lbCode isEqualToString:read]) continue;
        [label lb_stuckOnAt:LBNow()];
        return [self saveProblems:problems];
    }
    if (problems) *problems = @[ [NSString stringWithFormat:@"No label to stick on has the code %@.", read] ];
    return NO;
}

- (BOOL)adjust:(StockItem *)item by:(NSDecimalNumber *)quantity at:(Location *)location reason:(NSString *)reason
      problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Move *move = [item lb_adjust:quantity at:location reason:reason note:nil by:_store.user at:LBNow() error:&error];
    return [self did:move error:error problems:problems];
}

- (BOOL)transfer:(StockItem *)item quantity:(NSDecimalNumber *)quantity from:(Location *)from to:(Location *)to
        problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Move *move = [item lb_transfer:quantity from:from to:to by:_store.user at:LBNow() error:&error];
    return [self did:move error:error problems:problems];
}

/* The order's step, its facts saved, submitted to its process's open task:
   what went wrong with that only said, the facts being kept. */
- (void)submit:(NSString *)formName on:(NSManagedObject *)object of:(NSManagedObject *)order given:(NSDictionary *)given
      problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    if ([LBTasks submitForm:formName on:[[object valueForKey:@"id"] UUIDString] about:[[order valueForKey:@"id"] UUIDString] given:given asking:3
                      store:_store waiting:NULL submitted:NULL error:&error]) return;
    if (problems) *problems = error ? [LBLocalStore sentencesOfError:error] : @[ @"Its process was not told." ];
}

- (BOOL)confirm:(NSManagedObject *)order problems:(NSArray<NSString *> **)problems {
    if (problems) *problems = nil;
    BOOL sale = [order isKindOfClass:[SaleOrder class]];
    NSError *error = nil;
    BOOL confirmed = sale ? [(SaleOrder *)order lb_confirm:&error] : [(PurchaseOrder *)order lb_confirm:&error];
    if (![self did:confirmed ? order : nil error:error problems:problems]) return NO;
    [self submit:sale ? @"ConfirmSaleOrder" : @"ConfirmPurchaseOrder" on:order of:order given:@{} problems:problems];
    return YES;
}

- (BOOL)ship:(SaleOrder *)order lines:(NSDictionary<NSUUID *, NSDecimalNumber *> *)lines from:(Location *)location
    problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Shipment *shipment = [order lb_shipLines:lines from:location on:LBNow() by:_store.user at:LBNow() error:&error];
    if (![self did:shipment error:error problems:problems]) return NO;
    [self submit:@"ShipGoods" on:shipment of:order given:@{ @"saleOrder" : order.id.UUIDString ?: @"" } problems:problems];
    return YES;
}

- (BOOL)receive:(PurchaseOrder *)order lines:(NSDictionary<NSUUID *, NSDecimalNumber *> *)lines at:(Location *)location
       problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    Receipt *receipt = [order lb_receiveLines:lines at:location on:LBNow() by:_store.user at:LBNow() error:&error];
    if (![self did:receipt error:error problems:problems]) return NO;
    [self submit:@"ReceiveGoods" on:receipt of:order given:@{ @"purchaseOrder" : order.id.UUIDString ?: @"" } problems:problems];
    return YES;
}

- (StockCount *)count:(LBCountPlace *)place found:(NSArray<LBCounted *> *)found problems:(NSArray<NSString *> **)problems {
    NSError *error = nil;
    StockCount *count = [place.warehouse lb_countLocation:place.location found:found on:LBNow() by:_store.user at:LBNow() error:&error];
    return [self did:count error:error problems:problems] ? count : nil;
}

@end
