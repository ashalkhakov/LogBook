// Work of a maker's plan due on several assets at about the same time
// (docs/MAINTENANCE.md, Jobs): the open reminders of one plan task, overdue
// or falling due within LBDueWithinDays, offered as one job.

#pragma once
#import <Foundation/Foundation.h>
#import "Asset+CoreDataClass.h"
#import "PlanTask+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// 30 days.
FOUNDATION_EXPORT const NSInteger LBDueWithinDays;

@interface LBDueTogether : NSObject
// The plan task each is of; its reminders, the soonest due first, one of
// each asset.
@property (nonatomic, readonly, strong) PlanTask *planTask;
@property (nonatomic, readonly, copy) NSArray<Reminder *> *reminders;
@property (nonatomic, readonly, copy) NSArray<Asset *> *assets;
// "Oil service"; "Generator X2"; "20 assets"; "Overdue – 1/9/27".
@property (nonatomic, readonly) NSString *lbWork;
@property (nonatomic, readonly) NSString *lbProductText;
@property (nonatomic, readonly) NSString *lbCountText;
@property (nonatomic, readonly) NSString *lbDueText;
- (nullable Reminder *)reminderOfAsset:(Asset *)asset;

// Those of the assets, two assets at least, the soonest due first. A
// reminder an order not done yet was raised from already is left out.
+ (NSArray<LBDueTogether *> *)ofAssets:(NSArray<Asset *> *)assets asOf:(NSDate *)now;
@end

NS_ASSUME_NONNULL_END
