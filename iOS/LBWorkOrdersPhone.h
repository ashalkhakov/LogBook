// Work orders on the phone (docs/MAINTENANCE.md, On the phone): what a
// mechanic or a driver does in the yard. Made, planned and done here; the
// rest of maintenance (plans, schedules, the assets' data) is the
// desktop's.
//
//   LBWorkOrdersViewController   the Work Orders tab: the work orders of
//                                the assets chosen, open, done or all; +
//                                makes one (LBNewWorkOrderViewController)
//   LBAssetFilterViewController  the assets chosen (Work Orders' and the
//                                Calendar's): a picker over the screen,
//                                searched, one ticked, several or none (all)
//   LBWorkOrderViewController    a work order: what it is, Plan… and Do the
//                                Work… as its state allows
//   LBPlanWorkOrderViewController  Plan the work: when, by whom, its type;
//                                planned, or cancelled
//   LBDoWorkOrderViewController  Do the work: when, at what reading, the
//                                tasks done; done, or cancelled
//   LBPutOffViewController       a job's order put off to another day
//   LBMaintenanceCalendarViewController  the Calendar tab: a month of the
//                                chosen assets' reminders and work orders,
//                                read only
//
// A step's fields are set on the order, saved, then submitted to its open
// task (Shared/LBWorkOrderSteps.h); offline, it waits for a sync.

#pragma once
#import <UIKit/UIKit.h>
#import "LBiOSControllers.h"

@class Service, MaintenanceType, User, Asset, LBCalendarEntry, LBFormRows;

NS_ASSUME_NONNULL_BEGIN

// One of the titles picked, in a list over the controller's navigation.
FOUNDATION_EXPORT void LBPick(UIViewController *over, NSString *title, NSArray<NSString *> *titles, NSInteger chosen, void (^picked)(NSInteger index));
// The order's page shown over the controller with Plan's form over it, in
// one go: two screens pushed one after the other, each moving, may leave
// the second out. The page.
@class LBWorkOrderViewController;
FOUNDATION_EXPORT LBWorkOrderViewController *LBShowPlanOf(Service *order, UIViewController *over, LBPhone *phone);
// A refusal's sentences; "Not saved." where it has none.
FOUNDATION_EXPORT NSArray<NSString *> *LBSentences(NSError *_Nullable error);
// A day of the model (UTC) as a date picker shows it, here; today for none.
FOUNDATION_EXPORT NSDate *LBShownDay(NSDate *_Nullable day);

@interface LBWorkOrdersViewController : UITableViewController
- (instancetype)initWithPhone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// Which are listed: 0 open, 1 done, 2 all (the segments above the list).
@property (nonatomic) NSInteger state;
@property (nonatomic, readonly, copy) NSArray<Service *> *orders;
// "Wipers smear — Golf · Planned · 12/4/26", as each row says it.
- (NSArray<NSString *> *)shownRows;
- (void)reload;
// +: New Work Order's form; Assets: the assets chosen.
- (IBAction)newWorkOrder:(nullable id)sender;
- (IBAction)chooseAssets:(nullable id)sender;
// Requests (beside +): the work asked for (LBRequestsPhone.h), shown.
- (UIViewController *)showRequests:(nullable id)sender;
// Areas (beside Assets): the user's areas and jobs (LBAreasPhone.h), shown.
- (UIViewController *)showAreas:(nullable id)sender;
// A work order on the asset, a draft, saved: its process started once the
// server has it. nil, and why.
- (nullable Service *)createWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(nullable MaintenanceType *)type
                                    problems:(NSArray<NSString *> *_Nullable *_Nullable)problems;
// The order's page shown (as a row tapped).
- (UIViewController *)showOrder:(Service *)order;
@end

// A picker, as a value help dialog is: shown over the screen, every asset
// with its kind, state and criticality, searched, each ticked or not;
// Choose sets the phone's chosenAssets to those ticked (none: all), Cancel
// leaves them.
@interface LBAssetFilterViewController : UITableViewController <UISearchResultsUpdating>
- (instancetype)initWithPhone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
// What a user does: searches, ticks (or unticks) an asset, clears them all.
- (void)searchFor:(NSString *)text;
- (void)tick:(Vehicle *)asset;
@property (nonatomic, readonly, copy) NSArray<Vehicle *> *ticked;
- (IBAction)clear:(nullable id)sender;
- (IBAction)choose:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@end

@interface LBNewWorkOrderViewController : UITableViewController <UITextFieldDelegate>
- (instancetype)initWithPhone:(LBPhone *)phone asset:(nullable Asset *)asset NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, strong, nullable) Asset *asset;
@property (nonatomic, copy) NSString *workText;
@property (nonatomic, strong, nullable) MaintenanceType *type;
// Its fields: the asset, what the work is for, its type.
@property (nonatomic, readonly) LBFormRows *formRows;
// Create: made, saved; the block given it.
@property (nonatomic, copy, nullable) void (^created)(Service *order);
- (IBAction)create:(nullable id)sender;
@end

@interface LBWorkOrderViewController : UITableViewController
- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly) Service *order;
// "Asset: Golf", "State: Planned"..., then the steps it offers ("Plan…",
// "Do the Work…").
- (NSArray<NSString *> *)shownRows;
- (UIViewController *)plan:(nullable id)sender;
- (UIViewController *)doWork:(nullable id)sender;
// Put Off…, offered where it is in a job and the user's to put off.
- (UIViewController *)putOff:(nullable id)sender;
@end

// An order of a job put off: the day; Put Off cancels it in the job and
// raises it again on its own for that day (Shared/LBWorkOrderSteps.h).
@interface LBPutOffViewController : UITableViewController
- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, copy) NSDate *day;
// The new order, or nil and why.
- (nullable Service *)putOffWithProblems:(NSArray<NSString *> *_Nullable *_Nullable)problems;
@end

@interface LBPlanWorkOrderViewController : UITableViewController
- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, copy) NSDate *plannedDay;
@property (nonatomic, strong, nullable) User *assignee;
@property (nonatomic, strong, nullable) MaintenanceType *type;
// Planned (YES) or cancelled.
@property (nonatomic) BOOL planned;
@property (nonatomic, copy) NSString *note;
// Set on the order, saved, submitted (or waiting: offline). NO, its
// fields saying why, and what they cannot.
- (BOOL)submitWithProblems:(NSArray<NSString *> *_Nullable *_Nullable)problems waiting:(nullable BOOL *)waiting;
@end

@interface LBDoWorkOrderViewController : UITableViewController <UITextFieldDelegate>
- (instancetype)initWithOrder:(Service *)order phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, copy) NSDate *doneAt;
// The asset's meter reading then, as typed ("30000"), in its meter's unit.
@property (nonatomic, copy) NSString *reading;
// The tasks done, each with what it cost (typed, "" for nothing).
@property (nonatomic, copy) NSArray<NSString *> *tasks;
@property (nonatomic, copy) NSArray<NSString *> *costs;
// Its fields: when, the reading (an asset's), the state, a note.
@property (nonatomic, readonly) LBFormRows *formRows;
// Done (YES) or cancelled.
@property (nonatomic) BOOL done;
@property (nonatomic, copy) NSString *note;
- (BOOL)submitWithProblems:(NSArray<NSString *> *_Nullable *_Nullable)problems waiting:(nullable BOOL *)waiting;
@end

@interface LBMaintenanceCalendarViewController : UITableViewController
- (instancetype)initWithPhone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// The month shown (its first day, here); the one before, after, this one.
@property (nonatomic, copy) NSDate *month;
- (IBAction)previous:(nullable id)sender;
- (IBAction)next:(nullable id)sender;
- (IBAction)today:(nullable id)sender;
@property (nonatomic, readonly, copy) NSArray<LBCalendarEntry *> *entries;
// "12/4/26 Golf: Wipers smear (Work order)", as each row says it.
- (NSArray<NSString *> *)shownRows;
- (void)reload;
@end

NS_ASSUME_NONNULL_END
