#import "LBTags.h"
#import "LBProcedures.h"
#import "TagAssignment+CoreDataClass.h"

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
        id other = [LBTags thingTagged:tag inContext:thing.managedObjectContext];
        if (other && other != thing) continue;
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

@implementation FunctionalLocation (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, @"PL-"); }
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

+ (FunctionalLocation *)placeTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context {
    return LBTaggedOf([FunctionalLocation class], tag, context);
}

+ (NSManagedObject<LBTagged> *)thingTagged:(NSString *)tag besides:(NSManagedObject *)thing inContext:(NSManagedObjectContext *)context {
    for (Class kind in @[ [StockUnit class], [Location class], [FunctionalLocation class] ]) {
        for (NSManagedObject<LBTagged> *each in [kind lb_where:[NSPredicate predicateWithFormat:@"assetTag == %@", tag] sortedBy:nil
                                                     inContext:context error:NULL]) {
            if (each != thing && !each.isDeleted) return each;
        }
    }
    return nil;
}

+ (NSManagedObject<LBTagged> *)thingTagged:(NSString *)tag inContext:(NSManagedObjectContext *)context {
    return [self unitTagged:tag inContext:context] ?: [self locationTagged:tag inContext:context]
        ?: (NSManagedObject<LBTagged> *)[self placeTagged:tag inContext:context];
}

@end

@implementation NSManagedObjectContext (LBTags)

- (NSArray<NSManagedObject<LBTagged> *> *)lb_newlyTagged {
    NSMutableArray *things = [NSMutableArray array];
    for (NSManagedObject *object in [self.insertedObjects setByAddingObjectsFromSet:self.updatedObjects]) {
        if (![object conformsToProtocol:@protocol(LBTagged)] || object.isDeleted) continue;
        if (!((id<LBTagged>)object).assetTag.length || !(object.isInserted || object.changedValues[@"assetTag"])) continue;
        [things addObject:object];
    }
    return things;
}

- (BOOL)lb_checkChangedTags:(NSError **)error {
    for (NSManagedObject<LBTagged> *thing in [self lb_newlyTagged]) {
        NSString *tag = thing.assetTag;
        BOOL unit = [thing isKindOfClass:[StockUnit class]], location = [thing isKindOfClass:[Location class]];
        NSString *whose = !unit && [LBTags unitTagged:tag inContext:self] ? @"a unit's"
            : !location && [LBTags locationTagged:tag inContext:self] ? @"a location's"
            : (unit || location) && [LBTags placeTagged:tag inContext:self] ? @"a place's" : nil;
        if (whose) return LBFail(error, [NSString stringWithFormat:@"The code %@ is %@ already.", tag, whose]);
    }
    return YES;
}

- (void)lb_keepChangedTagsBy:(User *)user at:(NSDate *)moment {
    NSMutableSet *kept = [NSMutableSet set];
    for (NSManagedObject *object in self.insertedObjects) {
        if (![object isKindOfClass:[TagAssignment class]]) continue;
        TagAssignment *given = (TagAssignment *)object;
        id thing = given.stockUnit ?: given.location ?: (id)given.functionalLocation;
        if (thing) [kept addObject:[thing objectID]];
    }
    for (NSManagedObject<LBTagged> *thing in [self lb_newlyTagged]) {
        if ([kept containsObject:thing.objectID]) continue;
        NSString *was = thing.isInserted ? nil : [thing committedValuesForKeys:@[ @"assetTag" ]][@"assetTag"];
        if ([was isEqual:thing.assetTag]) continue;
        TagAssignment *given = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([TagAssignment class])
                                                             inManagedObjectContext:self];
        given.id = [NSUUID UUID];
        given.assetTag = thing.assetTag;
        given.assignedAt = moment;
        given.assignedBy = user;
        if ([thing isKindOfClass:[StockUnit class]]) given.stockUnit = (StockUnit *)thing;
        else if ([thing isKindOfClass:[Location class]]) given.location = (Location *)thing;
        else given.functionalLocation = (FunctionalLocation *)thing;
    }
}

@end
