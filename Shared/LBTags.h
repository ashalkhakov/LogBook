// Codes (docs/CSDP.md, A tag; docs/STOCK.md, Labels): what is on the label
// of a unit (so of the asset it is), of a warehouse's location or of a
// place, read by a phone's camera or a barcode reader. A code is of one
// thing, unique; one typed or scanned in (a label already stuck on) is
// kept as it is, and one not given is made from the thing's identifier
// ("LB-1A2B3C4D" a unit's, "LC-1A2B3C4D" a location's, "PL-1A2B3C4D" a
// place's) when its label is first printed. A code moved from one thing to
// another leaves the first with none; what was recorded of either stays
// its own. Each code given is kept (TagAssignment), by the server. What carries it (a label
// now, an RFID tag) is not the code's to know.

#pragma once
#import <CoreData/CoreData.h>
#import "Asset+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "Location+CoreDataClass.h"
#import "FunctionalLocation+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// What a code is on: a unit, a location, a place.
@protocol LBTagged <NSObject>
@property (nullable, nonatomic, copy) NSString *assetTag;
// Its code, made first where it has none (not saved).
- (nullable NSString *)lb_tagMadeIfNone;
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
// Its unit's (LBTagged): nil where it has no unit.
- (nullable NSString *)lb_tagMadeIfNone;
@end

@interface LBTags : NSObject
// The unit the tag is on, in the context; nil, none.
+ (nullable StockUnit *)unitTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// The location it is on; nil, none.
+ (nullable Location *)locationTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// The place it is on; nil, none.
+ (nullable FunctionalLocation *)placeTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
// What it is on, of any kind, but for the thing named; nil, nothing.
+ (nullable NSManagedObject<LBTagged> *)thingTagged:(NSString *)tag besides:(NSManagedObject *)thing inContext:(NSManagedObjectContext *)context;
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
