#import "LBReviewController.h"
#import "LBMainWindowController.h"
#import "LBRemindersController.h"
#import "LBWorkspace.h"
#import "LBStore.h"
#import "LBDisplay.h"
#import "LBStockDisplay.h"
#import "LBProcedures.h"
#import "LogbookValidation.h"
#import "Schedule+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "PlanTask+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"

@implementation LBReviewController {
    LBMainWindowController *_logbook;
}

- (instancetype)initWithLogbook:(LBMainWindowController *)logbook {
    if ((self = [super initWithNibName:@"Review" bundle:[NSBundle bundleForClass:[LBReviewController class]]])) _logbook = logbook;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Review the Update";
}

- (void)screenDidShow {
    [super screenDidShow];
    [self readAgain];
}

/* Of the user's assets, as the logbook has them. */
- (NSArray *)fetch:(NSString *)entity where:(NSPredicate *)predicate {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:entity];
    fetch.predicate = predicate;
    return [_logbook.context executeFetchRequest:fetch error:NULL] ?: @[];
}

- (void)readAgain {
    User *user = _logbook.store.user;
    if (!user) return;
    NSArray *planned = [self fetch:NSStringFromClass([Schedule class])
                             where:[NSPredicate predicateWithFormat:@"planTask != nil AND endedOn == nil AND vehicle.owner == %@", user]];
    /* By product, work, intervals, then asset: a plan's followers together. */
    planned = [planned sortedArrayUsingComparator:^NSComparisonResult(Schedule *a, Schedule *b) {
        for (NSArray *keys in @[ @[ a.planTask.stockItem.lbTitle ?: @"", b.planTask.stockItem.lbTitle ?: @"" ], @[ a.lbWork, b.lbWork ],
                                 @[ a.lbEvery, b.lbEvery ], @[ a.vehicle.vehicleName ?: @"", b.vehicle.vehicleName ?: @"" ] ]) {
            NSComparisonResult order = [keys[0] localizedStandardCompare:keys[1]];
            if (order != NSOrderedSame) return order;
        }
        return NSOrderedSame;
    }];
    [self willChangeValueForKey:@"plannedSchedules"];
    _plannedSchedules = [planned copy];
    [self didChangeValueForKey:@"plannedSchedules"];

    NSArray *open = [self fetch:NSStringFromClass([Reminder class])
                          where:[NSPredicate predicateWithFormat:@"doneAt == nil AND cancelDate == nil AND vehicle.owner == %@", user]];
    NSMutableSet *overdue = [NSMutableSet set];
    NSError *error = nil;
    for (ORMQueryResult *result in @[ [LogbookQueries overdueRemindersInContext:_logbook.context error:&error] ?: [NSNull null],
                                      [LogbookQueries overdueByMileageInContext:_logbook.context error:&error] ?: [NSNull null] ]) {
        if ((id)result == [NSNull null]) continue;
        for (id object in result.objects) {
            if ([object isKindOfClass:[Reminder class]] && ((Reminder *)object).id) [overdue addObject:((Reminder *)object).id];
        }
    }
    /* The overdue first, then by asset and when they are due. */
    open = [open sortedArrayUsingComparator:^NSComparisonResult(Reminder *a, Reminder *b) {
        BOOL lateA = a.id && [overdue containsObject:a.id], lateB = b.id && [overdue containsObject:b.id];
        if (lateA != lateB) return lateA ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult order = [a.vehicle.vehicleName ?: @"" localizedStandardCompare:b.vehicle.vehicleName ?: @""];
        if (order != NSOrderedSame) return order;
        return [a.dueDate ?: [NSDate distantFuture] compare:b.dueDate ?: [NSDate distantFuture]];
    }];
    [Reminder lbSetOverdue:overdue shown:open];
    [self willChangeValueForKey:@"openReminders"];
    _openReminders = [open copy];
    [self didChangeValueForKey:@"openReminders"];
}

- (IBAction)takeOffPlan:(id)sender {
    Schedule *schedule = _schedules.selectedObjects.firstObject;
    if (!schedule) return;
    [schedule lb_takeOffPlan];
    if (![_logbook saveChanges]) [_logbook revertLogbook];
    [self readAgain];
}

- (IBAction)showReminder:(id)sender {
    Reminder *reminder = _reminders.selectedObjects.firstObject;
    Asset *asset = reminder.vehicle;
    if (!asset || ![_logbook.vehicles.arrangedObjects containsObject:asset]) return;
    _logbook.vehicles.selectedObjects = @[ asset ];
    if (![_logbook.workspace showLogbook]) return;
    [_logbook showRemindersTab];
    NSArrayController *listed = _logbook.remindersController.reminders;
    if ([listed.arrangedObjects containsObject:reminder]) listed.selectedObjects = @[ reminder ];
}

- (IBAction)doneReviewing:(id)sender {
    User *user = _logbook.store.user;
    if (!user) return;
    user.isToReviewTheMigration = NO;
    if (![_logbook saveChanges]) {
        [_logbook revertLogbook];
        return;
    }
    LBWorkspace *workspace = _logbook.workspace;
    [self close];
    [workspace reloadSidebar];
}

@end
