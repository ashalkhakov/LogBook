// Codes (docs/CSDP.md, A tag; docs/STOCK.md, Labels): what is on a unit's
// label or a location's, read by a phone's camera or a barcode reader. A
// code is of one thing, unit or location, unique; one typed or scanned in
// (a label already stuck on) is kept as it is, and one not given is made
// from the thing's identifier ("LB-1A2B3C4D" a unit's, "LC-1A2B3C4D" a
// location's) when its label is first printed. What carries it (a label
// now, an RFID tag) is not the code's to know.

#pragma once
#import <CoreData/CoreData.h>
#import "Asset+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "Location+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// What a code is on: a unit, a location.
@protocol LBTagged <NSObject>
@property (nullable, nonatomic, copy) NSString *assetTag;
// Its code, made first where it has none (not saved).
- (nullable NSString *)lb_tagMadeIfNone;
@end

@interface StockUnit (LBTags) <LBTagged>
@end
@interface Location (LBTags) <LBTagged>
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
@end

@interface NSManagedObjectContext (LBTags)
// Before a save: a code given here to a location or a unit is on nothing
// of the other kind (of its own kind, the model's rule). NO, and why.
- (BOOL)lb_checkChangedTags:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
