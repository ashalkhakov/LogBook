// The review of what the server's one migration of a store from before
// assets made (Review.xib; docs/CSDP.md, A unit that is an asset): the
// sidebar's Review the Update, under Work, while the user is to review it
// (User.isToReviewTheMigration). Its plans: each schedule of the user's
// assets that follows its product's plan, with the product, the work, its
// intervals and the conflict the migration said (the same work at other
// intervals); Take Off the Plan makes the chosen one the asset's own
// (Schedule -lb_takeOffPlan), saved at once. Its open reminders, the
// overdue first: Show in Reminders shows the chosen one's asset at its
// Reminders tab, where it is marked done. Done Reviewing: the user no
// longer to review it, saved; the screen closed, gone from the sidebar.

#import <AppKit/AppKit.h>
#import "LBScreen.h"

@class LBMainWindowController, Schedule, Reminder;

NS_ASSUME_NONNULL_BEGIN

@interface LBReviewController : LBScreen
- (instancetype)initWithLogbook:(LBMainWindowController *)logbook;
// What its lists show, read again as it is shown and after each change.
@property (nonatomic, readonly, copy) NSArray<Schedule *> *plannedSchedules;
@property (nonatomic, readonly, copy) NSArray<Reminder *> *openReminders;
@property (nonatomic, strong) IBOutlet NSArrayController *schedules;
@property (nonatomic, strong) IBOutlet NSArrayController *reminders;
@property (nonatomic, strong) IBOutlet NSTableView *schedulesTable;
@property (nonatomic, strong) IBOutlet NSTableView *remindersTable;

- (void)readAgain;
- (IBAction)takeOffPlan:(nullable id)sender;
- (IBAction)showReminder:(nullable id)sender;
- (IBAction)doneReviewing:(nullable id)sender;
@end

NS_ASSUME_NONNULL_END
