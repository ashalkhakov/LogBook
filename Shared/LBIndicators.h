// Maintenance indicators (EN 15341; docs/CSDP.md, Indicators 30-37), of
// an asset over a period, from what was recorded of it: worked out from
// its records, not stored. A period runs from a day's start to another
// day's end, in this machine's calendar; an open end is the asset's
// acquisition, or now. An asset counts only the time it was kept: from
// its acquisition until it was disposed of.
//
// - Downtime: the hours its downtimes overlap the period (one not ended
//   runs until now); after failures, those for a failure.
// - Uptime: the hours it was kept in the period, less its downtime.
// - Failures: those in the period that concern it (Record concerns
//   Asset): of it, and of the assets fitted in it at the failure.
// - MTBF: uptime / failures; MTTR: downtime after failures / failures.
// - Availability: uptime / (uptime + downtime).
// - Preventive share: of the services done in the period that concern
//   it (of it, and of what was fitted in it then), the preventive ones'
//   cost over all their cost
//   (in one currency only: none where they are in several), and their
//   labour hours over all labour hours.
// - Maintenance cost per usage: the services' cost / the usage, the
//   meter's difference over the period, in the asset's meter unit.
// - Backlog: its work orders neither done nor cancelled at the period's
//   end (any not entered after it), their count and their labour hours.
// - Schedule compliance: of the reminders due in the period (by date),
//   those done by their date, and by their usage when they had one, over
//   all of them; one cancelled was not done.
//
// The same summed over the assets of a class (LBIndicatorsByClass), and
// the failures by mode and maintainable item (a stock item's category).

#pragma once
#import <Foundation/Foundation.h>

@class Asset;

NS_ASSUME_NONNULL_BEGIN

@interface LBIndicators : NSObject

// An asset's over from..to (days; either nil: open).
+ (instancetype)indicatorsOfAsset:(Asset *)asset from:(nullable NSDate *)from to:(nullable NSDate *)to;
// Several summed (a class's): ratios of the sums.
+ (instancetype)sumOf:(NSArray<LBIndicators *> *)indicators;

@property (nonatomic, readonly) double keptHours;
@property (nonatomic, readonly) double downHours;
@property (nonatomic, readonly) double failureDownHours;
@property (nonatomic, readonly) NSUInteger failures;
@property (nonatomic, readonly) double upHours;
// nil where there is nothing to divide by.
@property (nonatomic, readonly, nullable) NSNumber *mtbfHours;
@property (nonatomic, readonly, nullable) NSNumber *mttrHours;
@property (nonatomic, readonly, nullable) NSNumber *availability;
@property (nonatomic, readonly, nullable) NSNumber *preventiveCostShare;
@property (nonatomic, readonly, nullable) NSNumber *preventiveLabourShare;
// The services' cost, in their one currency (nil: none, or several).
@property (nonatomic, readonly, nullable) NSDecimalNumber *maintenanceCost;
@property (nonatomic, readonly, nullable) NSString *currency;
@property (nonatomic, readonly, nullable) NSDecimalNumber *usage;
@property (nonatomic, readonly, nullable) NSString *usageUnit;
@property (nonatomic, readonly, nullable) NSNumber *costPerUsage;
@property (nonatomic, readonly) NSUInteger backlog;
@property (nonatomic, readonly) double backlogHours;
@property (nonatomic, readonly) NSUInteger remindersDue;
@property (nonatomic, readonly) NSUInteger remindersOnTime;
@property (nonatomic, readonly, nullable) NSNumber *scheduleCompliance;

// As a report's row reads it: Failures, DowntimeHours, UptimeHours,
// MTBF, MTTR, Availability, PreventiveCost, PreventiveLabour (each a
// share, 0..1), Cost, Currency, Usage, UsageUnit, CostPerUsage, Backlog,
// BacklogHours, Compliance; those of no value left out.
- (NSDictionary<NSString *, id> *)row;

@end

// The failures of the assets from..to, by mode and by maintainable item
// (the failed unit's stock item's category, or none): Mode, Item,
// Failures, DowntimeHours (after them), MTTR; the most first.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *LBFailuresByMode(NSArray<Asset *> *assets, NSDate *_Nullable from,
                                                                           NSDate *_Nullable to);

NS_ASSUME_NONNULL_END
