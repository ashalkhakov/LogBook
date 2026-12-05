#import "LBTags.h"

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
    StockUnit *unit = self.stockUnit;
    if (!unit) return nil;
    if (unit.assetTag.length) return unit.assetTag;
    NSString *hex = [[unit.id.UUIDString ?: [NSUUID UUID].UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""] uppercaseString];
    /* Eight hex digits, more where another unit has those. */
    for (NSUInteger length = 8; length <= hex.length; length += 4) {
        NSString *tag = [@"LB-" stringByAppendingString:[hex substringToIndex:length]];
        StockUnit *other = [LBTags unitTagged:tag inContext:self.managedObjectContext];
        if (!other || other == unit) {
            unit.assetTag = tag;
            return tag;
        }
    }
    return nil;
}

@end

@implementation LBTags

+ (StockUnit *)unitTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context {
    if (!tag.length || !context) return nil;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([StockUnit class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"assetTag == %@", tag];
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

@end
