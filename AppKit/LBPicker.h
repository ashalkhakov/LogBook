// A picker (Picker.xib), as a value help dialog is (OpenUI5's
// TableSelectDialog; OrderFlow's ProductPicker): a sheet over the window
// listing what may be chosen, one row each with a box to tick, browsed and
// searched, then Choose (or Cancel). Several rows or one, as it is set up;
// Clear unticks them all. Its rows are given (LBPickerRow): what each says
// in its columns, titled by the caller, and the object it stands for.

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LBPickerRow : NSObject
+ (instancetype)rowOf:(id)object columns:(NSArray<NSString *> *)columns;
@property (nonatomic, readonly, strong) id object;
// What its columns say, in order (five at most).
@property (nonatomic, readonly, copy) NSString *column0;
@property (nonatomic, readonly, copy) NSString *column1;
@property (nonatomic, readonly, copy) NSString *column2;
@property (nonatomic, readonly, copy) NSString *column3;
@property (nonatomic, readonly, copy) NSString *column4;
// Ticked.
@property (nonatomic) BOOL chosen;
@end

@interface LBPicker : NSObject <NSTableViewDelegate>

// The rows, the columns' titles (one to five), the objects ticked at
// first; several may be chosen, or only one.
- (instancetype)initWithTitle:(NSString *)title columns:(NSArray<NSString *> *)titles rows:(NSArray<LBPickerRow *> *)rows
                       chosen:(NSArray *)chosen several:(BOOL)several;

@property (nonatomic, strong) IBOutlet NSWindow *panel;
@property (nonatomic, strong) IBOutlet NSTableView *table;
@property (nonatomic, strong) IBOutlet NSArrayController *list;
@property (nonatomic, strong) IBOutlet NSSearchField *searchField;
// Beside the search, shown where the rows may be narrowed (-narrowBy:…).
@property (nonatomic, strong) IBOutlet NSTextField *scopeLabel;
@property (nonatomic, strong) IBOutlet NSPopUpButton *scopeButton;
@property (nonatomic, readonly, copy) NSString *title;
// "3 selected", as the bar under the list says it.
@property (nonatomic, readonly, copy) NSString *countText;
@property (nonatomic, readonly, copy) NSArray<LBPickerRow *> *rows;

// One at least is to be chosen (lines to add), where none ticked would mean
// all of them otherwise (a filter): none ticked, Choose takes the row
// highlighted, the first one found by a search.
@property (nonatomic) BOOL needsOne;

// Shown as a sheet over the window; done, the objects ticked (in the rows'
// order), or nil for Cancel.
- (void)beginSheetForWindow:(NSWindow *)window completion:(void (^)(NSArray *_Nullable chosen))completion;
// A pop-up beside the search, titled by the label, narrowing the rows:
// each choice's title, and what a row's object is to be for it (evaluated
// on the row: "object"); the first chosen at first.
- (void)narrowBy:(NSString *)label choices:(NSArray<NSString *> *)titles where:(NSArray<NSPredicate *> *)predicates;
// The rows narrowed to the scope chosen, and to those whose columns have
// the text.
- (IBAction)search:(nullable id)sender;
// A row's box ticked or not (its column's action), or a row clicked on
// in a picker of one: the count said again.
- (IBAction)rowTicked:(nullable id)sender;
- (IBAction)clear:(nullable id)sender;
- (IBAction)choose:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;
// The objects ticked now.
- (NSArray *)chosenObjects;

@end

NS_ASSUME_NONNULL_END
