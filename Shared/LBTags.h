// Asset tags (docs/CSDP.md, A tag): a label on a unit, its QR code read by a
// phone's camera. A tag is the unit's, unique; one typed (a label already
// stuck on) is kept as typed, and one not given is made from the unit's
// identifier ("LB-1A2B3C4D") when its label is first printed.

#pragma once
#import <CoreData/CoreData.h>
#import "Asset+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

@interface Asset (LBTags)
// Its unit's tag; set, trimmed (empty: none).
@property (nonatomic, copy, nullable) NSString *lb_tag;
// Its tag, made first where it has none (not saved): nil where it has no
// unit.
- (nullable NSString *)lb_tagMadeIfNone;
@end

@interface LBTags : NSObject
// The unit the tag is on, in the context; nil, none.
+ (nullable StockUnit *)unitTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context;
@end

NS_ASSUME_NONNULL_END
