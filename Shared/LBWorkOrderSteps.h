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

@class WorkRequest, LBOrdersChange;
@class Asset, MaintenanceType, FunctionalLocation, ORMFlowSession, ORMFlowStep;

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
// The flow Maintenance's New Work Order: from its list Work Orders, the
// trigger newWorkOrder to Raise, whose form is RaiseWorkOrder; nil, and
// why, where the flow has none.
+ (nullable ORMFlowStep *)newWorkOrderStepOf:(ORMFlowSession *)flow error:(NSError **)error;
// The step of the form submitted for the order, its fields already set:
// YES once submitted, or kept to be (waiting YES: offline, or the server
// not reached). NO, and why: not saved, or the server has no such step of
// it open (planned already, done, or another's).
+ (BOOL)submitStep:(NSString *)formName ofOrder:(Service *)order store:(LBLocalStore *)store waiting:(nullable BOOL *)waiting
             error:(NSError **)error;
// A new request (WorkRequest +lb_newOfAsset:by:inContext:), saved through
// its form RequestWork, its rules checked; NO, and why (nothing kept).
+ (BOOL)saveRequest:(WorkRequest *)request store:(LBLocalStore *)store error:(NSError **)error;
// The work order a request asks for, raised as above, and the request's
// answer with it: of its asset, its title and note.
+ (nullable Service *)raiseWorkOrderOfRequest:(WorkRequest *)request store:(LBLocalStore *)store error:(NSError **)error;
// Several orders changed, saved and synced once; those it plans planned at
// the server (or waiting to be, offline: waiting YES).
+ (BOOL)applyChange:(LBOrdersChange *)change store:(LBLocalStore *)store waiting:(nullable BOOL *)waiting error:(NSError **)error;
// The orders cancelled, each one's open step (its planning, or its work)
// submitted so, saved and synced once.
+ (BOOL)cancelOrders:(NSArray<Service *> *)orders store:(LBLocalStore *)store waiting:(nullable BOOL *)waiting error:(NSError **)error;
// The order of a job put off to the day (Service -lb_putOffTo:by:error:):
// this one cancelled at the server, the new one planned there where it is
// the user's to plan, else left a draft with its day. The new one, or nil
// and why.
+ (nullable Service *)putOffOrder:(Service *)order to:(nullable NSDate *)day store:(LBLocalStore *)store waiting:(nullable BOOL *)waiting
                            error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
