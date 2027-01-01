// The label settings (LabelSettings.xib; docs/STOCK.md, Labels), which
// stock and maintenance share, a page each: the printers, and the labels of
// everything printed and not stuck on yet; and where codes come from, with
// the codes given. Save saves them. It reads the printers, the labels, the
// pools codes are taken from and what was given out of them.

#import "LBStockEditor.h"

NS_ASSUME_NONNULL_BEGIN

@interface LBLabelSettingsController : LBStockEditor <NSTabViewDelegate>

- (instancetype)initWithStore:(LBStore *)store;
// Shown in the main pane, at its page of that identifier: printers, codes.
- (void)showTab:(NSString *)identifier;

@property (nonatomic, readonly, copy) NSArray<Printer *> *printers;
@property (nonatomic, readonly, copy) NSArray<Label *> *labelsToStickOn;
@property (nonatomic, readonly, copy) NSArray<CodePool *> *pools;
@property (nonatomic, readonly, copy) NSArray<TagAssignment *> *codesGiven;
@property (nonatomic, strong) IBOutlet NSTabView *tabs;
@property (nonatomic, strong) IBOutlet NSArrayController *printerList;
@property (nonatomic, strong) IBOutlet NSArrayController *labelList;
@property (nonatomic, strong) IBOutlet NSArrayController *poolList;
@property (nonatomic, strong) IBOutlet NSArrayController *givenList;
@property (nonatomic, strong) IBOutlet NSTableView *printersTable;
@property (nonatomic, strong) IBOutlet NSTableView *labelsTable;
@property (nonatomic, strong) IBOutlet NSTableView *poolsTable;
@property (nonatomic, strong) IBOutlet NSTableView *givenTable;

- (IBAction)addPrinter:(nullable id)sender;
- (IBAction)removePrinter:(nullable id)sender;
// A label that says it is a test, on the chosen printer.
- (IBAction)printTestLabel:(nullable id)sender;
// Of the labels to stick on, the chosen: printed again; said to be on.
- (IBAction)printLabelsAgain:(nullable id)sender;
- (IBAction)markStuckOn:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
