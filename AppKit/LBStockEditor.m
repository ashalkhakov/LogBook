#import "LBStockEditor.h"
#import "LBPicker.h"
#import "LBStockDisplay.h"
#import "LBDisplay.h"
#import "LBFieldIssues.h"
#import "LBStore.h"
#import "LBLocalStore.h"
#import "LBStockProcedures.h"
#import "LBTasks.h"
#import "LBConflicts.h"
#import "LBFormValues.h"
#import "LBCurrencies.h"
#import "LBWorkspace.h"
#import "LBMainWindowController.h"
#import "LBStockOrderWindowController.h"
#import "LBStockCountWindowController.h"
#import "ComponentChange+CoreDataClass.h"
#import "LBAlerts.h"
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>

NSNotificationName const LBStockDidChangeNotification = @"LBStockDidChangeNotification";
NSString *const LBStockCatalogKey = @"LBStockCatalog";

@implementation LBStockEditor {
    BOOL _printing;
}

@synthesize task = _task, tasks = _tasks, waiting = _waiting;

- (instancetype)initWithStore:(LBStore *)store nibName:(NSString *)name {
    if ((self = [super initWithNibName:name bundle:[NSBundle bundleForClass:[LBStockEditor class]]])) {
        _store = store;
        _context = [store newContext];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(stockDidChange:) name:LBStockDidChangeNotification
                                                   object:nil];
        /* Offline first: what a sync brought down, read again. */
        if (store.local) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeDidSync:)
                                                                      name:LBLocalStoreDidSyncNotification object:store.local];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    LBDayPickersInUTC(self.view);
    [self readAgain];
    /* The rules what is edited breaks, at its fields. */
    _fieldIssues = self.inspectorView ? [[LBFieldIssues alloc] initWithViews:@[ self.view, self.inspectorView ]]
                                      : [[LBFieldIssues alloc] initWithView:self.view];
    [_fieldIssues setNeedsRefresh];
    [self offerCurrenciesUnder:self.view];
    if (self.inspectorView) [self offerCurrenciesUnder:self.inspectorView];
}

/* The currencies a money field picks from (LBCurrencies'): its catalog's
   and the user's first. */
- (NSArray<NSString *> *)currencyCodes {
    NSMutableArray<NSString *> *codes = [[[LBCurrencies alloc] init].codes mutableCopy];
    for (NSString *own in @[ self.user.currency ?: @"", _catalog.currency ?: @"" ]) {
        if (!own.length) continue;
        [codes removeObject:own];
        [codes insertObject:own atIndex:0];
    }
    return codes;
}

/* Each currency's combo box (its identifier ...Currency), and each table's
   currency column (its combo box cells), offered the currencies. */
- (void)offerCurrenciesUnder:(NSView *)view {
    NSArray<NSString *> *codes = nil;
    if ([view isKindOfClass:[NSComboBox class]] && [view.identifier hasSuffix:@"Currency"]) {
        NSComboBox *box = (NSComboBox *)view;
        [box removeAllItems];
        [box addItemsWithObjectValues:codes = [self currencyCodes]];
    }
    if ([view isKindOfClass:[NSTableView class]]) {
        for (NSTableColumn *column in ((NSTableView *)view).tableColumns) {
            if (![column.identifier hasSuffix:@"Currency"] || ![column.dataCell isKindOfClass:[NSComboBoxCell class]]) continue;
            NSComboBoxCell *cell = column.dataCell;
            [cell removeAllItems];
            [cell addItemsWithObjectValues:codes ?: (codes = [self currencyCodes])];
        }
    }
    for (NSView *each in view.subviews) [self offerCurrenciesUnder:each];
    if ([view isKindOfClass:[NSTabView class]]) {
        for (NSTabViewItem *item in ((NSTabView *)view).tabViewItems) {
            if (item.view.superview != view) [self offerCurrenciesUnder:item.view];
        }
    }
}

- (User *)user {
    return [self own:_store.user];
}

- (id)own:(NSManagedObject *)object {
    if (!object) return nil;
    if (object.managedObjectContext == _context) return object;
    return [_context existingObjectWithID:object.objectID error:NULL];
}

- (NSArray<NSSortDescriptor *> *)byTitle {
    return LBByTitle();
}

#pragma mark Reading

- (void)readAgain {
}

- (NSArray *)fetch:(Class)cls where:(NSPredicate *)predicate sortedBy:(NSArray<NSSortDescriptor *> *)order {
    NSError *error = nil;
    NSArray *found = [cls lb_where:predicate sortedBy:order inContext:_context error:&error];
    if (!found) [self reportError:error];
    return found ?: @[];
}

- (void)stockDidChange:(NSNotification *)note {
    if (!self.isWindowLoaded) return;
    NSManagedObjectID *changed = note.userInfo[LBStockCatalogKey];
    if (!changed || !_catalog || [changed isEqual:_catalog.objectID]) [self storeDidSync:nil];
}

/* What a sync brought down, or another window saved, read again. */
- (void)storeDidSync:(NSNotification *)note {
    if (!self.isWindowLoaded) return;
    /* Not while the user types: once they are done. */
    if (LBTyping(self.window)) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(storeDidSync:) object:nil];
        return [self performSelector:@selector(storeDidSync:) withObject:nil afterDelay:1];
    }
    [self readAgain];
}

- (void)announce {
    NSDictionary *info = _catalog && !_catalog.objectID.isTemporaryID ? @{ LBStockCatalogKey: _catalog.objectID } : nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:LBStockDidChangeNotification object:self userInfo:info];
}

#pragma mark Editing

- (NSArray<NSArrayController *> *)editedControllers {
    return @[];
}

- (BOOL)commitEdits {
    if (self.isWindowLoaded && ![self.window makeFirstResponder:nil]) return NO;
    for (NSArrayController *controller in [self editedControllers]) {
        if (![controller commitEditing]) return NO;
    }
    return YES;
}

/* An amount typed with no currency (an item's, a line's, a supplier's):
   the catalog's, else the user's. */
- (void)completeMoney {
    NSMutableSet *changed = [NSMutableSet setWithSet:_context.insertedObjects];
    [changed unionSet:_context.updatedObjects];
    NSString *currency = _catalog.currency ?: self.user.currency;
    for (NSManagedObject *object in changed) {
        if ([object isKindOfClass:[SaleLine class]]) {
            SaleLine *line = (SaleLine *)object;
            if (line.linePriceAmount && !line.linePriceCurrency) line.linePriceCurrency = currency;
        } else if ([object isKindOfClass:[PurchaseLine class]]) {
            PurchaseLine *line = (PurchaseLine *)object;
            if (line.lineUnitCostAmount && !line.lineUnitCostCurrency) line.lineUnitCostCurrency = currency;
        } else if ([object isKindOfClass:[SupplierItem class]]) {
            SupplierItem *bought = (SupplierItem *)object;
            if (bought.supplierCostAmount && !bought.supplierCostCurrency) bought.supplierCostCurrency = currency;
        } else if ([object isKindOfClass:[StockItem class]]) {
            StockItem *item = (StockItem *)object;
            if (item.priceAmount && !item.priceCurrency) item.priceCurrency = currency;
            if (item.unitCostAmount && !item.unitCostCurrency) item.unitCostCurrency = currency;
        }
    }
}

/* Saved, not yet said to the others. */
- (BOOL)saveHere {
    /* Nothing left to save (a form saved it): saved, what was refused
       before no longer so. */
    if (!_context.lb_hasUnsavedChanges) {
        _lastError = nil;
        return YES;
    }
    [self completeMoney];
    NSError *error = nil;
    if ([_store saveContext:_context error:&error]) {
        _lastError = nil;
        return YES;
    }
    [self reportError:error];
    return NO;
}

- (BOOL)saveChanges {
    if (![self commitEdits] || ![self saveHere]) return NO;
    [self announce];
    return YES;
}

- (id)performAction:(NSString *)name on:(NSManagedObject *)object parameters:(NSDictionary *)parameters {
    if (![self commitEdits] || ![self saveHere]) return nil;
    NSError *error = nil;
    /* Offline first, done here and saved here (then synced); online, the
       server's. */
    id result = [_store performAction:name on:object parameters:parameters error:&error];
    if (result && _store.local && ![_store saveContext:_context error:&error]) {
        [_context rollback];
        result = nil;
    }
    if (result) _lastError = nil;
    else [self reportError:error];
    [self announce];
    return result;
}

/* A save's refusal, each violation said, wherever it comes from (a save
   here, an action's save offline): Core Data's message names none. */
- (void)reportError:(NSError *)error {
    if (error.userInfo[NSDetailedErrorsKey] || error.userInfo[NSValidationKeyErrorKey]) {
        error = [NSError errorWithDomain:error.domain code:error.code
                                userInfo:@{ NSLocalizedDescriptionKey: @"The changes break the stock's rules",
                                            NSLocalizedRecoverySuggestionErrorKey: [[LBLocalStore sentencesOfError:error] componentsJoinedByString:@"\n"] }];
    }
    _lastError = error;
    if (error && !_quiet) [self presentError:error];
}

- (void)refuse:(NSString *)why {
    [self reportError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSValidationErrorMinimum userInfo:@{ NSLocalizedDescriptionKey: why }]];
}

- (NSDecimalNumber *)typed:(NSString *)text {
    NSDecimalNumber *quantity = text.length ? [NSDecimalNumber decimalNumberWithString:text locale:[NSLocale currentLocale]] : nil;
    if (!quantity || quantity == [NSDecimalNumber notANumber]) {
        [self refuse:@"Say how many: a number."];
        return nil;
    }
    return quantity;
}

- (BOOL)openSourceOfMove:(Move *)move {
    NSManagedObject *order = move.receipt.purchaseOrder ?: move.purchaseLine.purchaseOrder ?: move.returnedPurchaseLine.purchaseOrder
                             ?: move.supplierReturn.purchaseOrder ?: move.shipment.saleOrder ?: move.saleLine.saleOrder
                             ?: move.returnedSaleLine.saleOrder ?: move.customerReturn.saleOrder;
    NSManagedObject *of = order ?: move.stockCount;
    LBWorkspace *workspace = [LBWorkspace current];
    if (of) {
        /* Its screen open already: shown again. */
        for (LBScreen *screen in workspace.keptScreens) {
            NSManagedObject *shown = [screen isKindOfClass:[LBStockOrderWindowController class]] ? ((LBStockOrderWindowController *)screen).order
                                     : [screen isKindOfClass:[LBStockCountWindowController class]] ? ((LBStockCountWindowController *)screen).stockCount
                                                                                                  : nil;
            if ([shown.objectID isEqual:of.objectID]) {
                [screen showWindow:self];
                return YES;
            }
        }
        LBStockEditor *screen = order ? [[LBStockOrderWindowController alloc] initWithStore:self.store order:order]
                                      : [[LBStockCountWindowController alloc] initWithStore:self.store count:move.stockCount];
        screen.quiet = self.quiet;
        [screen showWindow:self];
        return YES;
    }
    if (move.componentChange && [workspace.windowController showRecord:move.componentChange]) return YES;
    NSBeep();
    return NO;
}

- (BOOL)savable {
    return YES;
}

- (IBAction)save:(id)sender {
    [self saveChanges];
}

- (IBAction)revertChanges:(id)sender {
    if (self.isWindowLoaded) [self.window makeFirstResponder:nil];
    [_context rollback];
    [self readAgain];
}

- (BOOL)shouldClose {
    if (![self commitEdits]) return NO;
    if (!_context.lb_hasUnsavedChanges) return YES;
    /* Quiet (a test): no alert, which nobody would answer; refused,
       what is unsaved said. */
    if (self.quiet) {
        NSArray *said = [_context lb_unsavedChanges];
        [self refuse:[NSString stringWithFormat:@"%@ would ask to save its changes: %@", self.title ?: NSStringFromClass([self class]),
                                                [said componentsJoinedByString:@"; "]]];
        NSLog(@"%@", self.lastError.localizedDescription);
        return NO;
    }
    NSAlert *alert = LBSaveChangesAlert(self.title.length ? [NSString stringWithFormat:@"“%@”", self.title] : nil);
    NSModalResponse answer = LBAskInSheet(alert, self.window);
    if (answer == NSAlertSecondButtonReturn) return NO;
    if (answer == NSAlertThirdButtonReturn) {
        [_context rollback];
        return YES;
    }
    return [self saveChanges];
}

/* Left for another screen as it would close: its changes saved or let go. */
- (BOOL)shouldLeave {
    return [self shouldClose];
}

#pragma mark Its forms, and its tasks

- (NSString *)businessKey {
    return nil;
}

/* The model's form opened on the object as the context has it now, given
   what it comes with, saved as the store saves; its values as a view binds
   them (LBFormValues.h). nil, and why said, where it does not open. */
- (LBFormValues *)valuesOfForm:(NSString *)name given:(NSDictionary *)given object:(NSManagedObject *)object {
    LBStore *store = self.store;
    NSError *error = nil;
    LBFormValues *values = [LBFormValues valuesOfForm:name on:object given:given writing:YES context:self.context
                                               saving:^BOOL(NSManagedObjectContext *context, NSError **failure) {
        return [store saveContext:context error:failure];
    } error:&error];
    if (!values) [self reportError:error];
    return values;
}

/* What a save refused, said: at its fields where they are shown, the rest
   in the form's words. */
- (void)refuseForm:(LBFormValues *)values error:(NSError *)error {
    /* What the store refused, each violation said (Core Data's own name
       the object and the property); else under the controls. */
    NSError *failure = error ?: [LBFormValues saveFailureOf:values.session];
    if (failure) return [self reportError:failure];
    NSArray<NSString *> *rest = [_fieldIssues showProblems:values.session.errors of:values];
    [self refuse:rest.count ? [rest componentsJoinedByString:@"\n"] : @"Not saved: see under its fields."];
}

/* A step's form saved, opened again on its object as it is now (what its
   sheet changed of it), then its instance submitted to the order's task
   of it where one is open: the process goes on with it. */
- (BOOL)submitForm:(LBFormValues *)values sheet:(NSWindow *)sheet {
    [sheet makeFirstResponder:nil];
    LBFormValues *now = [self valuesOfForm:values.session.form.name given:values.session.given object:values.object];
    NSError *error = nil;
    if (!now || ![now.session save:&error]) {
        if (now) [self refuseForm:now error:error];
        return NO;
    }
    [self saveChanges];
    /* The server's tasks, where it has some: opened from Go > Tasks,
       those; from the stock's window, asked here. */
    if (!_tasks && self.store.serviceRoot) _tasks = [[LBTasks alloc] initWithServiceRoot:self.store.serviceRoot signIn:self.store.signIn];
    NSString *formName = now.session.form.name;
    NSString *about = self.businessKey;
    NSString *instance = [LBTasks instanceOf:now.session];
    /* What the form saved, at the server before its task is told: the
       process goes on with the facts. Offline first, where the server
       cannot be reached, the step waits, saved (Go > Tasks), and is
       submitted after a sync. */
    if (![self.store syncAndWait:&error]) {
        if (self.store.local) return [self wait:formName about:about instance:instance task:_task.name];
        [self reportError:error];
        return NO;
    }
    error = nil;
    LBTask *task = [_task.formName isEqualToString:formName] ? _task : [_tasks openTaskOfForm:formName about:about error:&error];
    if (!task && self.store.local && [LBTasks isUnreachable:error]) return [self wait:formName about:about instance:instance task:_task.name];
    if (error) [self reportError:error];
    if (task && ![_tasks submitInstance:instance toTask:task error:&error]) {
        if (self.store.local && [LBTasks isUnreachable:error]) return [self wait:formName about:about instance:instance task:task.name];
        [self reportError:error];
        return NO;
    }
    /* Submitted: one of it that waited is done with. */
    for (LBPendingSubmission *waiting in [self.store.local.appState pendingSubmissions]) {
        if (task && [waiting.formName isEqualToString:formName] && [waiting.businessKey isEqualToString:about]) [self.store.local.appState removeSubmission:waiting];
    }
    [self.store.local statusChanged];
    _waiting = nil;
    [self stepDone:formName];
    return YES;
}

/* The step saved here, waiting to be submitted (LBAppState): said, unless
   quiet. */
- (BOOL)wait:(NSString *)formName about:(NSString *)about instance:(NSString *)instance task:(NSString *)taskName {
    _waiting = [self.store.local.appState keepSubmissionOfForm:formName about:about taskName:taskName instance:instance];
    /* Said in the sync's status (the toolbar): "1 step waiting in Tasks";
       not an alert, which would only inform (HIG). */
    [self.store.local statusChanged];
    return YES;
}

/* The step of the form's done here: the title says it no more, and the
   tasks are asked again. */
- (void)stepDone:(NSString *)form {
    if (![_task.formName isEqualToString:form]) return;
    self.task = nil;
    [_tasks noteChange];
}

#pragma mark Lists edited

/* A new object of the class, its key given. */
- (id)newOf:(Class)cls {
    NSManagedObject *made = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass(cls) inManagedObjectContext:self.context];
    [made setValue:[NSUUID UUID] forKey:@"id"];
    return made;
}

/* A new row of the list (the key of one of its lists): listed, chosen,
   the column's cell ready to be typed. */
- (void)add:(NSManagedObject *)row list:(NSString *)key to:(NSArrayController *)controller editing:(NSInteger)column of:(NSTableView *)table {
    [self setValue:[[self valueForKey:key] arrayByAddingObject:row] forKey:key];
    [controller setSelectedObjects:@[ row ]];
    NSUInteger index = [controller.arrangedObjects indexOfObjectIdenticalTo:row];
    if (table && index != NSNotFound) [table editColumn:column row:(NSInteger)index withEvent:nil select:YES];
}

/* The chosen ones of the controller deleted, and no longer listed. */
- (void)remove:(NSArrayController *)controller list:(NSString *)key {
    NSArray *chosen = controller.selectedObjects;
    for (NSManagedObject *row in chosen) [self.context deleteObject:row];
    NSMutableArray *left = [[self valueForKey:key] mutableCopy];
    [left removeObjectsInArray:chosen];
    [self setValue:left forKey:key];
}

- (LBPicker *)itemPickerTitled:(NSString *)title of:(NSArray<StockItem *> *)items chosen:(NSArray<StockItem *> *)chosen several:(BOOL)several {
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    NSMutableSet<Category *> *categories = [NSMutableSet set];
    for (StockItem *item in items) {
        NSArray *codes = [[item.itemCodes valueForKey:@"codeText"] allObjects];
        [rows addObject:[LBPickerRow rowOf:item columns:@[ item.lbTitle ?: @"", item.sku ?: @"", item.category.lbTitle ?: @"",
                                                           [item.totalQuantity descriptionWithLocale:[NSLocale currentLocale]] ?: @"0",
                                                           [codes componentsJoinedByString:@", "] ?: @"" ]]];
        for (Category *each = item.category; each; each = each.parent) [categories addObject:each];
    }
    LBPicker *picker = [[LBPicker alloc] initWithTitle:title columns:@[ @"Item", @"SKU", @"Category", @"On hand", @"Codes" ] rows:rows
                                                chosen:chosen several:several];
    picker.needsOne = YES;
    if (categories.count) {
        NSMutableArray *titles = [NSMutableArray arrayWithObject:@"All categories"];
        NSMutableArray *where = [NSMutableArray arrayWithObject:[NSPredicate predicateWithValue:YES]];
        /* Each takes in those within it. */
        for (Category *category in [categories sortedArrayUsingDescriptors:LBByTitle()]) {
            [titles addObject:category.lbTitle];
            [where addObject:[NSPredicate predicateWithBlock:^BOOL(LBPickerRow *row, NSDictionary *bindings) {
                for (Category *each = ((StockItem *)row.object).category; each; each = each.parent) {
                    if (each == category) return YES;
                }
                return NO;
            }]];
        }
        [picker narrowBy:@"Category:" choices:titles where:where];
    }
    return picker;
}

#pragma mark Labels

- (void)pick:(LBPicker *)picker then:(void (^)(NSArray *chosen))then {
    picker.needsOne = YES;
    _labelPicker = picker;
    [picker beginSheetForWindow:self.window completion:^(NSArray *chosen) {
        self->_labelPicker = nil;
        if (chosen.count) then(chosen);
    }];
}

- (void)chooseLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things titled:(NSString *)title {
    if (![self commitEdits] || !things.count) return;
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    NSMutableArray *unlabelled = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in things) {
        [rows addObject:[LBPickerRow rowOf:thing columns:@[ thing.lb_labelTitle, thing.lb_labelDetail, thing.assetTag ?: @"", thing.lbLabelState ]]];
        if (!thing.label) [unlabelled addObject:thing];
    }
    [self pick:[[LBPicker alloc] initWithTitle:title columns:@[ @"Label of", @"Where or which", @"Code", @"Label" ] rows:rows
                                        chosen:unlabelled several:YES]
          then:^(NSArray *chosen) { [self printLabelsOf:chosen]; }];
}

- (void)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things {
    NSArray<Printer *> *printers = [Printer lb_allInContext:self.context];
    if (!printers.count) return [self refuse:@"Set up a printer first: Printers, under Settings in the sidebar."];
    void (^on)(Printer *) = ^(Printer *printer) {
        [self print:^BOOL(LBPrinting *printing, NSError **error) { return [printing printLabelsOf:things on:printer error:error]; }];
    };
    if (printers.count == 1) return on(printers[0]);
    NSMutableArray<LBPickerRow *> *rows = [NSMutableArray array];
    for (Printer *printer in printers) [rows addObject:[LBPickerRow rowOf:printer columns:@[ printer.lbTitle, printer.printerAddress ?: @"" ]]];
    [self pick:[[LBPicker alloc] initWithTitle:@"Print On" columns:@[ @"Printer", @"Address" ] rows:rows chosen:@[ printers[0] ] several:NO]
          then:^(NSArray *chosen) { on(chosen[0]); }];
}

- (BOOL)print:(BOOL (^)(LBPrinting *, NSError **))what {
    /* The run loop turns while the server is asked: not twice at once. */
    if (_printing || ![self saveChanges]) return NO;
    _printing = YES;
    NSError *error = nil;
    BOOL printed = what([[LBPrinting alloc] initWithStore:_store.local], &error);
    _printing = NO;
    [self reportError:printed ? nil : error];
    [self announce];
    return printed;
}

@end
