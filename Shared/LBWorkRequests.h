// Work asked for (docs/CSDP.md, A work request): by hand, or by an
// inspection's answer that calls for a task. Its asset's owner makes a work
// order of it or turns it down. As the desktop's page Requests and the
// phone's list say it.

#pragma once
#import <Foundation/Foundation.h>
#import "WorkRequest+CoreDataClass.h"
#import "Service+CoreDataClass.h"

@class Asset, User;

NS_ASSUME_NONNULL_BEGIN

// Which requests a list shows: those to be decided, those ordered or turned
// down, or all.
typedef NS_ENUM(NSInteger, LBRequestFilter) {
    LBRequestsOpen = 0,
    LBRequestsAnswered = 1,
    LBRequestsAll = 2,
};

@interface WorkRequest (LBWorkRequests)
// A new request on the asset, asked for by the user now, of normal
// priority. Inserted, not saved: what it says is its form's (RequestWork).
+ (WorkRequest *)lb_newOfAsset:(nullable Asset *)asset by:(nullable User *)user inContext:(NSManagedObjectContext *)context;
// What it gives its form: who asked, entered it, and when.
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *lb_given;
// The priorities, the most urgent first.
+ (NSArray<NSString *> *)lb_priorities;

// Neither ordered nor turned down yet.
@property (nonatomic, readonly) BOOL lb_isOpen;
// Whether the user decides on it: its asset's owner.
- (BOOL)lb_isDecidedBy:(nullable User *)user;
// Turned down today; asked again, no longer turned down. NO, and why,
// where it is not as it must be. Nothing saved.
- (BOOL)lb_turnDown:(NSError **)error;
- (BOOL)lb_askAgain:(NSError **)error;
// A draft work order raised from it: on its asset, its title, its note;
// of the type its origin and priority ask for (an inspection's: preventive,
// condition-based; an urgent one: corrective, immediate; else deferred).
// Inserted, not saved. nil, and why, where it is decided already.
- (nullable Service *)lb_newOrderBy:(nullable User *)user error:(NSError **)error;

// As a list says it.
@property (nonatomic, readonly) NSString *lbTitle;
@property (nonatomic, readonly) NSString *lbAssetText;
@property (nonatomic, readonly) NSString *lbPriorityText;
@property (nonatomic, readonly) NSString *lbAskedText;
@property (nonatomic, readonly) NSString *lbAskedByText;
// "Open", "Turned down 1/2/27", "Ordered: Planned".
@property (nonatomic, readonly) NSString *lbStateText;
// What it came from: "Inspection: Battery health", "Asked by hand".
@property (nonatomic, readonly) NSString *lbOriginText;
@property (nonatomic, readonly) NSString *lbNoteText;

// The assets' saved requests the filter lets through: the open ones first,
// the most urgent first, then the oldest; then the rest, the latest first.
+ (NSArray<WorkRequest *> *)lb_ofAssets:(NSArray<Asset *> *)assets filter:(LBRequestFilter)filter;
@end

NS_ASSUME_NONNULL_END
