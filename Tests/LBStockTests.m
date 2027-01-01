// The stock model's derivations and rules checked over a store of the
// model's own, each change saved as the server saves one (the generated
// orm_prepareForSave:, then save:). An XCTest suite (Tests/LBTestCase.h).
//
// - holdings: what the moves leave; a move out of more than is there, or
//   where its item has no holding, refused;
// - kits: how many each can make, whole batches of its scarcest component
//   times its yield; what it contains; one containing itself refused;
// - a phantom kit is never moved;
// - a phantom kit's sale line expanded into its components' lines, shipped
//   in part and then in full: the kits shipped worked back from them
//   (contracted), what is outstanding, and the order partly, then fully,
//   shipped;
// - committed, incoming, available and short, and a reorder rule due;
// - a count's adjustments, and adjustments of reason Count only in one;
// - the procedures (Shared/LBStockProcedures.h): adjust, transfer, assemble
//   and take apart; orders numbered, confirmed (phantom kits expanded),
//   shipped and received in parts, closed, cancelled; counts; reordering;
//   each refusal; what they make named by what it is made of;
// - parts used by a service or a tyre change: a sale of them to the
//   vehicle owner's customer (the contact that stands for them, made),
//   shipped as the event is saved, on its day; the service's cost with
//   them; more than is held, and a used part reduced, refused;
// - a work order's parts reserved: a draft's nothing, a planned one's
//   committed and not shipped (more than is held too: short), a cancelled
//   one's given back, a done one's shipped;
// - codes and labels: a code made once, of one thing; a label printed, to be
//   stuck on, and once more when it is printed again; gone with its thing.

#import <Foundation/Foundation.h>
#import "StockUnit+CoreDataClass.h"
#import "LBProcedures.h"
#import "ComponentChange+CoreDataClass.h"
#import <CoreData/CoreData.h>
#import "LBTestCase.h"
#import "LogbookValidation.h"
#import "LBStockProcedures.h"
#import "LBStockDisplay.h"
#import "User+CoreDataClass.h"
#import "Catalog+CoreDataClass.h"
#import "Customer+CoreDataClass.h"
#import "Warehouse+CoreDataClass.h"
#import "Location+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "KitLine+CoreDataClass.h"
#import "Holding+CoreDataClass.h"
#import "SaleOrder+CoreDataClass.h"
#import "SaleLine+CoreDataClass.h"
#import "Shipment+CoreDataClass.h"
#import "Move+CoreDataClass.h"
#import "Contact+CoreDataClass.h"
#import "Supplier+CoreDataClass.h"
#import "PurchaseOrder+CoreDataClass.h"
#import "PurchaseLine+CoreDataClass.h"
#import "StockCount+CoreDataClass.h"
#import "ReorderRule+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "TyreChange+CoreDataClass.h"
#import "TyreSet+CoreDataClass.h"
#import "Expense+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "CostKind+CoreDataClass.h"
#import "WarehouseStaff+CoreDataClass.h"
#import "LBShelves.h"
#import "LBLabels.h"



#pragma mark A store

/* A context over a new SQLite store, its reference data seeded. */
static NSManagedObjectContext *LBNewStore(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                                 [NSString stringWithFormat:@"lb-stock-%@.sqlite", [NSProcessInfo processInfo].globallyUniqueString]];
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:[LBTestCase model]];
    NSError *error = nil;
    if (![coordinator addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:[NSURL fileURLWithPath:path] options:nil
                                           error:&error]) {
        [NSException raise:NSInternalInconsistencyException format:@"no store at %@: %@", path, error.localizedDescription];
    }
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    context.persistentStoreCoordinator = coordinator;
    if (![LogbookReferenceData seedContext:context error:&error] || ![context save:&error]) {
        [NSException raise:NSInternalInconsistencyException format:@"not seeded: %@", error.localizedDescription];
    }
    return context;
}

/* A save's failure, each violation said. */
static NSString *LBSaid(NSError *error) {
    NSArray *each = error.userInfo[NSDetailedErrorsKey];
    if (!each.count) return error.localizedDescription;
    NSMutableArray *said = [NSMutableArray array];
    for (NSError *e in each) [said addObject:e.localizedDescription];
    return [said componentsJoinedByString:@"; "];
}

/* Saved as the server saves; refused, rolled back, and why in *why. */
static BOOL LBSave(NSManagedObjectContext *context, NSString **why) {
    NSError *error = nil;
    BOOL saved = [context orm_prepareForSave:&error] && [context save:&error];
    if (!saved) {
        if (why) *why = LBSaid(error);
        [context rollback];
    }
    return saved;
}

static id LBInsert(Class cls, NSManagedObjectContext *context) {
    id object = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass(cls) inManagedObjectContext:context];
    if ([object respondsToSelector:@selector(setId:)] && ![object valueForKey:@"id"]) [object setValue:[NSUUID UUID] forKey:@"id"];
    return object;
}

static NSDecimalNumber *LBN(NSString *text) {
    return [NSDecimalNumber decimalNumberWithString:text];
}

static BOOL LBSame(NSDecimalNumber *number, NSString *text) {
    return text ? number && [number compare:LBN(text)] == NSOrderedSame : number == nil;
}

#pragma mark The stock

typedef struct {
    __unsafe_unretained NSManagedObjectContext *context;
    __unsafe_unretained User *anna;
    __unsafe_unretained Catalog *catalog;
    __unsafe_unretained Warehouse *warehouse;
    __unsafe_unretained Location *shelf;
} LBStock;

static StockItem *LBItem(LBStock *stock, NSString *name) {
    StockItem *item = LBInsert([StockItem class], stock->context);
    item.itemName = name;
    item.catalog = stock->catalog;
    item.created = [NSDate date];
    item.sku = [stock->catalog lb_nextSKU];
    return item;
}

static KitLine *LBTakes(LBStock *stock, StockItem *kit, NSString *perBatch, StockItem *component) {
    KitLine *line = LBInsert([KitLine class], stock->context);
    line.kit = kit;
    line.component = component;
    line.perBatch = LBN(perBatch);
    return line;
}

/* The item's holding on the shelf: made where there is none. */
static Holding *LBHolding(LBStock *stock, StockItem *item) {
    for (Holding *holding in item.holdings) {
        if (holding.location == stock->shelf) return holding;
    }
    Holding *holding = LBInsert([Holding class], stock->context);
    holding.stockItem = item;
    holding.location = stock->shelf;
    return holding;
}

/* An adjustment on the shelf: so many in (more than none) or out (less),
   for the reason. */
static Move *LBAdjust(LBStock *stock, StockItem *item, NSString *quantity, NSString *reason) {
    LBHolding(stock, item);
    Move *move = LBInsert([Move class], stock->context);
    move.stockItem = item;
    BOOL out = [quantity hasPrefix:@"-"];
    move.moved = LBN(out ? [quantity substringFromIndex:1] : quantity);
    if (out) move.source = stock->shelf; else move.destination = stock->shelf;
    move.moment = [NSDate date];
    move.user = stock->anna;
    move.adjustmentReason = reason;
    return move;
}

static void LBKeep(LBStock *stock, StockItem *item, NSString *quantity) {
    LBAdjust(stock, item, quantity, @"Opening");
}

static NSDecimalNumber *LBHeld(LBStock *stock, StockItem *item) {
    return LBHolding(stock, item).quantity;
}

static Move *LBShip(LBStock *stock, Shipment *shipment, SaleLine *line, NSString *quantity) {
    Move *move = LBInsert([Move class], stock->context);
    move.stockItem = line.stockItem;
    move.moved = LBN(quantity);
    move.source = stock->shelf;
    move.moment = [NSDate date];
    move.user = stock->anna;
    move.shipment = shipment;
    move.saleLine = line;
    return move;
}

static void LBKits(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Workshop";
    catalog.catalogOwner = anna;
    stock.catalog = catalog;
    Warehouse *warehouse = LBInsert([Warehouse class], context);
    warehouse.warehouseName = @"Garage";
    warehouse.catalog = catalog;
    stock.warehouse = warehouse;
    Location *shelf = LBInsert([Location class], context);
    shelf.locationName = @"Shelf A";
    shelf.warehouse = warehouse;
    stock.shelf = shelf;

    /* A mount: 4 bolts and a bracket make one. Pieces: a roll yields 20.
       A bundle, a phantom: 2 bolts and a bracket. */
    StockItem *bolt = LBItem(&stock, @"Bolt");
    StockItem *bracket = LBItem(&stock, @"Bracket");
    StockItem *roll = LBItem(&stock, @"Roll");
    StockItem *mount = LBItem(&stock, @"Mount");
    StockItem *piece = LBItem(&stock, @"Piece");
    StockItem *bundle = LBItem(&stock, @"Bundle");
    LBTakes(&stock, mount, @"4", bolt);
    LBTakes(&stock, mount, @"1", bracket);
    LBTakes(&stock, piece, @"1", roll);
    piece.yield = LBN(@"20");
    LBTakes(&stock, bundle, @"2", bolt);
    LBTakes(&stock, bundle, @"1", bracket);
    bundle.isAPhantomKit = YES;
    LBKeep(&stock, bolt, @"10");
    LBKeep(&stock, bracket, @"3");
    LBKeep(&stock, roll, @"2");
    NSString *why = nil;
    LBCheck(@"kits saved, their stock come in", LBSave(context, &why), why);
    LBCheck(@"the bolts' holding: 10, as their move left it", LBSame(LBHeld(&stock, bolt), @"10"), LBHeld(&stock, bolt));
    LBCheck(@"a mount: 2, the bolts' whole batches (10 / 4), fewer than the brackets' 3", LBSame(mount.makeable, @"2"),
            mount.makeable);
    LBCheck(@"pieces: 2 rolls, 20 each", LBSame(piece.makeable, @"40"), piece.makeable);
    LBCheck(@"a bundle: 3, as many as brackets", LBSame(bundle.makeable, @"3"), bundle.makeable);
    LBCheck(@"a bolt makes nothing: no kit", bolt.makeable == nil, bolt.makeable);
    LBCheck(@"a mount contains bolts and brackets", [mount.containeds isEqualToSet:[NSSet setWithObjects:bolt, bracket, nil]],
            [mount.containeds valueForKey:@"itemName"]);

    /* None of its components gone: a kit makes none. */
    LBAdjust(&stock, bracket, @"-3", @"Damaged");
    LBCheck(@"brackets damaged, all three: saved", LBSave(context, &why), why);
    LBCheck(@"none held", LBSame(LBHeld(&stock, bracket), @"0"), LBHeld(&stock, bracket));
    LBCheck(@"then a mount makes none", LBSame(mount.makeable, @"0"), mount.makeable);
    LBAdjust(&stock, bracket, @"3", @"Found");
    LBCheck(@"brackets found: saved", LBSave(context, &why), why);

    /* Out of more than is there; where nothing is held. */
    LBAdjust(&stock, bolt, @"-11", @"Lost");
    why = nil;
    LBCheck(@"11 bolts lost of 10 is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);
    Move *nowhere = LBInsert([Move class], context);
    nowhere.stockItem = mount;
    nowhere.moved = LBN(@"1");
    nowhere.destination = shelf;
    nowhere.moment = [NSDate date];
    nowhere.user = anna;
    nowhere.adjustmentReason = @"Found";
    why = nil;
    LBCheck(@"a mount found where it has no holding is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);

    /* A kit inside itself, through another. */
    LBTakes(&stock, bolt, @"1", mount);
    why = nil;
    LBCheck(@"a bolt made of mounts, which are made of bolts, is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);

    /* A phantom kit is never moved. */
    Move *moved = LBInsert([Move class], context);
    moved.stockItem = bundle;
    moved.moved = LBN(@"1");
    moved.destination = shelf;
    moved.moment = [NSDate date];
    moved.user = anna;
    moved.adjustmentReason = @"Found";
    why = nil;
    LBCheck(@"a bundle moved is refused: a phantom is never kept", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);

    /* Three bundles sold: the line expanded into 3 brackets and 6 bolts. */
    Contact *bobs = LBInsert([Contact class], context);
    bobs.contactName = @"Bob's Garage";
    bobs.isACompany = YES;
    bobs.catalog = catalog;
    Customer *bob = LBInsert([Customer class], context);
    bob.contact = bobs;
    bob.catalog = catalog;
    SaleOrder *order = LBInsert([SaleOrder class], context);
    order.catalog = catalog;
    order.customer = bob;
    order.runningNumber = 1;
    order.saleOrdered = [NSDate date];
    order.orderState = @"Confirmed";
    SaleLine *kitLine = LBInsert([SaleLine class], context);
    kitLine.saleOrder = order;
    kitLine.stockItem = bundle;
    kitLine.quantity = LBN(@"3");
    kitLine.linePriceAmount = LBN(@"12.50");
    kitLine.linePriceCurrency = @"USD";
    SaleLine *brackets = LBInsert([SaleLine class], context);
    brackets.saleOrder = order;
    brackets.stockItem = bracket;
    brackets.quantity = LBN(@"3");
    brackets.expandedFrom = kitLine;
    SaleLine *bolts = LBInsert([SaleLine class], context);
    bolts.saleOrder = order;
    bolts.stockItem = bolt;
    bolts.quantity = LBN(@"6");
    bolts.expandedFrom = kitLine;
    LBCheck(@"the order, its bundle line expanded, saved", LBSave(context, &why), why);
    LBCheck(@"nothing shipped: the bundle line outstanding, 3", LBSame(kitLine.kitsShipped, @"0") || kitLine.kitsShipped == nil,
            kitLine.kitsShipped);
    LBCheck(@"its outstanding 3", LBSame([kitLine valueForKey:@"backorderedQuantity"], @"3"),
            [kitLine valueForKey:@"backorderedQuantity"]);
    LBCheck(@"the order neither partly nor fully shipped", !order.isPartlyShipped && !order.isFullyShipped, nil);
    LBCheck(@"committed: its 3 brackets and 6 bolts", LBSame(bracket.committed, @"3") && LBSame(bolt.committed, @"6"),
            @[ bracket.committed ?: @"none", bolt.committed ?: @"none" ]);
    LBCheck(@"available: no brackets, 4 bolts", bracket.available == nil && LBSame(bolt.available, @"4"),
            @[ bracket.available ?: @"none", bolt.available ?: @"none" ]);
    LBCheck(@"nothing short", bracket.shortage == nil && bolt.shortage == nil, nil);

    /* Two brackets and all six bolts go out: two bundles' worth. */
    Shipment *first = LBInsert([Shipment class], context);
    first.saleOrder = order;
    first.shipped = [NSDate date];
    first.shippedFrom = shelf;
    first.runningNumber = 1;
    LBShip(&stock, first, brackets, @"2");
    LBShip(&stock, first, bolts, @"6");
    LBCheck(@"the first shipment saved", LBSave(context, &why), why);
    LBCheck(@"brackets shipped 2, bolts 6", LBSame(brackets.shippedQuantity, @"2") && LBSame(bolts.shippedQuantity, @"6"),
            @[ brackets.shippedQuantity ?: @"none", bolts.shippedQuantity ?: @"none" ]);
    LBCheck(@"contracted: 2 bundles shipped, the brackets' whole batches", LBSame(kitLine.kitsShipped, @"2"), kitLine.kitsShipped);
    LBCheck(@"the bundle line: 1 outstanding", LBSame([kitLine valueForKey:@"backorderedQuantity"], @"1"),
            [kitLine valueForKey:@"backorderedQuantity"]);
    LBCheck(@"the bolts' line: none outstanding", [bolts valueForKey:@"backorderedQuantity"] == nil,
            [bolts valueForKey:@"backorderedQuantity"]);
    LBCheck(@"the order partly shipped", order.isPartlyShipped && !order.isFullyShipped, nil);

    /* The last bracket. */
    Shipment *second = LBInsert([Shipment class], context);
    second.saleOrder = order;
    second.shipped = [NSDate date];
    second.shippedFrom = shelf;
    second.runningNumber = 2;
    LBShip(&stock, second, brackets, @"1");
    LBCheck(@"the second shipment saved", LBSave(context, &why), why);
    LBCheck(@"contracted: all 3 bundles shipped", LBSame(kitLine.kitsShipped, @"3"), kitLine.kitsShipped);
    LBCheck(@"the order fully shipped", order.isFullyShipped && !order.isPartlyShipped, nil);
    LBCheck(@"shipped: brackets and bolts held no more, none committed",
            LBSame(LBHeld(&stock, bracket), @"0") && LBSame(LBHeld(&stock, bolt), @"4") && bracket.committed == nil
                && bolt.committed == nil,
            @[ LBHeld(&stock, bracket), LBHeld(&stock, bolt), bracket.committed ?: @"none" ]);

    /* Ten brackets more sold: seven short of what is kept... */
    SaleOrder *more = LBInsert([SaleOrder class], context);
    more.catalog = catalog;
    more.customer = bob;
    more.runningNumber = 2;
    more.saleOrdered = [NSDate date];
    more.orderState = @"Confirmed";
    SaleLine *tenBrackets = LBInsert([SaleLine class], context);
    tenBrackets.saleOrder = more;
    tenBrackets.stockItem = bracket;
    tenBrackets.quantity = LBN(@"10");
    tenBrackets.linePriceAmount = LBN(@"2");
    tenBrackets.linePriceCurrency = @"USD";
    LBCheck(@"ten brackets sold, none held: saved", LBSave(context, &why), why);
    LBCheck(@"brackets short by 10", LBSame(bracket.shortage, @"10"), bracket.shortage);

    /* ...and twelve bought, coming. */
    Contact *parts = LBInsert([Contact class], context);
    parts.contactName = @"Parts Ltd";
    parts.catalog = catalog;
    Supplier *supplier = LBInsert([Supplier class], context);
    supplier.contact = parts;
    supplier.catalog = catalog;
    PurchaseOrder *purchase = LBInsert([PurchaseOrder class], context);
    purchase.catalog = catalog;
    purchase.supplier = supplier;
    purchase.runningNumber = 1;
    purchase.ordered = [NSDate date];
    purchase.orderState = @"Draft";
    PurchaseLine *twelve = LBInsert([PurchaseLine class], context);
    twelve.purchaseOrder = purchase;
    twelve.stockItem = bracket;
    twelve.quantity = LBN(@"12");
    twelve.lineUnitCostAmount = LBN(@"1");
    twelve.lineUnitCostCurrency = @"USD";
    ReorderRule *rule = LBInsert([ReorderRule class], context);
    rule.stockItem = bracket;
    rule.warehouse = warehouse;
    rule.reorderPoint = LBN(@"5");
    rule.reorderLevel = LBN(@"20");
    LBCheck(@"a purchase drafted, a reorder rule: saved", LBSave(context, &why), why);
    LBCheck(@"a draft brings nothing: none incoming", bracket.incoming == nil, bracket.incoming);
    LBCheck(@"brackets due for reorder: none available or coming, below 5", rule.isDue, nil);
    purchase.orderState = @"Confirmed";
    LBCheck(@"the purchase confirmed: saved", LBSave(context, &why), why);
    LBCheck(@"12 brackets incoming", LBSame(bracket.incoming, @"12"), bracket.incoming);
    LBCheck(@"due no more: 12 coming is not below 5", !rule.isDue, nil);

    /* A count: one bolt more found than held. */
    StockCount *count = LBInsert([StockCount class], context);
    count.warehouse = warehouse;
    count.countedOn = [NSDate date];
    count.counter = anna;
    count.runningNumber = 1;
    Move *found = LBAdjust(&stock, bolt, @"1", @"Count");
    found.stockCount = count;
    LBCheck(@"a count, a bolt more: saved", LBSave(context, &why), why);
    LBCheck(@"5 bolts held", LBSame(LBHeld(&stock, bolt), @"5"), LBHeld(&stock, bolt));
    LBAdjust(&stock, bolt, @"1", @"Count");
    why = nil;
    LBCheck(@"a Count adjustment of no count is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);
    Move *wrong = LBAdjust(&stock, bolt, @"1", @"Found");
    wrong.stockCount = count;
    why = nil;
    LBCheck(@"a count's adjustment of another reason is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);
}

#pragma mark The procedures

/* Refused, and why said; nothing changed. */
static void LBRefused(NSString *what, BOOL done, NSError *error, NSManagedObjectContext *context) {
    LBCheck(what, !done && error.code == LBProceduresErrorRefused, error);
    if (!done) printf("     (%s)\n", error.localizedDescription.UTF8String);
    LBCheck([what stringByAppendingString:@": nothing changed"], !context.hasChanges || !done, nil);
}

static NSUUID *LBNamed(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static NSUUID *LBNamed(NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *name = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    return LBNamedUUID(name);
}

static NSString *LBId(NSManagedObject *object) {
    return [[[object valueForKey:@"id"] UUIDString] lowercaseString];
}

static void LBStockProcedures(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSDate *now = [NSDate date];
    NSError *error = nil;
    NSString *why = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Workshop";
    catalog.catalogOwner = anna;
    catalog.documentPrefix = @"GAR";
    catalog.currency = @"USD";
    stock.catalog = catalog;
    Warehouse *garage = LBInsert([Warehouse class], context);
    garage.warehouseName = @"Garage";
    garage.catalog = catalog;
    stock.warehouse = garage;
    Location *a = LBInsert([Location class], context);
    a.locationName = @"Shelf A";
    a.warehouse = garage;
    stock.shelf = a;
    Location *b = LBInsert([Location class], context);
    b.locationName = @"Shelf B";
    b.warehouse = garage;
    Contact *parts = LBInsert([Contact class], context);
    parts.contactName = @"Parts Ltd";
    parts.catalog = catalog;
    Supplier *supplier = LBInsert([Supplier class], context);
    supplier.contact = parts;
    supplier.catalog = catalog;
    Contact *bobs = LBInsert([Contact class], context);
    bobs.contactName = @"Bob's Garage";
    bobs.catalog = catalog;
    Address *yard = LBInsert([Address class], context);
    yard.contact = bobs;
    yard.addressLines = @"1 Yard Lane";
    bobs.shippingAddress = yard;
    Customer *bob = LBInsert([Customer class], context);
    bob.contact = bobs;
    bob.catalog = catalog;
    Contact *dees = LBInsert([Contact class], context);
    dees.contactName = @"Dee's Shop";
    dees.catalog = catalog;
    dees.lb_isCustomer = YES;
    dees.lb_shippingLines = @"2 High Street";
    StockItem *bolt = LBItem(&stock, @"Bolt");
    bolt.lb_preferredSupplier = supplier;
    bolt.preferredSupplierItem.supplierSKU = @"PL-BOLT-8";
    bolt.preferredSupplierItem.supplierCostAmount = LBN(@"0.20");
    bolt.preferredSupplierItem.supplierCostCurrency = @"USD";
    bolt.preferredSupplierItem.packSize = LBN(@"50");
    bolt.unitCostAmount = LBN(@"0.25");
    bolt.unitCostCurrency = @"USD";
    StockItem *bracket = LBItem(&stock, @"Bracket");
    StockItem *mount = LBItem(&stock, @"Mount");
    LBTakes(&stock, mount, @"4", bolt);
    LBTakes(&stock, mount, @"1", bracket);
    StockItem *bundle = LBItem(&stock, @"Bundle");
    LBTakes(&stock, bundle, @"2", bolt);
    LBTakes(&stock, bundle, @"1", bracket);
    bundle.isAPhantomKit = YES;
    LBCheck(@"procedures: the catalog saved", LBSave(context, &why), why);
    LBCheck(@"each item's SKU given: the catalog's prefix and a running number",
            [bolt.sku isEqualToString:@"GAR-00001"] && [bundle.sku isEqualToString:@"GAR-00004"], @[ bolt.sku, bundle.sku ]);
    LBCheck(@"the bolt bought from Parts Ltd as PL-BOLT-8", [bolt.lb_preferredSupplier.contact.contactName isEqualToString:@"Parts Ltd"]
                                                            && bolt.lb_reorderedAs == bolt.preferredSupplierItem
                                                            && [bolt.preferredSupplierItem.supplierSKU isEqualToString:@"PL-BOLT-8"],
            bolt.preferredSupplierItem);
    StockItem *twin = LBItem(&stock, @"Another Bolt");
    twin.sku = bolt.sku;
    why = nil;
    LBCheck(@"another item of the bolt's SKU is refused", !LBSave(context, &why), nil);
    printf("     (%s)\n", why.UTF8String);
    LBCheck(@"a contact made a customer, shipped to its lines: its address made, its own",
            dees.customer.catalog == catalog && [dees.shippingAddress.addressLines isEqualToString:@"2 High Street"]
                && dees.shippingAddress.contact == dees && dees.billingAddress == dees.shippingAddress,
            dees.shippingAddress);

    /* Adjustments: stock comes in, named holdings made. */
    LBCheck(@"20 bolts in: an opening adjustment",
            [bolt lb_adjust:LBN(@"20") at:a reason:@"Opening" note:nil by:anna at:now error:&error] != nil, error);
    LBCheck(@"5 brackets in", [bracket lb_adjust:LBN(@"5") at:a reason:@"Opening" note:nil by:anna at:now error:&error] != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    Holding *bolts = [a lb_holdingOf:bolt];
    LBCheck(@"the bolts' holding: 20, named by item and shelf",
            LBSame(bolts.quantity, @"20") && [bolts.id isEqual:LBNamed(@"%@ at %@", LBId(bolt), LBId(a))], bolts.quantity);
    error = nil;
    LBRefused(@"an adjustment of none is refused",
              [bolt lb_adjust:LBN(@"0") at:a reason:@"Found" note:nil by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"21 bolts lost of 20 is refused",
              [bolt lb_adjust:LBN(@"-21") at:a reason:@"Lost" note:nil by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"an adjustment for Count is refused: counts count",
              [bolt lb_adjust:LBN(@"1") at:a reason:@"Count" note:nil by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"a phantom adjusted is refused",
              [bundle lb_adjust:LBN(@"1") at:a reason:@"Found" note:nil by:anna at:now error:&error] != nil, error, context);

    /* Transfers. */
    LBCheck(@"5 bolts from shelf A to B", [bolt lb_transfer:LBN(@"5") from:a to:b by:anna at:now error:&error] != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"15 on A, 5 on B", LBSame([a lb_holdingOf:bolt].quantity, @"15") && LBSame([b lb_holdingOf:bolt].quantity, @"5"),
            @[ [a lb_holdingOf:bolt].quantity ?: @"none", [b lb_holdingOf:bolt].quantity ?: @"none" ]);
    error = nil;
    LBRefused(@"a transfer to where it is is refused", [bolt lb_transfer:LBN(@"1") from:a to:a by:anna at:now error:&error] != nil,
              error, context);
    error = nil;
    LBRefused(@"6 bolts from B, of 5, is refused", [bolt lb_transfer:LBN(@"6") from:b to:a by:anna at:now error:&error] != nil, error,
              context);

    /* Assembly: 2 mounts take 8 bolts and 2 brackets; one taken apart. */
    Assembly *made = [mount lb_assemble:LBN(@"2") at:a on:now disassemble:NO by:anna at:now error:&error];
    LBCheck(@"2 mounts assembled on A", made != nil, error);
    LBCheck(@"saved, the recipe kept", LBSave(context, &why), why);
    LBCheck(@"A: 7 bolts, 3 brackets, 2 mounts",
            LBSame([a lb_holdingOf:bolt].quantity, @"7") && LBSame([a lb_holdingOf:bracket].quantity, @"3")
                && LBSame([a lb_holdingOf:mount].quantity, @"2"),
            @[ [a lb_holdingOf:bolt].quantity, [a lb_holdingOf:bracket].quantity, [a lb_holdingOf:mount].quantity ]);
    LBCheck(@"its moves named: it uses bolts, it makes mounts",
            [[made.moves valueForKey:@"id"] containsObject:LBNamed(@"%@ uses %@", LBId(made), LBId(bolt))]
                && [[made.moves valueForKey:@"id"] containsObject:LBNamed(@"%@ makes", LBId(made))],
            nil);
    error = nil;
    LBRefused(@"2 more mounts, of 7 bolts on A, is refused",
              [mount lb_assemble:LBN(@"2") at:a on:now disassemble:NO by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"a bolt assembled is refused: no kit",
              [bolt lb_assemble:LBN(@"1") at:a on:now disassemble:NO by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"a phantom assembled is refused",
              [bundle lb_assemble:LBN(@"1") at:a on:now disassemble:NO by:anna at:now error:&error] != nil, error, context);
    LBCheck(@"one mount taken apart", [mount lb_assemble:LBN(@"1") at:a on:now disassemble:YES by:anna at:now error:&error] != nil,
            error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"A: 11 bolts, 4 brackets, 1 mount",
            LBSame([a lb_holdingOf:bolt].quantity, @"11") && LBSame([a lb_holdingOf:bracket].quantity, @"4")
                && LBSame([a lb_holdingOf:mount].quantity, @"1"),
            nil);

    /* A sale: numbered, to the customer's address; 3 bundles and a bracket. */
    SaleOrder *order = [catalog lb_newSaleOrderTo:bob on:now];
    LBCheck(@"the first sale is SO-GAR-0001, shipped to Bob's yard",
            [order.lb_number isEqualToString:@"SO-GAR-0001"] && order.shipTo == yard, order.lb_number);
    SaleLine *kits = LBInsert([SaleLine class], context);
    kits.saleOrder = order;
    kits.stockItem = bundle;
    kits.quantity = LBN(@"3");
    kits.linePriceAmount = LBN(@"12");
    kits.linePriceCurrency = @"USD";
    SaleLine *single = LBInsert([SaleLine class], context);
    single.saleOrder = order;
    single.stockItem = bracket;
    single.quantity = LBN(@"1");
    single.linePriceAmount = LBN(@"3");
    single.linePriceCurrency = @"USD";
    LBCheck(@"confirmed", [order lb_confirm:&error], error);
    LBCheck(@"saved", LBSave(context, &why), why);
    SaleLine *kitBolts = nil, *kitBrackets = nil;
    for (SaleLine *line in kits.saleLinesAsExpandedFrom) {
        if (line.stockItem == bolt) kitBolts = line;
        if (line.stockItem == bracket) kitBrackets = line;
    }
    LBCheck(@"the bundles expanded: 6 bolts, 3 brackets, named by the kit line and component",
            LBSame(kitBolts.quantity, @"6") && LBSame(kitBrackets.quantity, @"3")
                && [kitBolts.id isEqual:LBNamed(@"%@ component %@", LBId(kits), LBId(bolt))],
            @[ kitBolts.quantity ?: @"none", kitBrackets.quantity ?: @"none" ]);
    LBCheck(@"a second sale is SO-GAR-0002", [[catalog lb_newSaleOrderTo:bob on:now].lb_number isEqualToString:@"SO-GAR-0002"], nil);
    [context rollback];
    error = nil;
    LBRefused(@"confirmed again is refused", [order lb_confirm:&error], error, context);
    kits.quantity = LBN(@"2");
    LBCheck(@"the bundles down to 2: expanded again", [order lb_expandKits:&error], error);
    LBCheck(@"4 bolts, 2 brackets, the same lines",
            LBSame(kitBolts.quantity, @"4") && LBSame(kitBrackets.quantity, @"2") && kits.saleLinesAsExpandedFrom.count == 2, nil);
    LBCheck(@"saved", LBSave(context, &why), why);

    /* Shipping: refused for the kit's own line, and more than is there. */
    error = nil;
    LBRefused(@"the bundle line shipped is refused: ship its components",
              [order lb_shipLines:@{ kits.id: LBN(@"1") } from:a on:now by:anna at:now error:&error] != nil, error, context);
    error = nil;
    LBRefused(@"4 bolts and 2 brackets from B, which has no brackets, is refused",
              [order lb_shipLines:@{ kitBolts.id: LBN(@"4"), kitBrackets.id: LBN(@"2") } from:b on:now by:anna at:now error:&error] != nil,
              error, context);
    Shipment *first = [order lb_shipLines:@{ kitBolts.id: LBN(@"4"), kitBrackets.id: LBN(@"1"), single.id: LBN(@"1") } from:a on:now
                                       by:anna at:now error:&error];
    LBCheck(@"4 bolts, a bracket for the bundles, the single bracket: shipped from A", first != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"shipment 1 of the order, named so, to Bob's yard",
            first.runningNumber == 1 && [first.id isEqual:LBNamed(@"%@ shipment 1", LBId(order))] && first.shippedTo == yard, nil);
    LBCheck(@"1 bundle shipped, contracted; the order partly shipped",
            LBSame(kits.kitsShipped, @"1") && order.isPartlyShipped, kits.kitsShipped);
    error = nil;
    LBRefused(@"cancelled, once shipped, is refused", [order lb_cancel:&error], error, context);
    Shipment *second = [order lb_shipLines:@{ kitBrackets.id: LBN(@"1") } from:a on:now by:anna at:now error:&error];
    LBCheck(@"the last bracket shipped: shipment 2", second.runningNumber == 2, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"2 bundles shipped; the order fully shipped", LBSame(kits.kitsShipped, @"2") && order.isFullyShipped, kits.kitsShipped);
    LBCheck(@"closed", [order lb_close:&error], error);
    LBCheck(@"reopened", [order lb_reopen:&error], error);
    LBCheck(@"saved", LBSave(context, &why), why);

    /* A purchase: received in two parts. */
    PurchaseOrder *purchase = [catalog lb_newPurchaseOrderFrom:supplier on:now];
    PurchaseLine *line = LBInsert([PurchaseLine class], context);
    line.purchaseOrder = purchase;
    line.stockItem = bracket;
    line.quantity = LBN(@"10");
    line.lineUnitCostAmount = LBN(@"1");
    line.lineUnitCostCurrency = @"USD";
    LBCheck(@"the first purchase is PO-GAR-0001", [purchase.lb_number isEqualToString:@"PO-GAR-0001"], purchase.lb_number);
    error = nil;
    LBCheck(@"a draft received is refused", ![purchase lb_receiveLines:@{ line.id: LBN(@"1") } at:a on:now by:anna at:now error:&error]
                                                && error.code == LBProceduresErrorRefused,
            error);
    /* As ReceiveGoods's form makes one, around that: its save refused. */
    LBCheck(@"the draft purchase saved", LBSave(context, &why), why);
    [purchase lb_draftReceiptOf:@[ line ] quantities:@[ LBN(@"1") ] at:a by:anna at:now].received = now;
    why = nil;
    LBCheck(@"a draft's receipt, a form's: refused by the model's rule, saying to confirm it",
            !LBSave(context, &why) && [why containsString:@"confirm it first"], why);
    LBCheck(@"confirmed", [purchase lb_confirm:&error], error);
    Receipt *part = [purchase lb_receiveLines:@{ line.id: LBN(@"6") } at:b on:now by:anna at:now error:&error];
    LBCheck(@"6 brackets received at B", part != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"4 outstanding, partly received", LBSame(line.outstandingQuantity, @"4") && purchase.isPartlyReceived,
            line.outstandingQuantity);
    LBCheck(@"the rest received: receipt 2",
            [purchase lb_receiveLines:@{ line.id: LBN(@"4") } at:b on:now by:anna at:now error:&error].runningNumber == 2, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"fully received; B holds 10 brackets", purchase.isFullyReceived && LBSame([b lb_holdingOf:bracket].quantity, @"10"), nil);

    /* A count of shelf A: 10 bolts found of 7, no brackets (2 held). */
    NSDecimalNumber *boltsOnA = [a lb_heldOf:bolt];
    StockCount *count = [garage lb_countLocation:a found:@[ [LBCounted countedItem:bolt at:a quantity:LBN(@"10")] ] on:now by:anna
                                              at:now error:&error];
    LBCheck(@"shelf A counted", count != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"A holds 10 bolts; its brackets and mount, held and not found, none: three adjustments for Count",
            LBSame([a lb_holdingOf:bolt].quantity, @"10") && LBSame([a lb_holdingOf:bracket].quantity, @"0")
                && LBSame([a lb_holdingOf:mount].quantity, @"0") && count.moves.count == 3,
            @[ boltsOnA, [a lb_holdingOf:bolt].quantity, [a lb_holdingOf:bracket].quantity, @(count.moves.count) ]);
    LBCheck(@"a location counted: the warehouse's last count not set", garage.lastInventory == nil, garage.lastInventory);
    LBCheck(@"the whole garage counted, as it is", [garage lb_countLocation:nil found:@[] on:now by:anna at:now error:&error] != nil,
            error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"the garage counted today, nothing found: everything out", garage.lastInventory != nil
                                                                             && LBSame([b lb_holdingOf:bracket].quantity, @"0"),
            nil);
    error = nil;
    Warehouse *other = LBInsert([Warehouse class], context);
    other.warehouseName = @"Shop";
    other.catalog = catalog;
    LBRefused(@"a count of the shop at shelf A is refused",
              [other lb_countLocation:a found:@[] on:now by:anna at:now error:&error] != nil, error, context);
    [context rollback];

    /* Reordering: bolts below 100, to 120; brackets due, of no supplier. */
    ReorderRule *bolting = LBInsert([ReorderRule class], context);
    bolting.stockItem = bolt;
    bolting.warehouse = garage;
    bolting.reorderPoint = LBN(@"100");
    bolting.reorderLevel = LBN(@"120");
    ReorderRule *bracketing = LBInsert([ReorderRule class], context);
    bracketing.stockItem = bracket;
    bracketing.warehouse = garage;
    bracketing.reorderPoint = LBN(@"5");
    LBCheck(@"reorder rules saved, both due", LBSave(context, &why) && bolting.isDue && bracketing.isDue, why);
    NSArray *skipped = nil;
    NSArray *drafts = [garage lb_reorderOn:now skipped:&skipped error:&error];
    PurchaseLine *reorder = [[drafts.firstObject purchaseLines] anyObject];
    LBCheck(@"one draft, from Parts Ltd: 120 bolts wanted, 150 bought in packs of 50, at its 0.20",
            drafts.count == 1 && [drafts.firstObject supplier] == supplier && LBSame(reorder.quantity, @"150")
                && LBSame(reorder.lineUnitCostAmount, @"0.20"),
            @[ @(drafts.count), reorder.quantity ?: @"none", reorder.lineUnitCostAmount ?: @"none" ]);
    LBCheck(@"brackets left: no supplier", [skipped isEqualToArray:@[ bracket ]], skipped);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"its draft PO-GAR-0002", [[drafts.firstObject lb_number] isEqualToString:@"PO-GAR-0002"], [drafts.firstObject lb_number]);
}

#pragma mark Returns

static void LBReturns(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSDate *now = [NSDate date];
    NSString *why = nil;
    NSError *error = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Workshop";
    catalog.catalogOwner = anna;
    catalog.documentPrefix = @"GAR";
    catalog.currency = @"USD";
    stock.catalog = catalog;
    Warehouse *garage = LBInsert([Warehouse class], context);
    garage.warehouseName = @"Garage";
    garage.catalog = catalog;
    stock.warehouse = garage;
    Location *a = LBInsert([Location class], context);
    a.locationName = @"Shelf A";
    a.warehouse = garage;
    stock.shelf = a;
    Location *aside = LBInsert([Location class], context);
    aside.locationName = @"Returns";
    aside.warehouse = garage;
    aside.isSetAside = YES;
    Contact *bobs = LBInsert([Contact class], context);
    bobs.contactName = @"Bob's Garage";
    bobs.catalog = catalog;
    bobs.lb_isCustomer = YES;
    Contact *parts = LBInsert([Contact class], context);
    parts.contactName = @"Parts Ltd";
    parts.catalog = catalog;
    Supplier *supplier = LBInsert([Supplier class], context);
    supplier.contact = parts;
    supplier.catalog = catalog;
    StockItem *bolt = LBItem(&stock, @"Bolt");
    LBKeep(&stock, bolt, @"10");
    LBCheck(@"returns: 10 bolts on shelf A, and a place for returns, set aside", LBSave(context, &why), why);

    /* A customer's return: 4 sold and shipped, 1 back, set aside. */
    SaleOrder *order = [catalog lb_newSaleOrderTo:bobs.customer on:now];
    SaleLine *sold = LBInsert([SaleLine class], context);
    sold.saleOrder = order;
    sold.stockItem = bolt;
    sold.quantity = LBN(@"4");
    sold.linePriceAmount = LBN(@"1.5");
    sold.linePriceCurrency = @"USD";
    error = nil;
    LBRefused(@"a draft's line returned is refused",
              [order lb_returnLines:@{ sold.id: LBN(@"1") } at:aside on:now reason:@"Damaged" note:nil by:anna at:now error:&error] != nil,
              error, context);
    LBCheck(@"confirmed", [order lb_confirm:&error], error);
    LBCheck(@"4 shipped from A", [order lb_shipLines:@{ sold.id: LBN(@"4") } from:a on:now by:anna at:now error:&error] != nil, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    LBCheck(@"6 bolts in all", LBSame(bolt.totalQuantity, @"6"), bolt.totalQuantity);
    CustomerReturn *back = [order lb_returnLines:@{ sold.id: LBN(@"1") } at:aside on:now reason:@"Damaged" note:@"Bent"
                                              by:anna at:now error:&error];
    LBCheck(@"a bolt back, damaged: return 1 of the order, named so", back.runningNumber == 1
                                                                      && [back.id isEqual:LBNamed(@"%@ return 1", LBId(order))],
            error);
    LBCheck(@"saved", LBSave(context, &why), why);
    Move *in = back.moves.anyObject;
    LBCheck(@"its move: 1 bolt into Returns, for the line, named so", back.moves.count == 1 && LBSame(in.moved, @"1")
                                                                      && in.destination == aside && !in.source
                                                                      && in.returnedSaleLine == sold
                                                                      && [in.id isEqual:LBNamed(@"%@ for %@", LBId(back), LBId(sold))],
            in);
    LBCheck(@"the line: 1 returned, its amount 3 bolts' 4.5", LBSame(sold.returnedQuantity, @"1") && LBSame(sold.lineAmount, @"4.5"),
            @[ sold.returnedQuantity ?: @"none", sold.lineAmount ?: @"none" ]);
    LBCheck(@"set aside: Returns holds it, the item's total still 6", LBSame([aside lb_heldOf:bolt], @"1")
                                                                       && LBSame(bolt.totalQuantity, @"6"),
            bolt.totalQuantity);
    LBCheck(@"in the changelog: \"Return SO-GAR-0001/1: Damaged\"", [in.lbWhat isEqualToString:@"Return SO-GAR-0001/1: Damaged"]
                                                                      && [in.lbKind isEqualToString:@"Return"],
            in.lbWhat);
    error = nil;
    LBRefused(@"4 more back, of the 3 out, is refused",
              [order lb_returnLines:@{ sold.id: LBN(@"4") } at:a on:now reason:@"Not wanted" note:nil by:anna at:now error:&error] != nil,
              error, context);
    CustomerReturn *rest = [order lb_returnLines:@{ sold.id: LBN(@"3") } at:a on:now reason:@"Not wanted" note:nil by:anna at:now
                                           error:&error];
    LBCheck(@"the other 3 back on shelf A, not wanted: return 2", rest.runningNumber == 2, error);
    LBCheck(@"saved: 9 bolts in all, the line's amount none", LBSave(context, &why) && LBSame(bolt.totalQuantity, @"9")
                                                                  && (sold.lineAmount == nil || LBSame(sold.lineAmount, @"0")),
            why ?: bolt.totalQuantity);
    Move *more = LBInsert([Move class], context);
    more.stockItem = bolt;
    more.moved = LBN(@"1");
    more.destination = a;
    more.moment = now;
    more.user = anna;
    more.customerReturn = back;
    more.returnedSaleLine = sold;
    LBCheck(@"a bolt more returned than went out, by hand, is refused", !LBSave(context, &why), nil);
    [context rollback];

    /* A return to the supplier: 5 received, 2 sent back. */
    PurchaseOrder *purchase = [catalog lb_newPurchaseOrderFrom:supplier on:now];
    PurchaseLine *bought = LBInsert([PurchaseLine class], context);
    bought.purchaseOrder = purchase;
    bought.stockItem = bolt;
    bought.quantity = LBN(@"5");
    bought.lineUnitCostAmount = LBN(@"1");
    bought.lineUnitCostCurrency = @"USD";
    LBCheck(@"confirmed", [purchase lb_confirm:&error], error);
    LBCheck(@"5 received at Returns", [purchase lb_receiveLines:@{ bought.id: LBN(@"5") } at:aside on:now by:anna at:now error:&error] != nil,
            error);
    LBCheck(@"saved", LBSave(context, &why), why);
    error = nil;
    LBRefused(@"6 sent back, of the 5 in, is refused",
              [purchase lb_returnLines:@{ bought.id: LBN(@"6") } from:aside on:now reason:@"Wrong item" note:nil by:anna at:now
                                 error:&error] != nil,
              error, context);
    error = nil;
    LBRefused(@"2 sent back from a place that holds none is refused",
              [purchase lb_returnLines:@{ bought.id: LBN(@"2") } from:LBInsert([Location class], context) on:now reason:@"Wrong item"
                                  note:nil by:anna at:now error:&error] != nil,
              error, context);
    [context rollback];
    SupplierReturn *sent = [purchase lb_returnLines:@{ bought.id: LBN(@"2") } from:aside on:now reason:@"Wrong item" note:nil by:anna
                                                 at:now error:&error];
    LBCheck(@"2 sent back from Returns: return 1 of the purchase", sent.runningNumber == 1, error);
    LBCheck(@"saved", LBSave(context, &why), why);
    Move *out = sent.moves.anyObject;
    LBCheck(@"its move: 2 out of Returns, for the line; the line 2 returned, Returns holds 4",
            LBSame(out.moved, @"2") && out.source == aside && !out.destination && out.returnedPurchaseLine == bought
                && LBSame(bought.returnedQuantity, @"2") && LBSame([aside lb_heldOf:bolt], @"4"),
            @[ bought.returnedQuantity ?: @"none", [aside lb_heldOf:bolt] ]);
    LBCheck(@"in the changelog: \"Return PO-GAR-0001/1: Wrong item\"", [out.lbWhat isEqualToString:@"Return PO-GAR-0001/1: Wrong item"],
            out.lbWhat);
}

#pragma mark Parts used by services and tyre changes

/* The object of the class whose key is so. */
static id LBFetchKey(Class cls, NSString *key, id value, NSManagedObjectContext *context) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", key, value];
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

/* Saved as the server and the phone save: the parts of the events shipped
   first. */
static BOOL LBSaveShipping(NSManagedObjectContext *context, NSString **why) {
    NSError *error = nil;
    if (![context lb_shipPartsOfChangedEvents:&error]) {
        if (why) *why = error.localizedDescription;
        [context rollback];
        return NO;
    }
    return LBSave(context, why);
}

/* A service or a tyre change of the vehicle, at a moment, at a distance. */
static void LBJob(Event *event, Vehicle *vehicle, User *user, NSString *moment, DistanceUnit *km) {
    event.vehicle = vehicle;
    event.enteredBy = user;
    event.driver = user;
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    event.timestamp = [iso dateFromString:moment];
    [event setValue:LBN(@"150000") forKey:@"mileageQuantity"];
    [event setValue:km forKey:@"mileageDistanceUnit"];
}

static void LBPartsUsed(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSString *why = nil;
    NSError *error = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    anna.personName = @"Anna";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Workshop";
    catalog.catalogOwner = anna;
    catalog.documentPrefix = @"GAR";
    catalog.currency = @"EUR";
    stock.catalog = catalog;
    Warehouse *garage = LBInsert([Warehouse class], context);
    garage.warehouseName = @"Garage";
    garage.catalog = catalog;
    stock.warehouse = garage;
    Location *shelf = LBInsert([Location class], context);
    shelf.locationName = @"Shelf A";
    shelf.warehouse = garage;
    stock.shelf = shelf;
    StockItem *pads = LBItem(&stock, @"Brake pad");
    pads.unitCostAmount = LBN(@"20");
    pads.unitCostCurrency = @"EUR";
    StockItem *tyre = LBItem(&stock, @"Tyre");
    tyre.unitCostAmount = LBN(@"80");
    tyre.unitCostCurrency = @"EUR";
    LBKeep(&stock, pads, @"5");
    LBKeep(&stock, tyre, @"4");
    Vehicle *golf = LBMakeAsset([Vehicle class], anna, @"Volkswagen", @"Golf VII", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    golf.vehicleName = @"Golf";
    golf.manufactureYear = 2016;
    golf.fuel = @"Petrol";
    LBCheck(@"parts: a workshop with 5 brake pads and 4 tyres, and Anna's Golf", LBSave(context, &why), why);
    DistanceUnit *km = LBFetchKey([DistanceUnit class], @"code", @"km", context);

    Service *brakes = LBInsert([Service class], context);
    LBJob(brakes, golf, anna, @"2026-10-12T09:00:00Z", km);
    brakes.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:brakes.managedObjectContext];
    brakes.workState = LBWorkDone;
    brakes.currency = @"EUR";
    brakes.garage = @"Anna's workshop";
    ServiceItem *labour = LBInsert([ServiceItem class], context);
    labour.task = @"Brakes";
    labour.costAmount = LBN(@"60");
    labour.costCurrency = @"EUR";
    labour.service = brakes;
    SaleLine *used = [brakes lb_usePart:pads quantity:LBN(@"2") from:shelf error:&error];
    SaleOrder *sale = brakes.lb_partsSale;
    Contact *owners = sale.customer.contact;
    LBCheck(@"a service uses 2 brake pads: a line of a sale of its parts, to Anna, the contact that stands for her, from Shelf A",
            used && sale && owners.user == anna && [owners.contactName isEqualToString:@"Anna"] && sale.shipsFrom == shelf
                && LBSame(used.linePriceAmount, @"20"),
            error ?: used.linePriceAmount);
    LBCheck(@"named by the service, the catalog and her email",
            [sale.id isEqual:LBNamed(@"parts of %@", LBId(brakes))]
                && [owners.id isEqual:LBNamed(@"%@ contact of anna@example.org", LBId(catalog))]
                && [sale.customer.id isEqual:LBNamed(@"%@ customer", LBId(owners))],
            sale.id);
    LBCheck(@"saved: shipped as it was, from Shelf A, on its day", LBSaveShipping(context, &why) && sale.shipments.count == 1
                                                                       && [sale.orderState isEqualToString:LBOrderConfirmed],
            why ?: sale.orderState);
    Shipment *shipment = sale.shipments.anyObject;
    Move *move = shipment.moves.anyObject;
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    LBCheck(@"its move: 2 pads out of Shelf A, by Anna, at the service's moment, named by its shipment",
            LBSame(move.moved, @"2") && move.source == shelf && !move.destination && move.user == anna
                && [move.moment isEqual:[iso dateFromString:@"2026-10-12T09:00:00Z"]]
                && [shipment.id isEqual:LBNamed(@"%@ shipment 1", LBId(sale))],
            move);
    LBCheck(@"3 pads left on the shelf", LBSame(LBHeld(&stock, pads), @"3"), LBHeld(&stock, pads));
    LBCheck(@"the service cost its labour and its parts: 60 + 40", LBSame(brakes.totalAmount, @"100"), brakes.totalAmount);
    LBCheck(@"the sale comes to 40", LBSame(sale.linesAmount, @"40"), sale.linesAmount);

    [brakes lb_usePart:pads quantity:LBN(@"4") from:shelf error:&error];
    LBCheck(@"4 more pads, of the 3 there: refused at saving, in the procedure's words",
            !LBSaveShipping(context, &why) && [why containsString:@"holds 3"], why);
    used.quantity = LBN(@"1");
    LBCheck(@"a used part's line reduced by hand: refused, how many were used is said instead",
            !LBSaveShipping(context, &why) && [why containsString:@"say how many were used"], why);
    NSError *refused = nil;
    LBCheck(@"a used part's line not deleted", ![used lb_delete:&refused], refused);
    [context rollback];
    NSMutableArray *lines = [NSMutableArray array];
    for (SaleLine *line in sale.saleLines) [lines addObject:[NSString stringWithFormat:@"%@ x%@ (%lu moves)", line.stockItem.itemName, line.quantity,
                                                                                          (unsigned long)line.moves.count]];
    LBCheck(@"after the refusals, its one line as it was: 2 pads, shipped", sale.saleLines.count == 1 && LBSame(used.quantity, @"2"), lines);
    [brakes lb_usePart:pads quantity:LBN(@"1") from:shelf error:&error];
    LBCheck(@"one more pad: shipped too, a second shipment; 2 left", LBSaveShipping(context, &why) && sale.shipments.count == 2
                                                                         && LBSame(LBHeld(&stock, pads), @"2")
                                                                         && LBSame(brakes.totalAmount, @"120"),
            why ?: brakes.totalAmount);

    /* Fewer used than shipped: they come back to the shelf, not used. */
    LBCheck(@"the first line: 2 used", LBSame(used.lb_kept, @"2"), used.lb_kept);
    LBCheck(@"1 used after all", [brakes lb_setUsed:LBN(@"1") ofPart:used by:anna at:[NSDate date] error:&error], error);
    CustomerReturn *unused = sale.customerReturns.anyObject;
    LBCheck(@"saved: a pad back to the shelf, a return of the sale, not used; the service 100",
            LBSaveShipping(context, &why) && LBSame(LBHeld(&stock, pads), @"3") && [unused.returnReason isEqualToString:@"Not used"]
                && unused.returnedTo == shelf && LBSame(used.lb_kept, @"1") && LBSame(brakes.totalAmount, @"100"),
            why ?: @[ LBHeld(&stock, pads), brakes.totalAmount ?: @"none" ]);
    LBCheck(@"3 used: two more shipped", [brakes lb_setUsed:LBN(@"3") ofPart:used by:anna at:[NSDate date] error:&error]
                                             && LBSaveShipping(context, &why) && LBSame(LBHeld(&stock, pads), @"1")
                                             && LBSame(used.lb_kept, @"3") && LBSame(brakes.totalAmount, @"140"),
            why ?: error ?: LBHeld(&stock, pads));
    LBCheck(@"none used: all 3 back, the line's amount none", [brakes lb_setUsed:[NSDecimalNumber zero] ofPart:used by:anna
                                                                             at:[NSDate date] error:&error]
                                                                   && LBSaveShipping(context, &why) && LBSame(LBHeld(&stock, pads), @"4")
                                                                   && LBSame(brakes.totalAmount, @"80"),
            why ?: error ?: @[ LBHeld(&stock, pads), brakes.totalAmount ?: @"none" ]);
    SaleLine *unshipped = [brakes lb_usePart:pads quantity:LBN(@"1") from:shelf error:&error];
    LBCheck(@"a part not yet shipped, none used: its line goes",
            [brakes lb_setUsed:[NSDecimalNumber zero] ofPart:unshipped by:anna at:[NSDate date] error:&error]
                && LBSaveShipping(context, &why) && ![sale.saleLines containsObject:unshipped] && LBSame(LBHeld(&stock, pads), @"4"),
            why ?: error);

    TyreSet *winter = LBInsert([TyreSet class], context);
    winter.vehicle = golf;
    winter.enteredBy = anna;
    winter.tyreSetName = @"Winter";
    winter.season = @"Winter";
    winter.tyreModel = @"Alpin 6";
    winter.tyreSize = @"205/55 R16";
    TyreChange *tyres = LBInsert([TyreChange class], context);
    LBJob(tyres, golf, anna, @"2026-10-20T09:00:00Z", km);
    tyres.tyreSet = winter;
    tyres.tread = LBN(@"8");
    [tyres lb_usePart:tyre quantity:LBN(@"4") from:shelf error:&error];
    LBCheck(@"a tyre change uses 4 tyres: shipped as it is saved, to the same customer", LBSaveShipping(context, &why)
                                                                                           && LBSame(LBHeld(&stock, tyre), @"0")
                                                                                           && tyres.lb_partsSale.customer == sale.customer,
            why ?: LBHeld(&stock, tyre));
    LBCheck(@"its sale, SO-GAR-0002, the next", [tyres.lb_partsSale.lb_number isEqualToString:@"SO-GAR-0002"], tyres.lb_partsSale.lb_number);
    Expense *wash = LBInsert([Expense class], context);
    LBCheck(@"an expense uses no parts", ![wash lb_usePart:tyre quantity:LBN(@"1") from:shelf error:&error] && !wash.lb_usesParts, nil);
    [context rollback];
}

/* A work order's parts reserved while it is planned (docs/STOCK.md, Parts
   reserved by work orders): committed, not shipped; shipped once done; a
   cancelled one's given back. */
static void LBPartsReserved(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSString *why = nil;
    NSError *error = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    anna.personName = @"Anna";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Workshop";
    catalog.catalogOwner = anna;
    catalog.documentPrefix = @"GAR";
    catalog.currency = @"EUR";
    stock.catalog = catalog;
    Warehouse *garage = LBInsert([Warehouse class], context);
    garage.warehouseName = @"Garage";
    garage.catalog = catalog;
    stock.warehouse = garage;
    Location *shelf = LBInsert([Location class], context);
    shelf.locationName = @"Shelf A";
    shelf.warehouse = garage;
    stock.shelf = shelf;
    StockItem *plugs = LBItem(&stock, @"Spark plug");
    plugs.unitCostAmount = LBN(@"8");
    plugs.unitCostCurrency = @"EUR";
    LBKeep(&stock, plugs, @"5");
    Vehicle *golf = LBMakeAsset([Vehicle class], anna, @"Volkswagen", @"Golf VII", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    golf.vehicleName = @"Golf";
    golf.manufactureYear = 2016;
    golf.fuel = @"Petrol";
    LBCheck(@"reserved: a workshop with 5 spark plugs, and Anna's Golf", LBSave(context, &why), why);
    DistanceUnit *km = LBFetchKey([DistanceUnit class], @"code", @"km", context);

    Service *repair = LBInsert([Service class], context);
    LBJob(repair, golf, anna, @"2026-11-22T10:00:00Z", km);
    repair.maintenanceType = [MaintenanceType lb_named:LBCorrectiveImmediate inContext:context];
    repair.workState = LBWorkDraft;
    repair.title = @"Won't start";
    /* Not done yet: no moment, no reading. */
    NSDate *moment = repair.timestamp;
    repair.timestamp = nil;
    [repair setValue:nil forKey:@"mileageQuantity"];
    [repair setValue:nil forKey:@"mileageDistanceUnit"];
    repair.currency = @"EUR";
    SaleLine *line = [repair lb_usePart:plugs quantity:LBN(@"2") from:shelf error:&error];
    SaleOrder *sale = repair.lb_partsSale;
    LBCheck(@"a draft work order's 2 plugs: its sale a draft, nothing committed or shipped",
            line && LBSaveShipping(context, &why) && [sale.orderState isEqualToString:LBOrderDraft] && sale.shipments.count == 0
                && plugs.committed == nil && LBSame(plugs.available, @"5"),
            why ?: error ?: @[ sale.orderState ?: @"none", plugs.committed ?: @"none" ]);
    LBCheck(@"its sale ordered today, the day they were reserved: the order has no moment yet",
            [sale.saleOrdered isEqual:LBDay(LBOwnerDay(golf, [NSDate date]))], sale.saleOrdered);

    repair.workState = LBWorkPlanned;
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    repair.plannedDate = [iso dateFromString:@"2026-11-22T00:00:00Z"];
    LBCheck(@"planned: reserved, its sale confirmed, nothing shipped; 2 committed, 3 available, 5 held",
            LBSaveShipping(context, &why) && [sale.orderState isEqualToString:LBOrderConfirmed] && sale.shipments.count == 0
                && LBSame(plugs.committed, @"2") && LBSame(plugs.available, @"3") && LBSame(LBHeld(&stock, plugs), @"5"),
            why ?: @[ sale.orderState ?: @"none", plugs.committed ?: @"none", plugs.available ?: @"none", LBHeld(&stock, plugs) ]);
    LBCheck(@"3 wanted after all, still planned: 3 committed, nothing shipped",
            [repair lb_setUsed:LBN(@"3") ofPart:line by:anna at:[NSDate date] error:&error] && LBSaveShipping(context, &why)
                && LBSame(plugs.committed, @"3") && sale.shipments.count == 0,
            why ?: error ?: plugs.committed);

    Service *other = LBInsert([Service class], context);
    LBJob(other, golf, anna, @"2026-11-29T10:00:00Z", km);
    other.maintenanceType = [MaintenanceType lb_named:LBPreventivePredetermined inContext:context];
    other.workState = LBWorkPlanned;
    other.currency = @"EUR";
    [other lb_usePart:plugs quantity:LBN(@"4") from:shelf error:&error];
    LBCheck(@"another planned for 4, more than is left: reserved all the same; 7 committed, 2 short, none available",
            LBSaveShipping(context, &why) && LBSame(plugs.committed, @"7") && LBSame(plugs.shortage, @"2") && plugs.available == nil,
            why ?: @[ plugs.committed ?: @"none", plugs.shortage ?: @"none" ]);
    other.workState = LBWorkCancelled;
    LBCheck(@"that one cancelled: its sale cancelled, its 4 given back; 3 committed",
            LBSaveShipping(context, &why) && [other.lb_partsSale.orderState isEqualToString:LBOrderCancelled]
                && LBSame(plugs.committed, @"3") && plugs.shortage == nil,
            why ?: @[ other.lb_partsSale.orderState ?: @"none", plugs.committed ?: @"none" ]);

    repair.workState = LBWorkDone;
    repair.timestamp = moment;
    [repair setValue:LBN(@"150000") forKey:@"mileageQuantity"];
    [repair setValue:km forKey:@"mileageDistanceUnit"];
    LBCheck(@"the repair done: its 3 shipped, at its moment; none committed, 2 held",
            LBSaveShipping(context, &why) && sale.shipments.count == 1 && plugs.committed == nil
                && LBSame(LBHeld(&stock, plugs), @"2")
                && [[sale.shipments.anyObject valueForKeyPath:@"moves.@max.moment"] isEqual:[iso dateFromString:@"2026-11-22T10:00:00Z"]],
            why ?: @[ plugs.committed ?: @"none", LBHeld(&stock, plugs) ]);
    repair.workState = LBWorkCancelled;
    LBCheck(@"done, then cancelled: refused, its parts shipped", !LBSaveShipping(context, &why) && [why containsString:@"shipped"], why);
    [context rollback];
}

/* A count taken in a window (a child context), submitted: the main
   context knew its ID before the window's save brought it there (a list
   asked for it), so it is updated there, not inserted, with no state
   stored before. It is new all the same: counted, not refused as a
   count reviewed. One stored with no state (taken before counts were
   reviewed) still stays as it was. */
static void LBCountFromAWindow(void) {
    NSManagedObjectContext *main = LBNewStore();
    NSManagedObjectContext *window = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    window.parentContext = main;
    StockCount *count = LBInsert([StockCount class], window);
    count.countedOn = [NSDate date];
    count.runningNumber = 1;
    count.countState = @"Counted";
    NSError *error = nil;
    LBCheck(@"a window's count, its ID the store's", [window obtainPermanentIDsForObjects:@[ count ] error:&error], error);
    [main objectWithID:count.objectID];
    LBCheck(@"saved into the main context", [window lb_postChangedCounts:&error] && [window save:&error], error);
    StockCount *there = (StockCount *)[main objectWithID:count.objectID];
    printf("     (in the main context: inserted %d, updated %d)\n", there.isInserted, there.isUpdated);
    error = nil;
    LBCheck(@"its counts posted there: new, not refused as reviewed", [main lb_postChangedCounts:&error], error.localizedDescription);
    LBCheck(@"and saved", [main save:&error], LBSaid(error));
    there.countState = nil;
    LBCheck(@"stored with no state, saved", [main save:&error], LBSaid(error));
    there.countState = @"Posted";
    error = nil;
    LBCheck(@"one stored with no state, posted: refused", ![main lb_postChangedCounts:&error], nil);
    printf("     (%s)\n", error.localizedDescription.UTF8String);
    [main rollback];
    /* Not stored yet, its state none in the main context, counted in the
       window: new, counted. */
    StockCount *unsaved = LBInsert([StockCount class], main);
    unsaved.countedOn = [NSDate date];
    unsaved.runningNumber = 2;
    LBCheck(@"another, its ID the store's, not saved", [main obtainPermanentIDsForObjects:@[ unsaved ] error:&error], error);
    StockCount *mine = (StockCount *)[window objectWithID:unsaved.objectID];
    mine.countState = @"Counted";
    error = nil;
    LBCheck(@"counted in the window: new, not refused", [window lb_postChangedCounts:&error], error.localizedDescription);
    [window rollback];
    [main rollback];
}



@interface LBWatcher : NSObject
@property (nonatomic) NSUInteger heard;
@end
@implementation LBWatcher
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    self.heard++;
}
@end

/* A contact made a customer and a supplier as the settings' boxes do it:
   through KVC, the contact observed (a binding): one of each, its own;
   unticked, none. */
static void LBTickedThroughABinding(void) {
    NSManagedObjectContext *root = LBNewStore();
    NSManagedObjectContext *window = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    window.parentContext = root;
    LBWatcher *watcher = [[LBWatcher alloc] init];
    Contact *contact = LBInsert([Contact class], window);
    contact.contactName = @"Bob's Garage";
    for (NSString *key in @[ @"lb_isCustomer", @"lb_isSupplier" ]) [contact addObserver:watcher forKeyPath:key options:0 context:NULL];
    [contact setValue:@YES forKey:@"lb_isCustomer"];
    [contact setValue:@YES forKey:@"lb_isSupplier"];
    NSArray *customers = [window executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Customer"] error:NULL];
    NSArray *suppliers = [window executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Supplier"] error:NULL];
    LBCheck(@"ticked through a binding: a customer and a supplier, the contact's, ticked", contact.lb_isCustomer && contact.lb_isSupplier
                && customers.count == 1 && suppliers.count == 1 && contact.customer == customers.firstObject && contact.supplier == suppliers.firstObject,
            ([NSString stringWithFormat:@"customer %d of %lu, supplier %d of %lu", contact.lb_isCustomer, (unsigned long)customers.count,
                                        contact.lb_isSupplier, (unsigned long)suppliers.count]));
    [contact setValue:@YES forKey:@"lb_isCustomer"];
    customers = [window executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Customer"] error:NULL];
    LBCheck(@"ticked again: still the one", customers.count == 1, @(customers.count));
    [contact setValue:@NO forKey:@"lb_isCustomer"];
    [contact setValue:@NO forKey:@"lb_isSupplier"];
    [window processPendingChanges];
    customers = [window executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Customer"] error:NULL];
    suppliers = [window executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Supplier"] error:NULL];
    LBCheck(@"unticked: none", !contact.lb_isCustomer && !contact.lb_isSupplier && customers.count == 0 && suppliers.count == 0,
            ([NSString stringWithFormat:@"%lu customers, %lu suppliers", (unsigned long)customers.count, (unsigned long)suppliers.count]));
    for (NSString *key in @[ @"lb_isCustomer", @"lb_isSupplier" ]) [contact removeObserver:watcher forKeyPath:key];
}

/* A unit of an item (StockUnit): where it is, where its latest move took
   it; moved out, nowhere; a move of it one of it, of its item. */
static void LBUnits(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Home";
    catalog.catalogOwner = anna;
    stock.catalog = catalog;
    Warehouse *home = LBInsert([Warehouse class], context);
    home.warehouseName = @"Home";
    home.catalog = catalog;
    stock.warehouse = home;
    Location *basement = LBInsert([Location class], context);
    basement.locationName = @"Basement";
    basement.warehouse = home;
    Location *room = LBInsert([Location class], context);
    room.locationName = @"Living Room";
    room.warehouse = home;
    stock.shelf = basement;
    StockItem *tv = LBItem(&stock, @"Apple TV 4K");
    StockItem *router = LBItem(&stock, @"Router");
    StockUnit *unit = LBInsert([StockUnit class], context);
    unit.id = [NSUUID UUID];
    unit.stockItem = tv;
    unit.serialNumber = @"DHKWM657JD";
    Move *in = LBAdjust(&stock, tv, @"1", @"Found");
    in.stockUnit = unit;
    in.moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    NSString *why = nil;
    LBCheck(@"a unit found in the basement: saved, there", LBSave(context, &why) && unit.location == basement, why ?: unit.location.locationName);
    Holding *there = nil;
    for (Holding *h in tv.holdings) if (h.location == room) there = h;
    if (!there) {
        there = LBInsert([Holding class], context);
        there.stockItem = tv;
        there.location = room;
    }
    Move *moved = LBInsert([Move class], context);
    moved.stockItem = tv;
    moved.moved = LBN(@"1");
    moved.source = basement;
    moved.destination = room;
    moved.moment = [NSDate date];
    moved.user = anna;
    moved.stockUnit = unit;
    LBCheck(@"moved to the living room: there now (its latest move's)", LBSave(context, &why) && unit.location == room,
            why ?: unit.location.locationName);
    StockUnit *other = LBInsert([StockUnit class], context);
    other.id = [NSUUID UUID];
    other.stockItem = tv;
    other.serialNumber = @"K1VHK1JQN7";
    Move *two = LBAdjust(&stock, tv, @"2", @"Found");
    two.stockUnit = other;
    LBCheck(@"two of one unit: refused", !LBSave(context, &why), nil);
    [context rollback];
    Move *wrong = LBAdjust(&stock, router, @"1", @"Found");
    wrong.stockUnit = unit;
    LBCheck(@"a unit moved as another item: refused", !LBSave(context, &why), nil);
    [context rollback];
    StockUnit *twin = LBInsert([StockUnit class], context);
    twin.id = [NSUUID UUID];
    twin.stockItem = tv;
    twin.serialNumber = @"DHKWM657JD";
    LBCheck(@"another unit of the item of the same serial: refused", !LBSave(context, &why), nil);
    [context rollback];
    Move *out = LBInsert([Move class], context);
    out.stockItem = tv;
    out.moved = LBN(@"1");
    out.source = room;
    out.moment = [NSDate dateWithTimeIntervalSinceNow:60];
    out.user = anna;
    out.adjustmentReason = @"Lost";
    out.stockUnit = unit;
    LBCheck(@"moved out (lost): nowhere", LBSave(context, &why) && unit.location == nil, why ?: unit.location.locationName);

    /* A chain on the shelf, fitted to a bicycle: out of stock (Fitted);
       taken off and put away in the living room: back in there (Removed).
       As the server saves: the procedures first, then holdings. */
    BOOL (^settled)(void) = ^BOOL {
        NSError *error = nil;
        BOOL ok = [context lb_completeRemindersOfChangedEvents:&error] && [context lb_holdMovedItems:&error]
                  && [context orm_prepareForSave:&error] && [context save:&error];
        if (!ok) {
            NSLog(@"not saved: %@", LBSaid(error));
            [context rollback];
        }
        return ok;
    };
    StockItem *kmc = LBItem(&stock, @"KMC X9");
    StockUnit *chain = LBInsert([StockUnit class], context);
    chain.id = [NSUUID UUID];
    chain.stockItem = kmc;
    Move *found = LBAdjust(&stock, kmc, @"1", @"Found");
    found.stockUnit = chain;
    found.moment = [NSDate dateWithTimeIntervalSinceNow:-7200];
    Vehicle *bike = LBMakeAsset([Vehicle class], anna, @"Surly", @"Long Haul Trucker", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    bike.id = [NSUUID UUID];
    bike.vehicleName = @"Commuter";
    bike.lb_kind = @"Bicycle";
    bike.hasNoMeter = YES;
    bike.meterUnit = nil;
    LBCheck(@"a chain on the shelf, and a bicycle: saved", settled() && chain.location == basement, chain.location.locationName);
    ComponentChange *on = LBInsert([ComponentChange class], context);
    on.id = [NSUUID UUID];
    on.vehicle = bike;
    on.enteredBy = anna;
    on.driver = anna;
    on.timestamp = [NSDate dateWithTimeIntervalSinceNow:-3600];
    on.stockUnit = chain;
    Holding *shelf = nil;
    BOOL fitted = settled();
    for (Holding *h in kmc.holdings) if (h.location == basement) shelf = h;
    Move *fittedOut = on.moves.anyObject;
    LBCheck(@"fitted: moved out of stock as Fitted, the shelf holding none, the chain nowhere in stock", fitted && on.moves.count == 1
                && [fittedOut.adjustmentReason isEqualToString:@"Fitted"] && fittedOut.source == basement && fittedOut.stockUnit == chain
                && LBSame(shelf.quantity, @"0") && chain.location == nil,
            [NSString stringWithFormat:@"%lu moves, %@, held %@, at %@", (unsigned long)on.moves.count, fittedOut.adjustmentReason, shelf.quantity,
                                       chain.location.locationName]);
    StockItem *newer = LBItem(&stock, @"KMC X10");
    StockUnit *spare = LBInsert([StockUnit class], context);
    spare.id = [NSUUID UUID];
    spare.stockItem = newer;
    ComponentChange *swap = LBInsert([ComponentChange class], context);
    swap.id = [NSUUID UUID];
    swap.vehicle = bike;
    swap.enteredBy = anna;
    swap.driver = anna;
    swap.timestamp = [NSDate date];
    swap.stockUnit = spare;
    swap.removedStockUnit = chain;
    swap.location = room;
    BOOL swapped = settled();
    Holding *kept = nil;
    for (Holding *h in kmc.holdings) if (h.location == room) kept = h;
    LBCheck(@"taken off for another, put away in the living room: moved back in there as Removed",
            swapped && chain.location == room && LBSame(kept.quantity, @"1") && swap.moves.count == 1
                && [swap.moves.anyObject.adjustmentReason isEqualToString:@"Removed"],
            [NSString stringWithFormat:@"at %@, held %@, %lu moves", chain.location.locationName, kept.quantity, (unsigned long)swap.moves.count]);
}

@interface LBStockTests : LBTestCase
@end

/* A unit entered by hand (its serial scanned), of an item in stock: the
   one there already, where it can only be that; how many are held as it
   was. */
static void LBUnitsPlaced(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { .context = context };
    User *anna = LBInsert([User class], context), *bob = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    bob.email = @"bob@example.org";
    stock.anna = anna;
    Catalog *catalog = LBInsert([Catalog class], context);
    catalog.catalogName = @"Home";
    catalog.catalogOwner = anna;
    stock.catalog = catalog;
    Warehouse *home = LBInsert([Warehouse class], context);
    home.warehouseName = @"Home";
    home.catalog = catalog;
    stock.warehouse = home;
    Location *shelf = LBInsert([Location class], context), *room = LBInsert([Location class], context);
    shelf.locationName = @"Shelf";
    shelf.warehouse = home;
    room.locationName = @"Room";
    room.warehouse = home;
    stock.shelf = shelf;
    WarehouseStaff *staff = LBInsert([WarehouseStaff class], context);
    staff.warehouse = home;
    staff.user = bob;
    staff.staffRole = @"Keeper";
    NSString *why = nil;

    StockItem *printer = LBItem(&stock, @"Printer");
    StockUnit *one = [printer lb_newUnitWithSerial:@"P-1"];
    [printer lb_placeUnitsBy:anna at:[NSDate date]];
    LBCheck(@"none in stock: the unit in no place", LBSave(context, &why) && !one.location && !one.moves.count, why);
    Move *in = LBAdjust(&stock, printer, @"1", @"Found");
    in.moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    LBCheck(@"one brought in, told from none", LBSave(context, &why) && !one.location, why);
    [printer lb_placeUnitsBy:anna at:[NSDate date]];
    LBCheck(@"the unit is that one: there, by the move that brought it in", LBSave(context, &why) && one.location == shelf && in.stockUnit == one
                && printer.moves.count == 1 && LBSame([shelf lb_heldOf:printer], @"1"), why ?: one.location.locationName);
    StockUnit *extra = [printer lb_newUnitWithSerial:@"P-2"];
    [printer lb_placeUnitsBy:anna at:[NSDate date]];
    LBCheck(@"a second of the one there: in no place", LBSave(context, &why) && !extra.location && one.location == shelf && printer.moves.count == 1, why);

    StockItem *phone = LBItem(&stock, @"Phone");
    Move *three = LBAdjust(&stock, phone, @"3", @"Found");
    three.moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    LBCheck(@"three brought in at once", LBSave(context, &why), why);
    NSMutableArray<StockUnit *> *each = [NSMutableArray array];
    for (NSString *serial in @[ @"T-1", @"T-2", @"T-3", @"T-4" ]) [each addObject:[phone lb_newUnitWithSerial:serial]];
    [phone lb_placeUnitsBy:anna at:[NSDate date]];
    NSUInteger placed = 0;
    BOOL saved = LBSave(context, &why);
    for (StockUnit *unit in each) if (unit.location == shelf) placed++;
    LBCheck(@"four units entered: three there, three held, the receipt as it was", saved && placed == 3 && !three.stockUnit && LBSame(three.moved, @"3")
                && LBSame([shelf lb_heldOf:phone], @"3") && LBSame(phone.holdings.anyObject.quantity, @"3"), why ?: @(placed));

    StockItem *lamp = LBItem(&stock, @"Lamp");
    Move *lit = LBAdjust(&stock, lamp, @"1", @"Found");
    lit.moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    StockUnit *kept = [lamp lb_newUnitWithSerial:@"L-1"];
    [lamp lb_placeUnitsBy:bob at:[NSDate date]];
    LBCheck(@"entered by a keeper, who changes no move: there, by a move of theirs", LBSave(context, &why) && kept.location == shelf && !lit.stockUnit
                && kept.moves.count == 1 && kept.moves.anyObject.user == bob && LBSame([shelf lb_heldOf:lamp], @"1"), why ?: kept.location.locationName);

    StockItem *cable = LBItem(&stock, @"Cable");
    LBAdjust(&stock, cable, @"2", @"Found").moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    LBCheck(@"two cables", LBSave(context, &why), why);
    NSError *error = nil;
    LBCheck(@"one to the room", [cable lb_transfer:LBN(@"1") from:shelf to:room by:anna at:[NSDate dateWithTimeIntervalSinceNow:-60] error:&error]
                && LBSave(context, &why), error.localizedDescription ?: why);
    StockUnit *either = [cable lb_newUnitWithSerial:@"C-1"];
    [cable lb_placeUnitsBy:anna at:[NSDate date]];
    LBCheck(@"some at two locations: which is not said, in no place", LBSave(context, &why) && !either.location, why ?: either.location.locationName);

    /* A tyre taken off and thrown away, never moved; a new one on the shelf. */
    StockItem *tyre = LBItem(&stock, @"Tyre");
    LBAdjust(&stock, tyre, @"1", @"Found").moment = [NSDate dateWithTimeIntervalSinceNow:-3600];
    StockUnit *worn = [tyre lb_newUnitWithSerial:nil];
    ComponentChange *off = LBInsert([ComponentChange class], context);
    off.removedStockUnit = worn;
    [tyre lb_placeUnitsBy:anna at:[NSDate date]];
    LBCheck(@"one taken off an asset: never put on the shelf", !worn.moves.count, @(worn.moves.count));
    [context rollback];
}

/* Saved as a client and the server do: LBProcedures' own preparation too. */
static BOOL LBPreparedSave(NSManagedObjectContext *context, NSString **why) {
    NSError *error = nil;
    BOOL saved = [context lb_prepareForSave:&error] && [context save:&error];
    if (!saved) {
        *why = LBSaid(error);
        [context rollback];
    }
    return saved;
}

static void LBLabelSteps(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSString *why = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = [Catalog lb_newCatalogNamed:@"Home" owner:anna inContext:context];
    stock.catalog = catalog;
    Location *shelf = catalog.warehouses.anyObject.locations.anyObject;
    StockItem *item = LBItem(&stock, @"Router");
    StockUnit *unit = [item lb_newUnitWithSerial:@"R-1"];
    LBCheck(@"a catalog, its location, a unit", LBPreparedSave(context, &why) && shelf, why);
    [Printer lb_newNamed:@"Nowhere" inContext:context].printerAddress = nil;
    LBCheck(@"a printer of no address: refused", !LBPreparedSave(context, &why), nil);
    Printer *printer = [Printer lb_newNamed:@"Zebra" inContext:context];
    printer.printerAddress = @"ipp://127.0.0.1/printers/Zebra";
    LBCheck(@"a printer", LBPreparedSave(context, &why), why);
    LBCheck(@"no label yet", !shelf.label && !shelf.lbLabelState.length && !shelf.assetTag, shelf.assetTag);

    NSDate *then = [NSDate dateWithTimeIntervalSinceReferenceDate:700000000];
    Label *label = [shelf lb_labelPrintedOn:printer at:then];
    Label *its = [unit lb_labelPrintedOn:printer at:[then dateByAddingTimeInterval:60]];
    LBCheck(@"the shelf's label and the unit's, saved", LBPreparedSave(context, &why), why);
    NSString *code = shelf.assetTag;
    LBCheck(@"each the first code of its kind", [code isEqualToString:@"LC-00001"] && [unit.assetTag isEqualToString:@"LB-00001"], unit.assetTag);
    LBCheck(@"found by it, spaces around it or not", [LBTags locationTagged:[NSString stringWithFormat:@" %@\n", code] inContext:context] == shelf
                && ![LBTags unitTagged:code inContext:context] && [LBTags unitTagged:unit.assetTag inContext:context] == unit, code);
    LBCheck(@"what they say", [label.lbTitle isEqualToString:shelf.locationName] && [its.lbTitle isEqualToString:@"Router"] && [its.lbDetail isEqualToString:@"S/N R-1"],
            its.lbDetail);
    LBCheck(@"both to be stuck on, the last printed first", [stock.catalog.lb_labelsToStickOn isEqualToArray:@[ its, label ]], stock.catalog.lb_labelsToStickOn);
    [label lb_stuckOnAt:[then dateByAddingTimeInterval:120]];
    LBCheck(@"one stuck on", LBPreparedSave(context, &why) && [stock.catalog.lb_labelsToStickOn isEqualToArray:@[ its ]] && [shelf.lbLabelState isEqualToString:@"Stuck on"], why);
    LBCheck(@"printed again: the same label and code, to be stuck on again", [shelf lb_labelPrintedOn:printer at:[NSDate date]] == label && !label.stuckOnAt
                && [shelf.assetTag isEqualToString:code] && LBPreparedSave(context, &why), why);

    unit.assetTag = code;
    LBCheck(@"the shelf's code given to the unit: refused", !LBPreparedSave(context, &why) && [why containsString:code], why);
    [context deleteObject:printer];
    LBCheck(@"the printer removed: the labels stay", LBPreparedSave(context, &why) && shelf.label == label && !label.printer, why);
    [context deleteObject:unit];
    LBCheck(@"the unit removed: its label with it", LBPreparedSave(context, &why)
                && [context countForFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Label"] error:NULL] == 1, why);
}

/* Where codes come from (CodePool): a prefix and a running number, the
   users' to set; no code given twice, whatever they set. */
static void LBCodeSteps(void) {
    NSManagedObjectContext *context = LBNewStore();
    LBStock stock = { context, nil, nil, nil, nil };
    NSString *why = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    stock.anna = anna;
    Catalog *catalog = [Catalog lb_newCatalogNamed:@"Home" owner:anna inContext:context];
    stock.catalog = catalog;
    StockItem *item = LBItem(&stock, @"Router");
    NSArray<StockUnit *> *units = @[ [item lb_newUnitWithSerial:@"1"], [item lb_newUnitWithSerial:@"2"], [item lb_newUnitWithSerial:@"3"],
                                     [item lb_newUnitWithSerial:@"4"], [item lb_newUnitWithSerial:@"5"] ];
    [CodePool lb_makeMissingInContext:context];
    [CodePool lb_makeMissingInContext:context];
    NSArray<CodePool *> *pools = [CodePool lb_allInContext:context];
    LBCheck(@"one for each kind, made once", LBPreparedSave(context, &why) && pools.count == 3
                && [[pools valueForKey:@"lbNextCode"] isEqualToArray:(@[ @"LB-00001", @"LC-00001", @"PL-00001" ])], why ?: [pools valueForKey:@"lbNextCode"]);
    CodePool *pool = pools[0];
    pool.codePrefix = @"A";
    pool.codeDigits = 3;
    pool.nextNumber = 41;
    LBCheck(@"set by the user: what comes next is said", [pool.lbNextCode isEqualToString:@"A041"], pool.lbNextCode);
    LBCheck(@"and taken in turn", [[units[0] lb_tagMadeIfNone] isEqualToString:@"A041"] && [[units[1] lb_tagMadeIfNone] isEqualToString:@"A042"]
                && [[units[0] lb_tagMadeIfNone] isEqualToString:@"A041"] && pool.nextNumber == 43, units[1].assetTag);
    NSString *theirs = @"{\"stockitem\": 1234}";
    units[2].assetTag = theirs;
    LBCheck(@"another system's code is as good: kept as it is, and found", [[units[2] lb_tagMadeIfNone] isEqualToString:theirs]
                && [LBTags unitTagged:theirs inContext:context] == units[2] && pool.nextNumber == 43, units[2].assetTag);
    [context lb_keepChangedTagsBy:anna at:[NSDate date]];
    LBCheck(@"saved, each kept as given", LBPreparedSave(context, &why) && [TagAssignment lb_allInContext:context].count == 3
                && [[TagAssignment lb_allInContext:context].firstObject.lbTitle isEqualToString:@"Router"], why);
    [context deleteObject:units[1]];
    LBCheck(@"one of them removed", LBPreparedSave(context, &why), why);
    pool.nextNumber = 41;
    LBCheck(@"counted from the start again: none given before is given again, the removed unit's neither", [pool.lbNextCode isEqualToString:@"A043"]
                && [[units[3] lb_tagMadeIfNone] isEqualToString:@"A043"] && pool.nextNumber == 44, units[3].assetTag);
    pool.codePrefix = nil;
    pool.codeDigits = 1;
    pool.nextNumber = 1000;
    LBCheck(@"a bare number, as long as it is", [[units[4] lb_tagMadeIfNone] isEqualToString:@"1000"] && LBPreparedSave(context, &why), why);
    pool.nextNumber = 0;
    LBCheck(@"no number below 1", !LBPreparedSave(context, &why), why);
    [context rollback];
    pool.codeDigits = 13;
    LBCheck(@"nor more than 12 digits", !LBPreparedSave(context, &why), why);
}

/* Shelves added at once (LBShelves.h): what the names come to, what is
   wrong with them, those there already left; what a location may be
   within, and not within what is within it. */
static void LBShelfSteps(void) {
    NSManagedObjectContext *context = LBNewStore();
    NSString *why = nil;
    User *anna = LBInsert([User class], context);
    anna.email = @"anna@example.org";
    Catalog *catalog = [Catalog lb_newCatalogNamed:@"Home" owner:anna inContext:context];
    Warehouse *workshop = catalog.warehouses.anyObject;
    Location *room = workshop.locations.anyObject;
    LBShelves *shelves = [[LBShelves alloc] initInWarehouse:workshop within:room];
    LBCheck(@"at first: A to D, 1 to 5", shelves.names.count == 20 && [shelves.names[0] isEqual:@"A1"] && [shelves.names.lastObject isEqual:@"D5"] && shelves.canAdd, shelves.names);
    shelves.rack = @" Main rack ";
    LBCheck(@"what it makes, said", [shelves.summary isEqual:@"Makes 21 locations: Main rack, and in it A1, A2, A3 … D5."], shelves.summary);
    NSArray<Location *> *made = [shelves add];
    Location *rack = made.firstObject;
    LBCheck(@"made: the rack in the room, its shelves in it", made.count == 21 && [rack.locationName isEqual:@"Main rack"] && rack.container == room
                && made[1].container == rack && made[1].warehouse == workshop && [made[1].lbTitle isEqual:@"Main / Default / Main rack / A1"], made.lastObject.lbTitle);
    LBCheck(@"saved", LBPreparedSave(context, &why), why);
    LBCheck(@"again: all there already", !shelves.canAdd && ![shelves add].count && [shelves.summary isEqual:@"They are all there already."], shelves.summary);
    shelves.rack = @"main RACK";
    shelves.lastShelf = @"10";
    shelves.lastSection = @"";
    LBCheck(@"a taller section A: the new ones only", [shelves.summary isEqual:@"Makes 5 locations: A6, A7, A8 … A10. 5 there already stay as they are."], shelves.summary);
    LBCheck(@"made in the rack there", [shelves add].count == 5 && [workshop lb_locationNamed:@"a10" within:rack] && LBPreparedSave(context, &why), why);
    NSArray *titles = [catalog.lb_locations valueForKey:@"locationName"];
    LBCheck(@"listed after the rack, A2 before A10", [titles indexOfObject:@"Main rack"] < [titles indexOfObject:@"A1"]
                && [titles indexOfObject:@"A2"] < [titles indexOfObject:@"A10"] && [titles indexOfObject:@"A10"] < [titles indexOfObject:@"B1"], titles);

    shelves.rack = nil;
    shelves.within = nil;
    shelves.firstSection = @"1", shelves.lastSection = @"2", shelves.firstShelf = @"01", shelves.lastShelf = @"12";
    LBCheck(@"numbers and numbers: apart, zeros kept", shelves.names.count == 24 && [shelves.names[0] isEqual:@"1-01"] && [shelves.names.lastObject isEqual:@"2-12"], shelves.names);
    shelves.firstSection = nil, shelves.lastSection = nil;
    LBCheck(@"no sections: the shelves alone", shelves.names.count == 12 && [shelves.names[0] isEqual:@"01"], shelves.names);
    shelves.firstShelf = nil, shelves.lastShelf = nil;
    LBCheck(@"neither: nothing to add", !shelves.canAdd && ![shelves add].count, shelves.summary);
    shelves.firstSection = @"D", shelves.lastSection = @"A";
    LBCheck(@"backwards: said", !shelves.canAdd && [shelves.summary hasPrefix:@"Sections go"], shelves.summary);
    shelves.firstSection = @"a", shelves.lastSection = @"b", shelves.firstShelf = @"1", shelves.lastShelf = @"999999";
    LBCheck(@"small letters made large; too many: said", !shelves.canAdd && [shelves.names[0] isEqual:@"A1"] && [shelves.summary containsString:@"200"], shelves.summary);

    Location *first = made[1];
    LBCheck(@"a shelf may be within any other", first.lbContainerChoices.count == workshop.locations.count - 1 && ![first.lbContainerChoices containsObject:first], first.lbContainerChoices);
    LBCheck(@"the room within none of what is in it", !room.lbContainerChoices.count, room.lbContainerChoices);
    first.container = nil;
    LBCheck(@"taken out of the rack", LBPreparedSave(context, &why) && [first.lbTitle isEqual:@"Main / A1"], why);
    room.container = made[2];
    LBCheck(@"the room within its own shelf: refused", !LBPreparedSave(context, &why), nil);
}

@implementation LBStockTests

- (void)testShelves {
    LBShelfSteps();
}

- (void)testLabels {
    LBLabelSteps();
}

- (void)testCodes {
    LBCodeSteps();
}

- (void)testKits {
    LBKits();
}

- (void)testStockProcedures {
    LBStockProcedures();
}

- (void)testReturns {
    LBReturns();
}

- (void)testPartsUsed {
    LBPartsUsed();
}

- (void)testPartsReserved {
    LBPartsReserved();
}

- (void)testCountFromAWindow {
    LBCountFromAWindow();
}

- (void)testTickedThroughABinding {
    LBTickedThroughABinding();
}

- (void)testUnits {
    LBUnits();
}

- (void)testUnitsPlaced {
    LBUnitsPlaced();
}

@end
