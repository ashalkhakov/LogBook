#import <Cocoa/Cocoa.h>

@class LBFormValues;

NS_ASSUME_NONNULL_BEGIN

// What a window's fields need said, at the fields, as XFormsKit's form
// view says a control's hint and alert: each field bound to a controller's
// selection (a vehicle's, or a form's values) is of a property of an
// object; that object's rules are checked (Core Data's, and the model's,
// ORMRuntime's validator "Logbook") as it is edited. A field's label says
// " *" where it must have a value (its property mandatory, or a rule broken
// that names it while it has none); a field a broken rule names, or a
// refused save's problem, has its label red and a ⚠ beside it, what is
// wrong said as its tip. A field of a form whose element has a hint (its
// fact type's note in the model) has an ⓘ beside it, the hint as its tip.
// The sheets over its views' windows are said at too, as they come.
@interface LBFieldIssues : NSObject
- (instancetype)initWithView:(NSView *)root;
// Over several views of a window (the logbook's page and the inspector).
- (instancetype)initWithViews:(NSArray<NSView *> *)roots;
- (instancetype)init NS_UNAVAILABLE;
// Checked again (soon: what changes at once, checked once): the context
// changed, a selection or a tab.
- (void)setNeedsRefresh;
// Checked again now.
- (void)refresh;
// What the last check found, by "Entity.key": the rules' sentences.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSArray<NSString *> *> *issues;
// A refused save's problems, by element, of the form's values (the
// session's errors), said at their fields with the rules they break, each
// until its field's value changes; returned, those of no field shown
// ("Driver: …", by the element's label), for the caller to say otherwise.
// An empty problems clears them.
- (NSArray<NSString *> *)showProblems:(NSDictionary<NSString *, NSString *> *)problems of:(LBFormValues *)values;
// The label a field is said by (nil: none found), its ⚠ (nil: none) and
// its ⓘ (nil: none).
- (nullable NSTextField *)labelOf:(NSView *)field;
- (nullable NSView *)badgeOf:(NSView *)field;
- (nullable NSView *)hintBadgeOf:(NSView *)field;
@end

NS_ASSUME_NONNULL_END
