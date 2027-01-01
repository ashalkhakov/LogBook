#import "LBLabelSettingsController.h"
#import "LBWorkspace.h"

@interface LBLabelSettingsController ()
@property (nonatomic, readwrite, copy) NSArray<Printer *> *printers;
@property (nonatomic, readwrite, copy) NSArray<Label *> *labelsToStickOn;
@property (nonatomic, readwrite, copy) NSArray<CodePool *> *pools;
@property (nonatomic, readwrite, copy) NSArray<TagAssignment *> *codesGiven;
@end

@implementation LBLabelSettingsController

- (instancetype)initWithStore:(LBStore *)store {
    if ((self = [super initWithStore:store nibName:@"LabelSettings"])) {
        _printers = @[];
        _labelsToStickOn = @[];
        _pools = @[];
        _codesGiven = @[];
    }
    return self;
}

/* The next code is looked up: none shown by the time the context goes, or
   its form asks for it there. */
- (void)dealloc {
    [_poolList unbind:@"contentArray"];
    _poolList.content = nil;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Settings";
    [self inspectorFollowTab:self.tabs.selectedTabViewItem];
}

- (void)showTab:(NSString *)identifier {
    [[LBWorkspace current] showSettingsTab:identifier];
}

- (NSArray<NSArrayController *> *)editedControllers {
    return @[ _printerList, _poolList ];
}

- (void)readAgain {
    for (Class each in @[ [Printer class], [CodePool class] ]) [self fetch:each where:nil sortedBy:nil];
    self.printers = [Printer lb_allInContext:self.context];
    self.labelsToStickOn = [Label lb_toStickOnInContext:self.context];
    self.pools = [CodePool lb_allInContext:self.context];
    self.codesGiven = [TagAssignment lb_allInContext:self.context];
}

#pragma mark Printers and labels

- (IBAction)addPrinter:(id)sender {
    if (![self commitEdits]) return;
    [self add:[Printer lb_newNamed:@"New Printer" inContext:self.context] list:@"printers" to:_printerList editing:0 of:_printersTable];
}

- (IBAction)removePrinter:(id)sender {
    [self remove:_printerList list:@"printers"];
}

- (IBAction)printTestLabel:(id)sender {
    if (![self commitEdits]) return;
    Printer *printer = _printerList.selectedObjects.firstObject;
    if (printer) [self print:^BOOL(LBPrinting *printing, NSError **error) { return [printing testPrinter:printer error:error]; }];
}

- (IBAction)printLabelsAgain:(id)sender {
    NSMutableArray *things = [NSMutableArray array];
    for (Label *label in _labelList.selectedObjects) if (label.lb_thing) [things addObject:label.lb_thing];
    if (things.count) [self printLabelsOf:things];
}

- (IBAction)markStuckOn:(id)sender {
    for (Label *label in _labelList.selectedObjects) [label lb_stuckOnAt:[NSDate date]];
    [self saveChanges];
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    if (tabView == self.tabs) [self inspectorFollowTab:item];
}

/* The form of the tab's own list, though none of it is chosen yet: a
   printer just added has its form there. */
- (void)inspectorFollowTab:(NSTabViewItem *)item {
    NSTableView *list = [item.identifier isEqual:@"codes"] ? _poolsTable : _printersTable;
    [self showInspectorPage:[self inspectorPageForList:list]];
}

@end
