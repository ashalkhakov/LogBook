#import <UIKit/UIKit.h>
#import <CoreData/CoreData.h>

NS_ASSUME_NONNULL_BEGIN

// A form's fields as the rows of a table section, as XFormsKit's XFFormRows
// lays a form out on iOS: each field's row, then a note row under it with
// its hint (its element's in the form: the model's note on its fact type),
// replaced by what it breaks, in red, while it is invalid. A field's title
// has a grey ✱ before it where it must have a value (the desktop's badge),
// and is red while it is invalid.
// The phone's one way of saying a field's hint and its problems.
@interface LBFormRows : NSObject
// The fields of the form named (nil: none, and no hints).
- (instancetype)initWithForm:(nullable NSString *)formName;
// A field, by the element it fills in ("serviceItems.task" for a
// repeat's), as titled.
- (void)addField:(NSString *)element title:(NSString *)title;
@property (nonatomic, readonly) NSArray<NSString *> *elements;
// The object the fields fill in, where there is one: a ✱ where it must
// have a value (LBRuleIssues); with none, where the form requires one.
@property (nonatomic, strong, nullable) NSManagedObject *object;
// The object the form saves, where it is not that object: a refused
// save's errors of another object are not said at the fields.
@property (nonatomic, strong, nullable) NSManagedObject *saving;

// The section's rows: each field's, then its note's where it has one.
@property (nonatomic, readonly) NSInteger count;
// The field a row is of, by index; note: whether the row is its note.
- (NSUInteger)fieldAt:(NSInteger)row note:(nullable BOOL *)note;
- (NSInteger)rowOfField:(NSUInteger)index;
- (nullable NSString *)hintOf:(NSUInteger)index;
// Whether the field must have a value (the model's mandatory role).
- (BOOL)isRequired:(NSUInteger)index;
- (NSArray<NSString *> *)issuesOf:(NSUInteger)index;
// What the note under the field says: its issues, else its hint.
- (nullable NSString *)noteOf:(NSUInteger)index;

// What the fields break now, by element. In the table shown, the notes
// are put in, taken out or said again where they changed, no field's row
// reloaded (one being typed into keeps its keyboard), and the titles
// shown are said again.
- (void)showIssues:(NSDictionary<NSString *, NSArray<NSString *> *> *)issues in:(nullable UITableView *)table
           section:(NSInteger)section;
// A refused save: what its errors say of the fields shown at them, as
// -showIssues:; the sentences of the rest returned, for an alert.
- (NSArray<NSString *> *)showRefusal:(nullable NSError *)error in:(nullable UITableView *)table section:(NSInteger)section;

// The note row's cell, and a field row's title styled.
- (UITableViewCell *)noteCellAt:(NSInteger)row;
- (void)styleTitleOf:(UITableViewCell *)cell field:(NSUInteger)index;
@end

// A number as typed, in the user's locale or with a point; nil for none,
// or not a number.
FOUNDATION_EXPORT NSDecimalNumber *_Nullable LBNumberOf(NSString *_Nullable text);

// The cells of the phone's tables and forms, each made anew.
// A title and, at its right, a value.
FOUNDATION_EXPORT UITableViewCell *LBValueCell(NSString *title, NSString *_Nullable value);
// The cell made one that opens a screen or a choice: a chevron, and
// highlighted as tapped.
FOUNDATION_EXPORT UITableViewCell *LBOpeningCell(UITableViewCell *cell);
// A row that does something when tapped, in the tint; grey and inert
// while it may not.
FOUNDATION_EXPORT UITableViewCell *LBActionCell(NSString *title, BOOL enabled);
// A date picker, compact, at the title's right: its target's action sent
// as it is changed.
FOUNDATION_EXPORT UITableViewCell *LBDateCell(NSString *title, NSDate *_Nullable date, UIDatePickerMode mode, id target, SEL action);
// A text field at the title's right (filling the row, with no title): its
// delegate's -fieldChanged: sent as it is typed into.
FOUNDATION_EXPORT UITableViewCell *LBFieldCell(NSString *title, NSString *_Nullable text, NSString *_Nullable placeholder,
                                               UIKeyboardType keyboard, NSInteger tag, id<UITextFieldDelegate> delegate);

NS_ASSUME_NONNULL_END
