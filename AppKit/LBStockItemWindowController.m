#import "LBStockItemWindowController.h"
#import "PlanTask+CoreDataClass.h"
#import "Checklist+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "LBStore.h"
#import "LBStockDisplay.h"
#import "LBWorkspace.h"
#import "LBStockProcedures.h"
#import "StockUnit+CoreDataClass.h"
#import "LBTasks.h"
#import "LBFormValues.h"
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>
#import <ORMRuntime/ORMFlowSession.h>

@interface LBStockItemWindowController ()
@property (nonatomic, readwrite, copy) NSArray<Holding *> *holdings;
@property (nonatomic, readwrite, copy) NSArray<Move *> *moves;
@property (nonatomic, readwrite, copy) NSArray<KitLine *> *kitLines;
@property (nonatomic, readwrite, copy) NSArray<SupplierItem *> *supplierItems;
@property (nonatomic, readwrite, copy) NSArray<ItemCode *> *itemCodes;
@property (nonatomic, readwrite, copy) NSArray<PlanTask *> *planTasks;
@property (nonatomic, readwrite, copy) NSArray<Checklist *> *checklists;
@property (nonatomic, readwrite, copy) NSArray<DistanceUnit *> *usageUnits;
@property (nonatomic, readwrite, copy) NSArray<StockUnit *> *stockUnits;
@property (nonatomic, readwrite, copy) NSArray<ReorderRule *> *reorderRules;
@property (nonatomic, readwrite, copy) NSArray<Category *> *categories;
@property (nonatomic, readwrite, copy) NSArray<Supplier *> *suppliers;
@property (nonatomic, readwrite, copy) NSArray<Location *> *locations;
@property (nonatomic, readwrite, copy) NSArray<StockItem *> *components;
@property (nonatomic, readwrite, copy) NSArray<Warehouse *> *catalogWarehouses;
@property (nonatomic, readwrite, copy) NSArray<WeightUnit *> *weightUnits;
@property (nonatomic, readwrite, copy) NSArray<SizeUnit *> *sizeUnits;
@property (nonatomic, readwrite, strong) LBFormValues *requestForm;
@property (nonatomic, readwrite, strong) LBFormValues *moveForm;
@end

@implementation LBStockItemWindowController {
    ORMFlowSession *_flow;
    NSError *_flowError;
}

- (instancetype)initWithStore:(LBStore *)store item:(StockItem *)item catalog:(Catalog *)catalog {
    if ((self = [super initWithStore:store nibName:@"StockItem"])) {
        self.catalog = [self own:catalog];
        _item = [self own:item];
        if (!_item) {
            _item = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([StockItem class])
                                                  inManagedObjectContext:self.context];
            _item.id = [NSUUID UUID];
            _item.created = [NSDate date];
            _item.itemName = @"New Item";
            _item.catalog = self.catalog;
            _item.sku = [self.catalog lb_nextSKU];
        }
        _holdings = @[];
        _moves = @[];
        _kitLines = @[];
        _supplierItems = @[];
        _itemCodes = @[];
        _planTasks = @[];
        _checklists = @[];
        _usageUnits = @[];
        _reorderRules = @[];
        _categories = @[];
        _suppliers = @[];
        _locations = @[];
        _components = @[];
        _catalogWarehouses = @[];
        _weightUnits = @[];
        _sizeUnits = @[];
        _reasons = @[ @"Opening", @"Found", @"Damaged", @"Lost", @"Expired", @"Other" ];
        _stockReason = @"Opening";
        _codeKinds = @[ @"GTIN", @"Code 128", @"QR", @"EPC", @"Other" ];
        NSError *error = nil;
        _flow = [ORMFlowSession flowNamed:@"Transferring" error:&error];
        if (!_flow) _flowError = error;
    }
    return self;
}

- (instancetype)initWithStore:(LBStore *)store transfer:(StockTransfer *)transfer {
    if ((self = [self initWithStore:store item:transfer.stockItem catalog:transfer.stockItem.catalog])) {
        _transfer = [self own:transfer];
    }
    return self;
}

- (ORMFlowSession *)flow {
    return _flow;
}

- (NSString *)businessKey {
    return _transfer.id.UUIDString;
}

/* Opened for a transfer's Move the stock: its sheet at once. */
- (void)screenDidShow {
    [super screenDidShow];
    if (!_transfer || !self.task.entryName || ![self.task.flowName isEqualToString:@"Transferring"] || self.window.attachedSheet) return;
    NSError *error = nil;
    ORMFlowStep *step = [_flow beginAt:self.task.entryName key:_transfer.id.UUIDString error:&error];
    if (!step) return [self reportError:error ?: _flowError];
    if (![step.formName isEqualToString:@"MoveStock"]) {
        return [self refuse:[NSString stringWithFormat:@"%@ has no view in the item's window.", step.formName]];
    }
    NSISO8601DateFormatter *moments = [[NSISO8601DateFormatter alloc] init];
    NSMutableDictionary *given = [@{ @"movedBy" : self.user.email ?: @"", @"movedAt" : [moments stringFromDate:[NSDate date]] } mutableCopy];
    [given addEntriesFromDictionary:step.given];
    self.moveForm = [self valuesOfForm:step.formName given:given object:_transfer];
    if (_moveForm) [self.window beginSheet:_movePanel completionHandler:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.titleKeyPath = @"item.itemName";
    _movesTable.target = self;
    _movesTable.doubleAction = @selector(openMove:);
    _stockUnitsTable.target = self;
    _stockUnitsTable.doubleAction = @selector(openUnitsAsset:);
    /* The inspector's page, the item's tab's at first. */
    [self.inspectorPages selectTabViewItemWithIdentifier:self.cardTabs.selectedTabViewItem.identifier ?: @"stock"];
}

#pragma mark Reading

static NSPredicate *LBOf(NSString *key, id object) {
    return [NSPredicate predicateWithFormat:@"%K == %@", key, object];
}

- (void)readAgain {
    if (_item.isInserted) {
        /* Not on the server yet: nothing is of it but what is here. */
        self.supplierItems = _item.supplierItems.allObjects;
        self.kitLines = _item.kitLinesAsKit.allObjects;
        self.itemCodes = _item.itemCodes.allObjects;
        self.planTasks = _item.planTasks.allObjects;
        self.reorderRules = _item.reorderRules.allObjects;
    } else {
        [self readOwn];
    }
    [self readChoices];
    /* Its fields, bound through the item, read it again. */
    [self willChangeValueForKey:@"item"];
    [self didChangeValueForKey:@"item"];
}

/* What is of the item, as the server has it. */
- (void)readOwn {
    [self fetch:[StockItem class] where:LBOf(@"id", _item.id) sortedBy:nil];
    NSSortDescriptor *latest = [NSSortDescriptor sortDescriptorWithKey:@"moment" ascending:NO];
    self.holdings = [self fetch:[Holding class] where:LBOf(@"stockItem", _item)
                       sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"lbLocationTitle" ascending:YES] ]];
    self.moves = [self fetch:[Move class] where:LBOf(@"stockItem", _item) sortedBy:@[ latest ]];
    self.kitLines = [self fetch:[KitLine class] where:LBOf(@"kit", _item)
                       sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"component.itemName" ascending:YES] ]];
    [self listSupplierItems];
    self.itemCodes = [self fetch:[ItemCode class] where:LBOf(@"stockItem", _item)
                        sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"codeText" ascending:YES] ]];
    self.planTasks = [self fetch:[PlanTask class] where:LBOf(@"stockItem", _item)
                       sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"task" ascending:YES] ]];
    self.stockUnits = [self fetch:[StockUnit class] where:LBOf(@"stockItem", _item)
                         sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"serialNumber" ascending:YES] ]];
    self.reorderRules = [self fetch:[ReorderRule class] where:LBOf(@"stockItem", _item)
                           sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"warehouse.lbTitle" ascending:YES] ]];
}

/* What its forms choose from. */
- (void)readChoices {
    Catalog *catalog = self.catalog;
    NSPredicate *ofCatalog = LBOf(@"catalog", catalog);
    self.categories = [self fetch:[Category class] where:ofCatalog sortedBy:self.byTitle];
    self.suppliers = [self fetch:[Supplier class] where:ofCatalog sortedBy:self.byTitle];
    self.catalogWarehouses = [self fetch:[Warehouse class] where:ofCatalog sortedBy:self.byTitle];
    self.locations = [self fetch:[Location class] where:LBOf(@"warehouse.catalog", catalog) sortedBy:self.byTitle];
    NSMutableArray *others = [[self fetch:[StockItem class] where:ofCatalog sortedBy:self.byTitle] mutableCopy];
    [others removeObject:_item];
    self.components = others;
    if (!_weightUnits.count) self.weightUnits = [self units:[WeightUnit class]];
    if (!_sizeUnits.count) self.sizeUnits = [self units:[SizeUnit class]];
    if (!_usageUnits.count) {
        self.usageUnits = [self fetch:[DistanceUnit class] where:nil sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"code" ascending:YES] ]];
    }
    self.checklists = [self fetch:[Checklist class] where:LBOf(@"user", catalog.catalogOwner) sortedBy:@[ [NSSortDescriptor
                                                                                                    sortDescriptorWithKey:@"checklistName" ascending:YES] ]];
    if (![_locations containsObject:_stockAt]) self.stockAt = _locations.firstObject;
    if (![_locations containsObject:_stockTo]) self.stockTo = _locations.count > 1 ? _locations[1] : _locations.firstObject;
    [self willChangeValueForKey:@"preferredSupplier"];
    [self didChangeValueForKey:@"preferredSupplier"];
}

/* The units of the class, the largest first. */
- (NSArray *)units:(Class)cls {
    return [self fetch:cls where:nil sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"factor" ascending:NO] ]];
}

- (void)listSupplierItems {
    if (_item.isInserted) {
        self.supplierItems = _item.supplierItems.allObjects;
        return;
    }
    self.supplierItems = [self fetch:[SupplierItem class] where:LBOf(@"stockItem", _item)
                            sortedBy:@[ [NSSortDescriptor sortDescriptorWithKey:@"supplier.lbTitle" ascending:YES] ]];
}

- (Supplier *)preferredSupplier {
    return _item.lb_preferredSupplier;
}

- (void)setPreferredSupplier:(Supplier *)supplier {
    _item.lb_preferredSupplier = supplier;
    [self listSupplierItems];
}

- (NSArray<NSArrayController *> *)editedControllers {
    return @[ _kitLineList, _supplierItemList, _itemCodeList, _planTaskList, _reorderRuleList ];
}

#pragma mark Stock

- (IBAction)adjust:(id)sender {
    /* What is still being typed (the quantity), taken first. */
    if (![self commitEdits]) return;
    NSDecimalNumber *quantity = [self typed:_stockQuantity];
    if (!quantity) return;
    if (!_stockAt) return [self refuse:@"Choose where."];
    [self performAction:@"Adjust" on:_item parameters:@{ @"Quantity": quantity, @"At": _stockAt, @"Reason": _stockReason ?: @"Other" }];
}

- (IBAction)transfer:(id)sender {
    if (![self commitEdits]) return;
    NSDecimalNumber *quantity = [self typed:_stockQuantity];
    if (!quantity) return;
    if (!_stockAt || !_stockTo) return [self refuse:@"Choose where from, and where to."];
    if (![self saveChanges]) return;
    NSError *error = nil;
    ORMFlowStep *step = [_flow beginAt:@"Request" key:nil error:&error];
    if (!step) return [self reportError:error ?: _flowError];
    NSDate *now = [NSDate date];
    StockTransfer *transfer = [NSEntityDescription insertNewObjectForEntityForName:@"StockTransfer" inManagedObjectContext:self.context];
    transfer.id = [NSUUID UUID];
    transfer.stockItem = _item;
    transfer.transferQuantity = quantity;
    transfer.transferFrom = _stockAt;
    transfer.transferTo = _stockTo;
    transfer.askedBy = self.user;
    transfer.asked = now;
    transfer.transferState = @"Requested";
    NSISO8601DateFormatter *moments = [[NSISO8601DateFormatter alloc] init];
    NSMutableDictionary *given = [@{ @"stockItem" : _item.id.UUIDString ?: @"", @"askedBy" : self.user.email ?: @"",
                                     @"asked" : [moments stringFromDate:now], @"transferState" : @"Requested" } mutableCopy];
    [given addEntriesFromDictionary:step.given];
    self.requestForm = [self valuesOfForm:step.formName given:given object:transfer];
    if (!_requestForm) {
        [self.context rollback];
        return;
    }
    [self.window beginSheet:_requestPanel completionHandler:nil];
}

/* Asked for: saved by its form, requested; nothing moved yet. */
- (IBAction)submitRequest:(id)sender {
    [_requestPanel makeFirstResponder:nil];
    LBFormValues *now = [self valuesOfForm:_requestForm.session.form.name given:_requestForm.session.given object:_requestForm.object];
    NSError *error = nil;
    if (!now || ![now.session save:&error]) {
        if (now) [self refuseForm:now error:error under:_requestPanel.contentView];
        return;
    }
    [self endForm];
}

- (IBAction)submitMove:(id)sender {
    if ([self submitForm:_moveForm sheet:_movePanel]) [self endForm];
}

- (void)endForm {
    NSWindow *sheet = self.window.attachedSheet;
    if (sheet) [self.window endSheet:sheet];
    [sheet orderOut:nil];
    self.requestForm = nil;
    self.moveForm = nil;
    [self readAgain];
}

- (IBAction)dismissForm:(id)sender {
    [self.context rollback];
    [self endForm];
}

- (void)cancelOperation:(id)sender {
    if (self.window.attachedSheet) [self dismissForm:sender];
}

- (void)assembling:(BOOL)apart {
    if (![self commitEdits]) return;
    NSDecimalNumber *quantity = [self typed:_stockQuantity];
    if (!quantity) return;
    if (!_stockAt) return [self refuse:@"Choose where."];
    [self performAction:@"Assemble" on:_item parameters:@{ @"Batches": quantity, @"At": _stockAt, @"Disassemble": @(apart) }];
}

- (IBAction)assemble:(id)sender {
    [self assembling:NO];
}

- (IBAction)disassemble:(id)sender {
    [self assembling:YES];
}

#pragma mark Its tables

/* A new row of the item's: listed, chosen, the column's cell ready to be
   typed. */
- (void)add:(NSManagedObject *)row list:(NSString *)key to:(NSArrayController *)controller editing:(NSInteger)column of:(NSTableView *)table {
    [self setValue:[[self valueForKey:key] arrayByAddingObject:row] forKey:key];
    [controller setSelectedObjects:@[ row ]];
    NSUInteger index = [controller.arrangedObjects indexOfObjectIdenticalTo:row];
    if (table && index != NSNotFound) [table editColumn:column row:(NSInteger)index withEvent:nil select:YES];
}

/* A new object of the class, of the item, its key given. */
- (id)newOf:(Class)cls {
    NSManagedObject *made = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass(cls) inManagedObjectContext:self.context];
    [made setValue:[NSUUID UUID] forKey:@"id"];
    return made;
}

/* The chosen ones of the controller deleted, and no longer listed. */
- (void)remove:(NSArrayController *)controller list:(NSString *)key {
    NSArray *chosen = controller.selectedObjects;
    for (NSManagedObject *row in chosen) [self.context deleteObject:row];
    NSMutableArray *left = [[self valueForKey:key] mutableCopy];
    [left removeObjectsInArray:chosen];
    [self setValue:left forKey:key];
}

- (IBAction)addKitLine:(id)sender {
    if (![self commitEdits]) return;
    KitLine *line = [self newOf:[KitLine class]];
    line.kit = _item;
    line.component = _components.firstObject;
    line.perBatch = [NSDecimalNumber one];
    [self add:line list:@"kitLines" to:_kitLineList editing:1 of:nil];
}

- (IBAction)removeKitLine:(id)sender {
    [self remove:_kitLineList list:@"kitLines"];
}

- (IBAction)addSupplierItem:(id)sender {
    if (![self commitEdits]) return;
    NSArray *taken = [_supplierItems valueForKey:@"supplier"];
    Supplier *supplier = nil;
    for (Supplier *each in _suppliers) {
        if (!supplier && ![taken containsObject:each]) supplier = each;
    }
    if (!supplier) return [self refuse:@"Each supplier has one already: make another contact a supplier in the catalog's settings."];
    SupplierItem *bought = [self newOf:[SupplierItem class]];
    bought.stockItem = _item;
    bought.supplier = supplier;
    [self add:bought list:@"supplierItems" to:_supplierItemList editing:1 of:_supplierItemsTable];
}

- (IBAction)removeSupplierItem:(id)sender {
    for (SupplierItem *bought in _supplierItemList.selectedObjects) bought.lb_isPreferred = NO;
    [self remove:_supplierItemList list:@"supplierItems"];
}

- (IBAction)addItemCode:(id)sender {
    if (![self commitEdits]) return;
    ItemCode *code = [self newOf:[ItemCode class]];
    code.stockItem = _item;
    code.codeText = @"New Code";
    code.codeKind = _codeKinds.firstObject;
    [self add:code list:@"itemCodes" to:_itemCodeList editing:0 of:_itemCodesTable];
}

- (IBAction)removeItemCode:(id)sender {
    [self remove:_itemCodeList list:@"itemCodes"];
}

- (IBAction)addPlanTask:(id)sender {
    if (![self commitEdits]) return;
    PlanTask *task = [self newOf:[PlanTask class]];
    task.stockItem = _item;
    task.task = @"New Task";
    task.duration = 12;
    [self add:task list:@"planTasks" to:_planTaskList editing:0 of:_planTasksTable];
}

- (IBAction)removePlanTask:(id)sender {
    [self remove:_planTaskList list:@"planTasks"];
}

/* A unit of it, by the code on it: its serial number typed (or scanned
   into the field), where it is its moves' to say. */
- (IBAction)addStockUnit:(id)sender {
    if (![self commitEdits]) return;
    StockUnit *unit = [self newOf:[StockUnit class]];
    unit.stockItem = _item;
    [self add:unit list:@"stockUnits" to:_stockUnitList editing:0 of:_stockUnitsTable];
}

- (IBAction)removeStockUnit:(id)sender {
    [self remove:_stockUnitList list:@"stockUnits"];
}

- (IBAction)addReorderRule:(id)sender {
    if (![self commitEdits]) return;
    NSArray *taken = [_reorderRules valueForKey:@"warehouse"];
    Warehouse *warehouse = nil;
    for (Warehouse *each in _catalogWarehouses) {
        if (!warehouse && ![taken containsObject:each]) warehouse = each;
    }
    if (!warehouse) return [self refuse:@"It has a rule at each warehouse already."];
    ReorderRule *rule = [self newOf:[ReorderRule class]];
    rule.stockItem = _item;
    rule.warehouse = warehouse;
    rule.reorderPoint = [NSDecimalNumber zero];
    rule.reorderLevel = [NSDecimalNumber zero];
    [self add:rule list:@"reorderRules" to:_reorderRuleList editing:1 of:_reorderRulesTable];
}

- (IBAction)removeReorderRule:(id)sender {
    [self remove:_reorderRuleList list:@"reorderRules"];
}

/* What made the move chosen, shown. */
- (IBAction)openMove:(id)sender {
    NSInteger row = sender == _movesTable ? _movesTable.clickedRow : -1;
    Move *move = row >= 0 && row < (NSInteger)[_moveList.arrangedObjects count] ? _moveList.arrangedObjects[(NSUInteger)row]
                                                                              : _moveList.selectedObjects.firstObject;
    if (move) [self openSourceOfMove:move];
}

/* A unit double-clicked: the asset it is fitted to, or is, shown. */
- (IBAction)openUnitsAsset:(id)sender {
    NSInteger row = sender == _stockUnitsTable ? _stockUnitsTable.clickedRow : -1;
    StockUnit *unit = row >= 0 && row < (NSInteger)[_stockUnitList.arrangedObjects count] ? _stockUnitList.arrangedObjects[(NSUInteger)row]
                                                                                        : _stockUnitList.selectedObjects.firstObject;
    Asset *asset = unit.lbShownAsset;
    if (asset && ![[LBWorkspace current] showAsset:asset]) NSBeep();
}


/* The inspector's page as the item's tab: its chosen row's form. */
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    if (tabView == self.cardTabs) [self inspectorFollowTab:item];
}


/* A location's stock chosen: the Stock tab's form, which moves it. */
- (NSString *)inspectorPageForList:(NSTableView *)list {
    if ([list.identifier isEqual:@"holdingsTable"]) return @"stock";
    return [super inspectorPageForList:list];
}

@end
