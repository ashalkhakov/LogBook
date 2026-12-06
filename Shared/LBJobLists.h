// A job as the desktop and the phone show it (docs/CSDP.md, A job): its
// state, worked out from its orders, and its orders by asset.

#pragma once
#import <Foundation/Foundation.h>
#import "Job+CoreDataClass.h"
#import "Service+CoreDataClass.h"
@class User;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const LBJobDraft;    // @"Draft": no date yet
FOUNDATION_EXPORT NSString * const LBJobPlanned;  // @"Planned": a date, an order of it not done
FOUNDATION_EXPORT NSString * const LBJobDone;     // @"Done": each of its orders done or cancelled

@interface Job (LBJobLists)
// A new job entered by the user, of the default type. Nothing saved.
+ (Job *)lb_newEnteredBy:(nullable User *)user inContext:(NSManagedObjectContext *)context;
@property (nonatomic, readonly) NSString *lbTitle;
@property (nonatomic, readonly) NSString *lbStateText;
// The day it is planned for, as the lists say a day; "" where it has none.
@property (nonatomic, readonly) NSString *lbPlannedText;
// Its orders, by their assets' names; how many there are and how many are
// done ("3 of 20 done").
@property (nonatomic, readonly) NSArray<Service *> *lbOrders;
@property (nonatomic, readonly) NSString *lbProgressText;
// Its order of the asset whose unit is tagged so (a label scanned); nil,
// none.
- (nullable Service *)lbOrderTagged:(NSString *)tag;
// The jobs not done with an order of one of the assets, the soonest
// planned first (drafts last), by title.
+ (NSArray<Job *> *)lbOpenJobsOfAssets:(NSArray *)assets;
@end

@interface Service (LBJobLists)
// Its asset's name, and where the asset is (as the picker's Area says it).
@property (nonatomic, readonly) NSString *lbAssetText;
@property (nonatomic, readonly) NSString *lbAreaText;
@end

NS_ASSUME_NONNULL_END
