// A work order's steps (Model/MaintenanceOrder.bpmn, Model/Maintenance.flow)
// done where the order's fields are set by hand, as the phone sets them:
// Plan the work (PlanWorkOrder) and Do the work (DoWorkOrder). The order
// saved, then synced, its step's form opened on it as it now is and its
// instance submitted to its open task, which the server's process goes on
// with (LBTasks.h); offline, the step waits, kept in the store's app state,
// and is submitted after a sync (LBTasks -submitWaitingIn:).

#pragma once
#import <Foundation/Foundation.h>
#import "LBLocalStore.h"
#import "Service+CoreDataClass.h"

@class User;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const LBPlanWorkOrderForm;   // @"PlanWorkOrder"
FOUNDATION_EXPORT NSString * const LBDoWorkOrderForm;     // @"DoWorkOrder"
FOUNDATION_EXPORT NSString * const LBRaiseWorkOrderForm;  // @"RaiseWorkOrder"
// A work order at a place's (Model/PlaceWorkOrder.bpmn, Model/PlaceWork.flow).
FOUNDATION_EXPORT NSString * const LBPlanPlaceWorkOrderForm;   // @"PlanPlaceWorkOrder"
FOUNDATION_EXPORT NSString * const LBDoPlaceWorkOrderForm;     // @"DoPlaceWorkOrder"
FOUNDATION_EXPORT NSString * const LBRaisePlaceWorkOrderForm;  // @"RaisePlaceWorkOrder"

@class Asset, MaintenanceType, FunctionalLocation;

@interface LBWorkOrderSteps : NSObject
// New Work Order, as the flow Maintenance has it: from its list Work
// Orders, the trigger newWorkOrder to Raise, its form RaiseWorkOrder on a
// new draft of the asset (what it is for, its type; entered by the user,
// in the asset's owner's currency), saved by the form (its rules checked);
// then on to Plan the work. The order, or nil and why (nothing kept).
+ (nullable Service *)raiseWorkOrderOfAsset:(Asset *)asset title:(NSString *)title type:(nullable MaintenanceType *)type
                                      store:(LBLocalStore *)store error:(NSError **)error;
// The same at a place: the flow PlaceWork's Raise, its form
// RaisePlaceWorkOrder, in the user's currency.
+ (nullable Service *)raiseWorkOrderAtPlace:(FunctionalLocation *)place title:(NSString *)title type:(nullable MaintenanceType *)type
                                      store:(LBLocalStore *)store error:(NSError **)error;
// The flow of the order's steps, and their forms: Maintenance's
// (PlanWorkOrder, DoWorkOrder) for an asset's, PlaceWork's
// (PlanPlaceWorkOrder, DoPlaceWorkOrder) for a place's.
+ (NSString *)flowOfOrder:(Service *)order;
+ (NSString *)planFormOfOrder:(Service *)order;
+ (NSString *)doFormOfOrder:(Service *)order;
// The step of the form submitted for the order, its fields already set:
// YES once submitted, or kept to be (waiting YES: offline, or the server
// not reached). NO, and why: not saved, or the server has no such step of
// it open (planned already, done, or another's).
+ (BOOL)submitStep:(NSString *)formName ofOrder:(Service *)order store:(LBLocalStore *)store waiting:(nullable BOOL *)waiting
             error:(NSError **)error;
// Whom the order may be assigned to: its asset's owner, then its drivers,
// by name; at a place, its keepers (of it and of what it is within), then
// the members in force of the crews covering it, by name.
+ (NSArray<User *> *)assigneesOfOrder:(Service *)order;
// Whether the step may be taken now, by its state: Plan while it is a
// draft or planned; Do while it is planned (or on its way).
+ (BOOL)mayPlan:(Service *)order;
+ (BOOL)mayDo:(Service *)order;
@end

NS_ASSUME_NONNULL_END
