// The maintenance pages' lists, as a CMMS shows them (docs/MAINTENANCE.md,
// The maintenance pages): the assets, the work orders, the preventive
// maintenance (each schedule in force), of the assets chosen, as the
// model's queries (Assets, WorkOrders, PreventiveMaintenance; the flow
// Maintenance's lists) have them; and a new work order. The desktop's Maintenance screen and the phone's tabs list
// them alike.

#pragma once
#import <Foundation/Foundation.h>
#import "Asset+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"

@class MaintenanceType, User, FunctionalLocation;

NS_ASSUME_NONNULL_BEGIN

// Which work orders a list shows: those not done yet (Draft, Planned, and
// on till Done), those done (Done, Closed), or all but the cancelled.
typedef NS_ENUM(NSInteger, LBWorkOrderFilter) {
    LBWorkOrdersOpen = 0,
    LBWorkOrdersDone = 1,
    LBWorkOrdersAll = 2,
};

@interface Service (LBWorkOrder)
// Whether it is a work order not done yet: not Done, Closed or Cancelled
// (a service entered after the fact is Done).
@property (nonatomic, readonly) BOOL lb_isOpenWorkOrder;
// Whether it is Done, Closed or Cancelled.
@property (nonatomic, readonly) BOOL lb_isFinishedWorkOrder;
// As a list says it: what (its title, else its items' tasks, else
// "Service"); its state ("Done" where none is said); its type; the day it
// is planned for; whom it is assigned to; its asset, or the place it is at
// (its path, "Leipzig yard / Generator room").
@property (nonatomic, readonly) NSString *lbOrderTitle;
@property (nonatomic, readonly) NSString *lbStateText;
@property (nonatomic, readonly) NSString *lbTypeText;
@property (nonatomic, readonly) NSString *lbPlannedText;
@property (nonatomic, readonly) NSString *lbAssigneeText;
@property (nonatomic, readonly) NSString *lbAssetText;
@end

@interface Schedule (LBMaintenanceRow)
// Its asset, as a list says it.
@property (nonatomic, readonly) NSString *lbAssetText;
// The maker's plan it follows ("River 2 Pro's plan"), else "Own".
@property (nonatomic, readonly) NSString *lbPlanText;
@end

@interface Asset (LBMaintenanceRow)
// As the assets' list says them: its kind or class; its state; how
// critical it is; its meter's latest reading ("148,500 km"); the open
// reminder due first ("Oil change, due 3/1/27"); its open work orders.
@property (nonatomic, readonly) NSString *lbKindText;
@property (nonatomic, readonly) NSString *lbStateText;
@property (nonatomic, readonly) NSString *lbCriticalityText;
@property (nonatomic, readonly) NSString *lbReadingText;
@property (nonatomic, readonly) NSString *lbNextDueText;
@property (nonatomic, readonly) NSUInteger lbOpenWorkOrderCount;
@end

@interface LBMaintenance : NSObject
// The assets' saved work orders the filter lets through (of the model's
// query WorkOrders; not one New Work Order is still making): the open ones by the day they are planned for (none planned
// last), then the latest first.
+ (NSArray<Service *> *)workOrdersOfAssets:(NSArray<Asset *> *)assets filter:(LBWorkOrderFilter)filter;
// The saved work orders at the places (the model's query PlaceWork; nil:
// at any place) the filter lets through, in the same order.
+ (NSArray<Service *> *)workOrdersAtPlaces:(nullable NSArray<FunctionalLocation *> *)places inContext:(NSManagedObjectContext *)context
                                    filter:(LBWorkOrderFilter)filter;
// The work orders of both, in the same order.
+ (NSArray<Service *> *)sortedWorkOrders:(NSArray<Service *> *)orders;
// The assets' saved schedules in force (the model's query PreventiveMaintenance:
// not ended, not carried on by another): by when they are next due, the
// soonest first, then by asset and work.
+ (NSArray<Schedule *> *)schedulesOfAssets:(NSArray<Asset *> *)assets;
// A new work order on the asset, entered by the user now: a service, a
// draft (its process started once the server has it: Plan the work, Do
// the work), of what it is for and its type; in the asset's owner's
// currency. Inserted, not saved; nil, and why, where it cannot be.
+ (nullable Service *)newWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(nullable MaintenanceType *)type
                                       by:(User *)user error:(NSError **)error;
// The same at a place (docs/CSDP.md, Work at a place): in the user's
// currency.
+ (nullable Service *)newWorkOrderAtPlace:(FunctionalLocation *)place title:(NSString *)title type:(nullable MaintenanceType *)type
                                       by:(User *)user error:(NSError **)error;
// The maintenance types (EN 13306), by name; the one a new work order is
// of unless it says otherwise: corrective, deferred.
+ (NSArray<MaintenanceType *> *)typesInContext:(NSManagedObjectContext *)context;
+ (nullable MaintenanceType *)defaultTypeInContext:(NSManagedObjectContext *)context;
@end

NS_ASSUME_NONNULL_END
