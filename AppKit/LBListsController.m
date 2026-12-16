#import "LBListsController.h"
#import "LBMainWindowController.h"
#import "LBWorkspace.h"
#import "LBStore.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "ExpenseKind+CoreDataClass.h"
#import "Option+CoreDataClass.h"
#import "ExchangeRate+CoreDataClass.h"

@implementation LBListsController {
    LBMainWindowController *_logbook;
}

- (instancetype)initWithLogbook:(LBMainWindowController *)logbook {
    if ((self = [super initWithNibName:@"Lists" bundle:[NSBundle bundleForClass:[LBListsController class]]])) _logbook = logbook;
    return self;
}

- (NSManagedObjectContext *)context {
    return _logbook.context;
}

- (NSArray<NSSortDescriptor *> *)byTitle {
    return _logbook.byTitle;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Lists";
    /* The user's own checklists: drivers go through their owners'. */
    User *user = _logbook.store.user;
    if (user) _checklists.fetchPredicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(user)), user];
    NSString *position = NSStringFromSelector(@selector(position));
    _questions.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:position ascending:YES] ];
    _options.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:position ascending:YES] ];
    /* The latest rates first; each on a day of the model's (a UTC one), a
       factor of up to six places. */
    _exchangeRates.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:NSStringFromSelector(@selector(date)) ascending:NO] ];
    NSDateFormatter *day = [[NSDateFormatter alloc] init];
    day.dateStyle = NSDateFormatterShortStyle;
    day.timeStyle = NSDateFormatterNoStyle;
    day.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    [[_exchangeRatesTable tableColumnWithIdentifier:NSStringFromSelector(@selector(date))].dataCell setFormatter:day];
    NSNumberFormatter *factor = [[NSNumberFormatter alloc] init];
    factor.numberStyle = NSNumberFormatterDecimalStyle;
    factor.generatesDecimalNumbers = YES;
    factor.maximumFractionDigits = 6;
    [[_exchangeRatesTable tableColumnWithIdentifier:NSStringFromSelector(@selector(factor))].dataCell setFormatter:factor];
    _expenseKindsTable.delegate = self;
    _exchangeRatesTable.delegate = self;
    /* The inspector's page, its tab's at first. */
    if (self.tabs.selectedTabViewItem) [self.inspectorPages selectTabViewItemWithIdentifier:self.tabs.selectedTabViewItem.identifier];
}

/* A kind of expense or an exchange rate is typed over only before it is
   saved: the server keeps them as they were added. */
- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSArrayController *controller = tableView == _expenseKindsTable ? _expenseKinds : tableView == _exchangeRatesTable ? _exchangeRates : nil;
    if (!controller || row < 0 || row >= (NSInteger)[controller.arrangedObjects count]) return YES;
    return [(NSManagedObject *)controller.arrangedObjects[(NSUInteger)row] isInserted];
}

- (void)showTab:(NSString *)identifier {
    [[LBWorkspace current] showListsTab:identifier];
}

/* Left: what was typed kept, saved with the logbook's other changes. */
- (BOOL)shouldLeave {
    if (!self.isViewLoaded) return YES;
    if (![self.window makeFirstResponder:nil]) return NO;
    for (NSArrayController *controller in @[ _expenseKinds, _checklists, _questions, _options, _exchangeRates ]) {
        if (![controller commitEditing]) return NO;
    }
    return YES;
}

/* The object new in a list chosen, its name ready to be typed over. */
- (void)choose:(id)object in:(NSArrayController *)controller table:(NSTableView *)table {
    /* An entity's controller has it once the context has said so. */
    [self.context processPendingChanges];
    [controller rearrangeObjects];
    [controller setSelectedObjects:@[ object ]];
    NSUInteger row = [controller.arrangedObjects indexOfObjectIdenticalTo:object];
    if (row != NSNotFound) [table editColumn:0 row:(NSInteger)row withEvent:nil select:YES];
}

- (id)chosenIn:(NSArrayController *)controller {
    NSArray *chosen = controller.selectedObjects;
    return chosen.count == 1 ? chosen[0] : nil;
}

/* A name not taken yet in the list, from the one given. */
- (NSString *)name:(NSString *)name freeIn:(NSArray *)objects {
    NSSet *taken = [NSSet setWithArray:[objects valueForKey:NSStringFromSelector(@selector(lbTitle))]];
    NSString *free = name;
    for (NSUInteger n = 2; [taken containsObject:free]; n++) free = [NSString stringWithFormat:@"%@ %lu", name, (unsigned long)n];
    return free;
}

/* The chosen object removed, unless it stays, which is said. */
- (void)remove:(NSManagedObject *)object {
    if (!object) return;
    NSError *kept = object.lb_whyKept;
    if (kept) return [_logbook reportError:kept];
    [object lb_remove];
}

#pragma mark Kinds of expense

- (IBAction)addExpenseKind:(id)sender {
    if (![self.window makeFirstResponder:nil]) return;
    ExpenseKind *kind = [ExpenseKind lb_newNamed:[self name:@"New kind" freeIn:_expenseKinds.arrangedObjects] inContext:self.context];
    [self choose:kind in:_expenseKinds table:_expenseKindsTable];
}

- (IBAction)removeExpenseKind:(id)sender {
    [self remove:[self chosenIn:_expenseKinds]];
}

#pragma mark Checklists

- (IBAction)addChecklist:(id)sender {
    if (![self.window makeFirstResponder:nil]) return;
    Checklist *checklist = [Checklist lb_newNamed:[self name:@"New checklist" freeIn:_checklists.arrangedObjects] of:_logbook.store.user
                                        inContext:self.context];
    [self choose:checklist in:_checklists table:_checklistsTable];
}

- (IBAction)removeChecklist:(id)sender {
    [self remove:[self chosenIn:_checklists]];
}

#pragma mark Questions

- (IBAction)addQuestion:(id)sender {
    Checklist *checklist = [self chosenIn:_checklists];
    if (!checklist || ![self.window makeFirstResponder:nil]) return;
    Question *question = [checklist lb_addQuestion:@"New question"];
    [self choose:question in:_questions table:_questionsTable];
}

- (IBAction)removeQuestion:(id)sender {
    [self remove:[self chosenIn:_questions]];
}

/* The chosen question changes places with the one before or after it. */
- (void)moveQuestionBy:(NSInteger)step {
    Question *question = [self chosenIn:_questions];
    NSArray<Question *> *ordered = _questions.arrangedObjects;
    NSUInteger at = question ? [ordered indexOfObjectIdenticalTo:question] : NSNotFound;
    if (at == NSNotFound || (step < 0 && at == 0) || (step > 0 && at + 1 >= ordered.count)) return;
    [question lb_swapPlacesWith:ordered[at + step]];
    [_questions rearrangeObjects];
    [_questions setSelectedObjects:@[ question ]];
}

- (IBAction)moveQuestionUp:(id)sender {
    [self moveQuestionBy:-1];
}

- (IBAction)moveQuestionDown:(id)sender {
    [self moveQuestionBy:1];
}

#pragma mark Options

- (IBAction)addOption:(id)sender {
    Question *question = [self chosenIn:_questions];
    if (!question.lbTakesOptions || ![self.window makeFirstResponder:nil]) return;
    Option *option = [question lb_addOption:@"New option"];
    [self choose:option in:_options table:_optionsTable];
}

- (IBAction)removeOption:(id)sender {
    [self remove:[self chosenIn:_options]];
}

#pragma mark Exchange rates

/* Today's rate, 1 to 1 into the user's currency: the base and the factor
   are typed over. */
- (IBAction)addExchangeRate:(id)sender {
    if (![self.window makeFirstResponder:nil]) return;
    ExchangeRate *rate = [ExchangeRate lb_newTodayInto:_logbook.store.user.lbCurrency ?: LBDeviceCurrency() inContext:self.context];
    [self.context processPendingChanges];
    [_exchangeRates rearrangeObjects];
    [_exchangeRates setSelectedObjects:@[ rate ]];
    NSUInteger row = [_exchangeRates.arrangedObjects indexOfObjectIdenticalTo:rate];
    NSInteger column = [_exchangeRatesTable columnWithIdentifier:NSStringFromSelector(@selector(baseCurrency))];
    if (row != NSNotFound && column >= 0) [_exchangeRatesTable editColumn:column row:(NSInteger)row withEvent:nil select:YES];
}

- (IBAction)removeExchangeRate:(id)sender {
    ExchangeRate *rate = [self chosenIn:_exchangeRates];
    if (!rate) return;
    NSError *kept = rate.lb_whyKept;
    if (kept) return [_logbook reportError:kept];
    /* Through the list (entity mode: deleted from the context too), so it
       is no longer listed at once, not after the context's pending
       changes are processed. */
    [_exchangeRates removeObject:rate];
}

/* Save: what was typed kept, then saved with the logbook's other
   changes; the lists stay shown. */
- (IBAction)save:(id)sender {
    if (![self.window makeFirstResponder:nil]) return;
    for (NSArrayController *controller in @[ _expenseKinds, _checklists, _questions, _options, _exchangeRates ]) {
        if (![controller commitEditing]) return;
    }
    [_logbook saveLogbook];
}

- (IBAction)revertChanges:(id)sender {
    [_logbook revertLogbook];
    /* Each list read again: what was added and let go no longer in it
       (GNUstep's controllers keep a rolled-back object listed). */
    NSError *error = nil;
    for (NSArrayController *controller in @[ _expenseKinds, _checklists, _exchangeRates ]) {
        if (![controller fetchWithRequest:nil merge:NO error:&error]) [_logbook reportError:error];
    }
}

- (BOOL)savable {
    return YES;
}


/* The inspector's page as its tab: the chosen row's form, where the tab
   has one. */
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    if (tabView == self.tabs) [self inspectorFollowTab:item];
}

@end
