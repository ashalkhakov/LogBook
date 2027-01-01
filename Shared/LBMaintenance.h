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

@class MaintenanceType, User, FunctionalLocation, ServiceItem;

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
// A new draft work order on the asset, entered by the user: in the
// asset's owner's currency (else the user's), of the default type.
// Inserted, not saved: its title and the rest are its form's.
+ (Service *)lb_newDraftOfAsset:(Asset *)asset by:(nullable User *)user;
// The same at a place (docs/CSDP.md, Work at a place), in the user's
// currency.
+ (Service *)lb_newDraftAtPlace:(FunctionalLocation *)place by:(nullable User *)user;
// What a draft gives the form that raises it: its asset or place, its
// state, who entered it, its currency.
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *lb_draftGiven;
// The flow of its steps, and their forms: Maintenance's (PlanWorkOrder,
// DoWorkOrder) on an asset, PlaceWork's (PlanPlaceWorkOrder,
// DoPlaceWorkOrder) at a place.
@property (nonatomic, readonly) NSString *lb_flowName;
@property (nonatomic, readonly) NSString *lb_planFormName;
@property (nonatomic, readonly) NSString *lb_doFormName;
// Whom it may be assigned to: its asset's owner, then its drivers, by
// name; at a place, the place's (FunctionalLocation lbAssignees).
@property (nonatomic, readonly) NSArray<User *> *lb_assignees;
// Whether its step may be taken now, by its state: Plan while it is a
// draft or planned; Do while it is planned (or on its way).
@property (nonatomic, readonly) BOOL lb_mayPlan;
@property (nonatomic, readonly) BOOL lb_mayDo;
// Whose it is to plan, change and cancel: its asset's owner, or its place's
// keepers (of it or of what it is within).
- (BOOL)lb_isKeptBy:(nullable User *)user;
// Whether the user may put it off: it is open, in a job, and theirs, or
// assigned to them (docs/CSDP.md, A job).
- (BOOL)lb_mayBePutOffBy:(nullable User *)user;
// Put off to the day: cancelled here, and raised again on its own, out of
// the job: a draft of the same work (its title, type, note, tasks, crew and
// person), for that day; what it was raised from (a reminder, a request) is
// the new one's. Parts reserved for it are no longer. The new one, inserted,
// not saved; nil, and why.
- (nullable Service *)lb_putOffTo:(nullable NSDate *)day by:(nullable User *)user error:(NSError **)error;
// Raised from the reminder: its task the work's, so that the work done
// closes it (docs/CSDP.md, What is due). Nothing saved.
- (void)lb_raiseFrom:(Reminder *)reminder;
// A task of the work done, at the cost (nil: not known), in its currency
// (else its enterer's). Nothing saved.
- (ServiceItem *)lb_addTask:(NSString *)task cost:(nullable NSDecimalNumber *)cost;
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
@end

NS_ASSUME_NONNULL_END
