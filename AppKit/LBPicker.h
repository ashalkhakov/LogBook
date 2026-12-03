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
// What its columns say, in order (four at most).
@property (nonatomic, readonly, copy) NSString *column0;
@property (nonatomic, readonly, copy) NSString *column1;
@property (nonatomic, readonly, copy) NSString *column2;
@property (nonatomic, readonly, copy) NSString *column3;
// Ticked.
@property (nonatomic) BOOL chosen;
@end

@interface LBPicker : NSObject <NSTableViewDelegate>

// The rows, the columns' titles (one to four), the objects ticked at
// first; several may be chosen, or only one.
- (instancetype)initWithTitle:(NSString *)title columns:(NSArray<NSString *> *)titles rows:(NSArray<LBPickerRow *> *)rows
                       chosen:(NSArray *)chosen several:(BOOL)several;

@property (nonatomic, strong) IBOutlet NSWindow *panel;
@property (nonatomic, strong) IBOutlet NSTableView *table;
@property (nonatomic, strong) IBOutlet NSArrayController *list;
@property (nonatomic, strong) IBOutlet NSSearchField *searchField;
@property (nonatomic, readonly, copy) NSString *title;
// "3 selected", as the bar under the list says it.
@property (nonatomic, readonly, copy) NSString *countText;
@property (nonatomic, readonly, copy) NSArray<LBPickerRow *> *rows;

// Shown as a sheet over the window; done, the objects ticked (in the rows'
// order), or nil for Cancel.
- (void)beginSheetForWindow:(NSWindow *)window completion:(void (^)(NSArray *_Nullable chosen))completion;
// The rows narrowed to those whose columns have the text.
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
