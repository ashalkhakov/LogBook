// A form's values (ORMKit's ORMFormSession, the form's contract run) as a
// XIB's controls bind to them: each element by its name, as the control
// wants it. A date (xsd:dateTime) as an NSDate, a number (xsd:decimal) as
// an NSDecimalNumber, a flag (xsd:boolean) as an NSNumber, a reference as
// the object of the context it is the key of (a User, a DistanceUnit), the
// rest as text. Set through a binding, it is written back as the form's
// table has it, and into the object the form edits where there is one (a
// record's tab: the record kept as it is typed, as the list shows it);
// read again (-reload), every binding hears of it. A reference's choices
// are choices.<name> ("choices.driver"), objects of the context. A
// repeat's rows (a service's items) are the object's, as an array
// controller's content binds them, read by the form as it saves; where its
// rows each choose of their own (an answer's options, of its question's),
// rows of their own, each its object's values, its own choices.<name> and
// items.<name>, a set of choices an array of objects.
//
//   <binding destination="-2" name="value" keyPath="values.timestamp"/>
//   <binding destination="-2" name="selectedObject" keyPath="values.driver"/>

#import <AppKit/AppKit.h>
#import <CoreData/CoreData.h>

@class ORMFormSession;

NS_ASSUME_NONNULL_BEGIN

@interface LBFormValues : NSObject

// The session's context, saved by the block, the failure kept: ORMKit
// keeps only its sentence ("Multiple validation errors occurred.").
+ (void)session:(ORMFormSession *)session
     useContext:(NSManagedObjectContext *)context
         saving:(BOOL (^)(NSManagedObjectContext *context, NSError **failure))saving;
// What its last save's block refused (nil, none): each violation in it.
+ (nullable NSError *)saveFailureOf:(ORMFormSession *)session;

- (instancetype)initWithSession:(ORMFormSession *)session context:(NSManagedObjectContext *)context;
// The same, each value set written into the object too: its properties the
// form's elements by name.
- (instancetype)initWithSession:(ORMFormSession *)session object:(NSManagedObject *)object;
@property (nonatomic, readonly, strong, nullable) NSManagedObject *object;
@property (nonatomic, readonly, strong) ORMFormSession *session;
@property (nonatomic, readonly, strong) NSManagedObjectContext *context;

// The session's values changed (opened, saved): each element's bindings
// told.
- (void)reload;
// Called with an element's name as a control changes its value.
@property (nonatomic, copy, nullable) void (^changedHandler)(NSString *element);
// A reference's choices, as the session has them, as objects of the
// context, in order.
- (nullable NSArray<NSManagedObject *> *)choicesNamed:(NSString *)name error:(NSError **)error;
// A reference's choices as the view offers them, of the form's (those a
// procedure may take, in the order it says): given its name and the form's,
// those offered. nil: the form's, as they are.
@property (nonatomic, copy, nullable) NSArray<NSManagedObject *> *(^arrangesChoices)(NSString *name, NSArray<NSManagedObject *> *choices);
// Each reference's choices, by its name, as a pop-up's content binds them;
// a repeat's rows', under its name (choices.purchaseLines.stockItem).
@property (nonatomic, readonly, copy) NSDictionary<NSString *, id> *choices;
// Each element's values the model lists (an order's states), by its name,
// as a pop-up of them binds its content (items.orderState).
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSArray<NSString *> *> *items;
// Each element's hint (its fact type's note in the model), by its name, as
// a control's tooltip binds it (hints.timestamp); a repeat's rows', under
// its name (hints.purchaseLines.stockItem).
@property (nonatomic, readonly, copy) NSDictionary<NSString *, id> *hints;

// What a refused save said, under the controls of the view: in each label
// a XIB names "problem-" and the elements it is for ("problem-driver",
// "problem-mileageQuantity-mileageDistanceUnit"), what is said of them; the
// rest, said of no element there or of the form, returned ("Driver: …"
// by the element's label). An empty errors clears them.
- (NSArray<NSString *> *)showErrors:(NSDictionary<NSString *, NSString *> *)errors under:(NSView *)view;
// What is said under the element's control in the view now; "" for none.
+ (NSString *)problemAt:(NSString *)element under:(NSView *)view;
// What is said of the element there cleared, as its value changed.
+ (void)clearProblemAt:(NSString *)element under:(NSView *)view;

@end

// An optional element's has_<element> (a checkbox beside its picker, which
// always shows a value): whether it has one; set, today or now where it had
// none, or none.
//
// The date pickers in the view that show a day alone (no hour), in UTC: a
// model's day is its day in UTC (LBFormDays), as the form gives and takes it.
FOUNDATION_EXPORT void LBDayPickersInUTC(NSView *_Nullable view);

NS_ASSUME_NONNULL_END
