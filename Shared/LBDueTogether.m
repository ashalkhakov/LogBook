#import "LBDueTogether.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBPlanned.h"
#import "LBProcedures.h"
#import "Schedule+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"

const NSInteger LBDueWithinDays = 30;

@implementation LBDueTogether {
    NSDate *_first, *_last, *_today;
}

- (instancetype)initWithReminders:(NSArray<Reminder *> *)reminders days:(NSMapTable<Reminder *, NSDate *> *)days today:(NSDate *)today {
    if ((self = [super init])) {
        _reminders = [reminders sortedArrayUsingComparator:^NSComparisonResult(Reminder *a, Reminder *b) {
            NSComparisonResult byDay = [[days objectForKey:a] compare:[days objectForKey:b]];
            return byDay != NSOrderedSame ? byDay : [a.vehicle.lbTitle ?: @"" localizedStandardCompare:b.vehicle.lbTitle ?: @""];
        }];
        _planTask = _reminders.firstObject.schedule.planTask;
        _first = [days objectForKey:_reminders.firstObject];
        _last = [days objectForKey:_reminders.lastObject];
        _today = today;
    }
    return self;
}

- (NSArray<Asset *> *)assets {
    return [_reminders valueForKey:@"vehicle"];
}

- (NSString *)lbWork {
    return _reminders.firstObject.lbWork ?: @"";
}

- (NSString *)lbProductText {
    return _planTask.stockItem.itemName ?: @"";
}

- (NSString *)lbCountText {
    return [NSString stringWithFormat:@"%lu assets", (unsigned long)_reminders.count];
}

- (NSString *)lbDueText {
    NSString *from = [_first compare:_today] == NSOrderedAscending ? @"Overdue" : LBDayText(_first) ?: @"";
    NSString *to = [_last compare:_today] == NSOrderedAscending ? @"Overdue" : LBDayText(_last) ?: @"";
    return [from isEqualToString:to] ? from : [NSString stringWithFormat:@"%@ – %@", from, to];
}

- (Reminder *)reminderOfAsset:(Asset *)asset {
    for (Reminder *reminder in _reminders) if (reminder.vehicle == asset) return reminder;
    return nil;
}

+ (NSArray<LBDueTogether *> *)ofAssets:(NSArray<Asset *> *)assets asOf:(NSDate *)now {
    NSDate *today = LBLocalDay(now);
    NSDate *until = [today dateByAddingTimeInterval:LBDueWithinDays * 86400.0];
    NSMapTable<Reminder *, NSDate *> *days = [NSMapTable strongToStrongObjectsMapTable];
    NSMapTable<PlanTask *, NSMutableArray<Reminder *> *> *byTask = [NSMapTable strongToStrongObjectsMapTable];
    for (Schedule *schedule in [LBMaintenance schedulesOfAssets:assets]) {
        Reminder *reminder = schedule.lb_openReminder;
        if (!schedule.planTask || !schedule.task.length || !reminder || !reminder.vehicle || reminder.serviceAsRaisedFrom.lb_isOpenWorkOrder) continue;
        NSDate *day = [reminder lbDayAsOf:now estimated:NULL];
        if (!day || [day compare:until] == NSOrderedDescending) continue;
        NSMutableArray *due = [byTask objectForKey:schedule.planTask];
        if (!due) [byTask setObject:(due = [NSMutableArray array]) forKey:schedule.planTask];
        /* Two units of a product fitted in one asset: the asset once. */
        if ([[due valueForKey:@"vehicle"] containsObject:reminder.vehicle]) continue;
        [days setObject:day forKey:reminder];
        [due addObject:reminder];
    }
    NSMutableArray<LBDueTogether *> *together = [NSMutableArray array];
    for (PlanTask *task in byTask) {
        NSArray *due = [byTask objectForKey:task];
        if (due.count > 1) [together addObject:[[LBDueTogether alloc] initWithReminders:due days:days today:today]];
    }
    return [together sortedArrayUsingComparator:^NSComparisonResult(LBDueTogether *a, LBDueTogether *b) {
        NSComparisonResult byDay = [a->_first compare:b->_first];
        return byDay != NSOrderedSame ? byDay : [a.lbWork localizedStandardCompare:b.lbWork];
    }];
}

@end
