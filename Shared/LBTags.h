// Codes (docs/CSDP.md, A tag; docs/STOCK.md, Codes): what is on the label
// of a unit (so of the asset it is), of a warehouse's location or of a
// place, read by a phone's camera or a barcode reader. A code is plain
// text, on one thing at most; it is looked up, never taken apart, so one
// of another system's labels does as well. One not given is the next of
// its kind's pool (CodePool: a prefix and a running number, the users' to
// set), taken by the server alone, which gives no number twice. A code
// moved from one thing to another leaves the first with none; what was
// recorded of either stays its own. Each code given is kept
// (TagAssignment), by the server. What carries it (a label now, an RFID
// tag) is not the code's to know.

#pragma once
#import <CoreData/CoreData.h>
#import "Asset+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "Location+CoreDataClass.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "CodePool+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// What a code is on: a unit, a location, a place.
@protocol LBTagged <NSObject>
@property (nullable, nonatomic, copy) NSString *assetTag;
// Its code, where it has none the next of its kind's pool (not saved): the
// server's to ask, or two devices would take the same.
- (nullable NSString *)lb_tagMadeIfNone;
@end

// Where the codes of a kind of thing come from: its prefix, then the next
// number, written in so many digits at least.
@interface CodePool (LBTags)
// The kind's (Unit, Location, Place); nil, none here yet.
+ (nullable CodePool *)lb_poolOf:(NSString *)kind inContext:(NSManagedObjectContext *)context;
// Every kind's, each missing one made, as it is before anyone sets it.
+ (void)lb_makeMissingInContext:(NSManagedObjectContext *)context;
// All of them, in the order they are shown.
+ (NSArray<CodePool *> *)lb_allInContext:(NSManagedObjectContext *)context;
// "Assets and stock units", "Warehouse locations", "Places".
@property (nonatomic, readonly, copy) NSString *lbTitle;
// The code it gives next: numbers whose code was ever given are passed over.
@property (nonatomic, readonly, copy) NSString *lbNextCode;
// That code, taken: the one after is next.
- (NSString *)lb_takeCode;
@end

@interface StockUnit (LBTags) <LBTagged>
@end
@interface Location (LBTags) <LBTagged>
@end
@interface FunctionalLocation (LBTags) <LBTagged>
@end

@interface Asset (LBTags)
// Its unit's tag; set, trimmed (empty: none).
@property (nonatomic, copy, nullable) NSString *lb_tag;
@end

@interface LBTags : NSObject
// The unit the tag is on, in the context; nil, none.
+ (nullable StockUnit *)unitTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// The location it is on; nil, none.
+ (nullable Location *)locationTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// The place it is on; nil, none.
+ (nullable FunctionalLocation *)placeTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// What it is on, of any kind, but for the thing named; nil, nothing.
+ (nullable NSManagedObject<LBTagged> *)thingTagged:(NSString *)tag besides:(nullable NSManagedObject *)thing inContext:(NSManagedObjectContext *)context;
// What it is on, of any kind; nil, nothing.
+ (nullable NSManagedObject<LBTagged> *)thingTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
@end

@interface NSManagedObjectContext (LBTags)
// What has a code given to it here, not saved yet.
- (NSArray<NSManagedObject<LBTagged> *> *)lb_newlyTagged;
// Before a save: a code given here is on nothing of another kind (of its
// own kind, the model's rule). NO, and why.
- (BOOL)lb_checkChangedTags:(NSError **)error;
// Before the server's save: each code given here kept as given now by the
// user (nil, not known). Once, however often it is asked before the save.
- (void)lb_keepChangedTagsBy:(nullable User *)user at:(NSDate *)moment;
@end

NS_ASSUME_NONNULL_END
