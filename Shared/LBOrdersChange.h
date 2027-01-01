// Several work orders changed as one (docs/MAINTENANCE.md, Several work
// orders at once): given a day, a person, or both. What the sheet Change
// Work Orders shows and sets; Core Data only.

#pragma once
#import <CoreData/CoreData.h>
#import "Service+CoreDataClass.h"
#import "User+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

@interface LBOrdersChange : NSObject

- (instancetype)initWithOrders:(NSArray<Service *> *)orders by:(nullable User *)user;

// Why the user can't change (or cancel) the orders; nil: they can. Done
// with, or another's.
+ (nullable NSString *)problemWithOrders:(NSArray<Service *> *)orders by:(nullable User *)user;

@property (nonatomic, readonly, copy) NSArray<Service *> *orders;
// What is changed, and to what: the day (theirs where they share one, else
// none), the person (nil: nobody).
@property (nonatomic) BOOL changesDate;
@property (nonatomic, strong, nullable) NSDate *date;
@property (nonatomic) BOOL changesAssignee;
@property (nonatomic, strong, nullable) User *assignee;
// Who any one of the orders could be assigned to, all of them.
@property (nonatomic, readonly, copy) NSArray<User *> *assignees;

// Why it can't be applied; nil: it can.
@property (nonatomic, readonly, copy, nullable) NSString *problem;
@property (nonatomic, readonly) BOOL canApply;
// The problem, else what it comes to: "3 work orders: planned for …".
@property (nonatomic, readonly, copy) NSString *summary;

// Applied, not saved: a draft given a day is planned by it. Those it
// planned, whose planning is to be submitted (LBWorkOrderSteps).
- (NSArray<Service *> *)apply;

@end

NS_ASSUME_NONNULL_END
