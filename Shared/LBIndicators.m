#import "LBIndicators.h"
#import "LBProcedures.h"
#import "Asset+CoreDataClass.h"
#import "Category+CoreDataClass.h"
#import "Downtime+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "Failure+CoreDataClass.h"
#import "Labour+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"

@interface LBIndicators ()
@property (nonatomic) double keptHours, downHours, failureDownHours, backlogHours;
@property (nonatomic) NSUInteger failures, backlog, remindersDue, remindersOnTime;
@property (nonatomic, strong) NSDecimalNumber *allCost, *preventiveCost;
@property (nonatomic) double labourHours, preventiveLabourHours;
@property (nonatomic, copy) NSString *currency;
@property (nonatomic) BOOL severalCurrencies;
@property (nonatomic, strong) NSDecimalNumber *usage;
@property (nonatomic, copy) NSString *usageUnit;
@property (nonatomic) BOOL severalUnits;
@end

/* A period's moments: from's day's start, to's day's end, in this
   machine's calendar; nil where open. */
static NSDate *LBPeriodStart(NSDate *from) {
    return from ? [[NSCalendar currentCalendar] startOfDayForDate:from] : nil;
}

static NSDate *LBPeriodEnd(NSDate *to) {
    if (!to) return nil;
    NSCalendar *calendar = [NSCalendar currentCalendar];
    return [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[calendar startOfDayForDate:to] options:0];
}

/* A local moment's day as the model has days: midnight UTC of it. */
static NSDate *LBModelDay(NSDate *moment) {
    NSDateComponents *day = [[NSCalendar currentCalendar] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                            fromDate:moment];
    NSCalendar *utc = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    return [utc dateFromComponents:day];
}

static NSDate *LBLater(NSDate *a, NSDate *b) {
    if (!a) return b;
    if (!b) return a;
    return [a compare:b] == NSOrderedDescending ? a : b;
}

static NSDate *LBEarlier(NSDate *a, NSDate *b) {
    if (!a) return b;
    if (!b) return a;
    return [a compare:b] == NSOrderedAscending ? a : b;
}

/* The hours [a, b) overlaps [start, end). */
static double LBOverlapHours(NSDate *a, NSDate *b, NSDate *start, NSDate *end) {
    NSDate *from = LBLater(a, start), *until = LBEarlier(b, end);
    double seconds = [until timeIntervalSinceDate:from];
    return seconds > 0 ? seconds / 3600 : 0;
}

static BOOL LBWithin(NSDate *moment, NSDate *start, NSDate *end) {
    return moment && (!start || [moment compare:start] != NSOrderedAscending) && (!end || [moment compare:end] == NSOrderedAscending);
}

static BOOL LBIsDone(Service *service) {
    return [service.workState isEqualToString:LBWorkDone] || [service.workState isEqualToString:LBWorkClosed];
}

static double LBLabourHours(Service *service) {
    double hours = 0;
    for (Labour *labour in service.labours) {
        if (!labour.isDeleted) hours += labour.workTime.doubleValue;
    }
    return hours;
}

/* The latest reading in the meter's unit at or before a moment (nil: the
   latest of all); the earliest after it where there is none. */
static NSDecimalNumber *LBReadingAt(Asset *asset, NSDate *moment, BOOL orAfter) {
    Event *before = nil, *after = nil;
    for (Record *record in asset.records) {
        if (record.isDeleted || ![record isKindOfClass:[Event class]]) continue;
        Event *event = (Event *)record;
        if (!event.mileageQuantity || !event.timestamp || (asset.meterUnit && event.mileageDistanceUnit != asset.meterUnit)) continue;
        if (!moment || [event.timestamp compare:moment] != NSOrderedDescending) {
            if (!before || [event.timestamp compare:before.timestamp] == NSOrderedDescending) before = event;
        } else if (!after || [event.timestamp compare:after.timestamp] == NSOrderedAscending) {
            after = event;
        }
    }
    if (before) return before.mileageQuantity;
    return orAfter ? after.mileageQuantity : nil;
}

@implementation LBIndicators

- (instancetype)init {
    if ((self = [super init])) {
        _allCost = [NSDecimalNumber zero];
        _preventiveCost = [NSDecimalNumber zero];
    }
    return self;
}

- (void)addCost:(NSDecimalNumber *)amount currency:(NSString *)currency preventive:(BOOL)preventive {
    if (!amount) return;
    if (_currency && currency && ![_currency isEqualToString:currency]) _severalCurrencies = YES;
    if (!_currency) _currency = [currency copy];
    _allCost = [_allCost decimalNumberByAdding:amount];
    if (preventive) _preventiveCost = [_preventiveCost decimalNumberByAdding:amount];
}

/* The services and failures of one asset (it, or one fitted in it). */
- (void)addWorkOf:(Asset *)asset start:(NSDate *)start end:(NSDate *)end {
    for (Record *record in asset.records) {
        if (record.isDeleted) continue;
        if ([record isKindOfClass:[Failure class]]) {
            if (LBWithin(((Failure *)record).timestamp, start, end)) _failures++;
        } else if ([record isKindOfClass:[Service class]]) {
            Service *service = (Service *)record;
            if (!LBIsDone(service) || !LBWithin(service.timestamp, start, end)) continue;
            BOOL preventive = [service.maintenanceType.name hasPrefix:@"Preventive"];
            [self addCost:service.totalAmount currency:service.totalCurrency ?: service.currency preventive:preventive];
            double hours = LBLabourHours(service);
            _labourHours += hours;
            if (preventive) _preventiveLabourHours += hours;
        }
    }
}

+ (instancetype)indicatorsOfAsset:(Asset *)asset from:(NSDate *)from to:(NSDate *)to {
    LBIndicators *indicators = [[self alloc] init];
    NSDate *now = [NSDate date];
    NSDate *start = LBPeriodStart(from), *end = LBPeriodEnd(to);
    /* Kept: from its acquisition (the day's start, here) until disposed of. */
    NSDate *acquired = asset.purchaseDate ? [[NSCalendar currentCalendar] startOfDayForDate:asset.purchaseDate] : nil;
    NSDate *keptFrom = LBLater(start, acquired);
    NSDate *keptUntil = LBEarlier(LBEarlier(end, now), asset.disposalDate);
    if (keptFrom && keptUntil) indicators.keptHours = MAX(0, [keptUntil timeIntervalSinceDate:keptFrom] / 3600);

    NSDate *dueFrom = start ? LBModelDay(start) : nil, *dueUntil = end ? LBModelDay(end) : nil;
    for (Record *record in asset.records) {
        if (record.isDeleted) continue;
        if ([record isKindOfClass:[Downtime class]]) {
            Downtime *down = (Downtime *)record;
            if (!down.timestamp || !keptFrom || !keptUntil) continue;
            double hours = LBOverlapHours(down.timestamp, down.endedAt ?: now, keptFrom, keptUntil);
            indicators.downHours += hours;
            if (down.failure) indicators.failureDownHours += hours;
        } else if ([record isKindOfClass:[Service class]]) {
            Service *order = (Service *)record;
            /* Open at the period's end: there by then, not done nor cancelled. */
            if (LBIsDone(order) || [order.workState isEqualToString:LBWorkCancelled]) continue;
            if (end && order.timestamp && [order.timestamp compare:end] != NSOrderedAscending) continue;
            indicators.backlog++;
            indicators.backlogHours += LBLabourHours(order);
        } else if ([record isKindOfClass:[Reminder class]]) {
            Reminder *reminder = (Reminder *)record;
            if (!reminder.dueDate || !LBWithin(reminder.dueDate, dueFrom, dueUntil)) continue;
            indicators.remindersDue++;
            BOOL byDate = reminder.doneAt && [LBOwnerDay(asset, reminder.doneAt) compare:reminder.dueDate] != NSOrderedDescending;
            BOOL byUsage = !reminder.dueMileageQuantity
                           || (reminder.doneMileageQuantity && [reminder.doneMileageQuantity compare:reminder.dueMileageQuantity] != NSOrderedDescending);
            if (byDate && byUsage) indicators.remindersOnTime++;
        }
    }
    [indicators addWorkOf:asset start:start end:end];
    for (Asset *component in asset.components) {
        if (!component.isDeleted) [indicators addWorkOf:component start:start end:end];
    }
    if (!asset.hasNoMeter) {
        NSDecimalNumber *first = start ? LBReadingAt(asset, start, YES) : (asset.purchaseMileageQuantity ?: LBReadingAt(asset, [NSDate distantPast], YES));
        NSDecimalNumber *last = LBReadingAt(asset, end, NO);
        if (first && last) {
            indicators.usage = [last decimalNumberBySubtracting:first];
            indicators.usageUnit = asset.meterUnit.code;
        }
    }
    return indicators;
}

+ (instancetype)sumOf:(NSArray<LBIndicators *> *)all {
    LBIndicators *sum = [[self alloc] init];
    for (LBIndicators *each in all) {
        sum.keptHours += each.keptHours;
        sum.downHours += each.downHours;
        sum.failureDownHours += each.failureDownHours;
        sum.failures += each.failures;
        sum.backlog += each.backlog;
        sum.backlogHours += each.backlogHours;
        sum.remindersDue += each.remindersDue;
        sum.remindersOnTime += each.remindersOnTime;
        sum.labourHours += each.labourHours;
        sum.preventiveLabourHours += each.preventiveLabourHours;
        if (each.severalCurrencies) sum.severalCurrencies = YES;
        if (each.currency) {
            [sum addCost:each.allCost currency:each.currency preventive:NO];
            sum.preventiveCost = [sum.preventiveCost decimalNumberByAdding:each.preventiveCost];
        }
        if (each.usage) {
            if (sum.usageUnit && each.usageUnit && ![sum.usageUnit isEqualToString:each.usageUnit]) sum.severalUnits = YES;
            if (!sum.usageUnit) sum.usageUnit = each.usageUnit;
            sum.usage = sum.usage ? [sum.usage decimalNumberByAdding:each.usage] : each.usage;
        }
    }
    return sum;
}

- (double)upHours {
    return MAX(0, _keptHours - _downHours);
}

static NSNumber *LBRatio(double over, double under) {
    return under > 0 ? @(over / under) : nil;
}

- (NSNumber *)mtbfHours {
    return LBRatio(self.upHours, _failures);
}

- (NSNumber *)mttrHours {
    return LBRatio(_failureDownHours, _failures);
}

- (NSNumber *)availability {
    return LBRatio(self.upHours, self.upHours + _downHours);
}

- (NSDecimalNumber *)maintenanceCost {
    return _currency && !_severalCurrencies ? _allCost : nil;
}

- (NSString *)currency {
    return _severalCurrencies ? nil : _currency;
}

- (NSNumber *)preventiveCostShare {
    return self.maintenanceCost ? LBRatio(_preventiveCost.doubleValue, _allCost.doubleValue) : nil;
}

- (NSNumber *)preventiveLabourShare {
    return LBRatio(_preventiveLabourHours, _labourHours);
}

- (NSDecimalNumber *)usage {
    return _severalUnits ? nil : _usage;
}

- (NSString *)usageUnit {
    return _severalUnits ? nil : _usageUnit;
}

- (NSNumber *)costPerUsage {
    return self.maintenanceCost && self.usage ? LBRatio(self.maintenanceCost.doubleValue, self.usage.doubleValue) : nil;
}

- (NSNumber *)scheduleCompliance {
    return LBRatio(_remindersOnTime, _remindersDue);
}

- (NSDictionary *)row {
    NSMutableDictionary *row = [NSMutableDictionary dictionary];
    row[@"Failures"] = @(_failures);
    row[@"DowntimeHours"] = @(_downHours);
    row[@"UptimeHours"] = @(self.upHours);
    row[@"MTBF"] = self.mtbfHours;
    row[@"MTTR"] = self.mttrHours;
    row[@"Availability"] = self.availability;
    row[@"PreventiveCost"] = self.preventiveCostShare;
    row[@"PreventiveLabour"] = self.preventiveLabourShare;
    row[@"Cost"] = self.maintenanceCost;
    row[@"Currency"] = self.currency;
    row[@"Usage"] = self.usage;
    row[@"UsageUnit"] = self.usageUnit;
    row[@"CostPerUsage"] = self.costPerUsage;
    row[@"Backlog"] = @(_backlog);
    row[@"BacklogHours"] = @(_backlogHours);
    row[@"Compliance"] = self.scheduleCompliance;
    return row;
}

@end

NSArray *LBFailuresByMode(NSArray<Asset *> *assets, NSDate *from, NSDate *to) {
    NSDate *start = LBPeriodStart(from), *end = LBPeriodEnd(to), *now = [NSDate date];
    NSMutableDictionary<NSArray *, NSMutableDictionary *> *groups = [NSMutableDictionary dictionary];
    for (Asset *asset in assets) {
        for (Record *record in asset.records) {
            if (record.isDeleted || ![record isKindOfClass:[Failure class]]) continue;
            Failure *failure = (Failure *)record;
            if (!LBWithin(failure.timestamp, start, end)) continue;
            NSString *item = failure.failedUnit.stockItem.category.categoryName ?: @"";
            NSArray *key = @[ failure.failureMode ?: @"", item ];
            NSMutableDictionary *group = groups[key];
            if (!group) {
                group = [@{ @"Mode": key[0], @"Item": item, @"Failures": @0, @"DowntimeHours": @0.0 } mutableCopy];
                groups[key] = group;
            }
            group[@"Failures"] = @([group[@"Failures"] unsignedIntegerValue] + 1);
            double hours = 0;
            for (Downtime *down in failure.downtimes) {
                if (!down.isDeleted && down.timestamp) hours += LBOverlapHours(down.timestamp, down.endedAt ?: now, start, end);
            }
            group[@"DowntimeHours"] = @([group[@"DowntimeHours"] doubleValue] + hours);
        }
    }
    NSMutableArray *rows = [NSMutableArray array];
    for (NSMutableDictionary *group in groups.allValues) {
        group[@"MTTR"] = @([group[@"DowntimeHours"] doubleValue] / [group[@"Failures"] doubleValue]);
        [rows addObject:group];
    }
    [rows sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"Failures" ascending:NO],
                                  [NSSortDescriptor sortDescriptorWithKey:@"Mode" ascending:YES],
                                  [NSSortDescriptor sortDescriptorWithKey:@"Item" ascending:YES] ]];
    return rows;
}
