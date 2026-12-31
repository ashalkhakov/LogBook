#import "LBTags.h"
#import "LBProcedures.h"

/* The object of the class with the tag. */
static id LBTaggedOf(Class cls, NSString *tag, NSManagedObjectContext *context) {
    NSString *read = [tag stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length || !context) return nil;
    return [cls lb_where:[NSPredicate predicateWithFormat:@"assetTag == %@", read] sortedBy:nil inContext:context error:NULL].firstObject;
}

/* The object's tag, made of its identifier after the prefix where it has
   none: eight hex digits, more where another thing has those. */
static NSString *LBMadeTag(NSManagedObject<LBTagged> *thing, NSString *prefix) {
    if (thing.assetTag.length) return thing.assetTag;
    NSUUID *identifier = [thing valueForKey:@"id"];
    NSString *hex = [[identifier.UUIDString ?: [NSUUID UUID].UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""] uppercaseString];
    for (NSUInteger length = 8; length <= hex.length; length += 4) {
        NSString *tag = [prefix stringByAppendingString:[hex substringToIndex:length]];
        id unit = [LBTags unitTagged:tag inContext:thing.managedObjectContext];
        id location = [LBTags locationTagged:tag inContext:thing.managedObjectContext];
        if ((unit && unit != thing) || (location && location != thing)) continue;
        thing.assetTag = tag;
        return tag;
    }
    return nil;
}

@implementation StockUnit (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, @"LB-"); }
@end

@implementation Location (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, @"LC-"); }
@end

@implementation Asset (LBTags)

+ (NSSet *)keyPathsForValuesAffectingLb_tag {
    return [NSSet setWithObject:@"stockUnit.assetTag"];
}

- (NSString *)lb_tag {
    return self.stockUnit.assetTag;
}

- (void)setLb_tag:(NSString *)tag {
    NSString *trimmed = [tag stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.stockUnit.assetTag = trimmed.length ? trimmed : nil;
}

- (NSString *)lb_tagMadeIfNone {
    return [self.stockUnit lb_tagMadeIfNone];
}

@end

@implementation LBTags

+ (StockUnit *)unitTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context {
    return LBTaggedOf([StockUnit class], tag, context);
}

+ (Location *)locationTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context {
    return LBTaggedOf([Location class], tag, context);
}

@end

@implementation NSManagedObjectContext (LBTags)

- (BOOL)lb_checkChangedTags:(NSError **)error {
    NSSet *changed = [self.insertedObjects setByAddingObjectsFromSet:self.updatedObjects];
    for (NSManagedObject *object in changed) {
        BOOL unit = [object isKindOfClass:[StockUnit class]];
        if (!unit && ![object isKindOfClass:[Location class]]) continue;
        NSString *tag = ((id<LBTagged>)object).assetTag;
        if (!tag.length || !(object.isInserted || object.changedValues[@"assetTag"])) continue;
        id other = unit ? [LBTags locationTagged:tag inContext:self] : (id)[LBTags unitTagged:tag inContext:self];
        if (other) return LBFail(error, [NSString stringWithFormat:unit ? @"The code %@ is a location's already." : @"The code %@ is a unit's already.", tag]);
    }
    return YES;
}

@end
