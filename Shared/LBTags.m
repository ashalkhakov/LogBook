#import "LBTags.h"
#import "LBProcedures.h"
#import "TagAssignment+CoreDataClass.h"

/* The object of the class with the tag. */
static id LBTaggedOf(Class cls, NSString *tag, NSManagedObjectContext *context) {
    NSString *read = [tag stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length || !context) return nil;
    return [cls lb_where:[NSPredicate predicateWithFormat:@"assetTag == %@", read] sortedBy:nil inContext:context error:NULL].firstObject;
}

static NSString *const LBKindUnit = @"Unit", *const LBKindLocation = @"Location", *const LBKindPlace = @"Place";

/* The object's tag: the next of its kind's pool where it has none. */
static NSString *LBMadeTag(NSManagedObject<LBTagged> *thing, NSString *kind) {
    if (thing.assetTag.length) return thing.assetTag;
    CodePool *pool = [CodePool lb_poolOf:kind inContext:thing.managedObjectContext];
    if (!pool) {
        [CodePool lb_makeMissingInContext:thing.managedObjectContext];
        pool = [CodePool lb_poolOf:kind inContext:thing.managedObjectContext];
    }
    thing.assetTag = [pool lb_takeCode];
    return thing.assetTag;
}

/* The kinds, each with the prefix it starts with and what it is called. */
static NSArray<NSArray<NSString *> *> *LBKinds(void) {
    return @[ @[ LBKindUnit, @"LB-", @"Assets and stock units" ], @[ LBKindLocation, @"LC-", @"Warehouse locations" ],
              @[ LBKindPlace, @"PL-", @"Places" ] ];
}

@implementation CodePool (LBTags)

+ (CodePool *)lb_poolOf:(NSString *)kind inContext:(NSManagedObjectContext *)context {
    return [self lb_where:[NSPredicate predicateWithFormat:@"codedKind == %@", kind] sortedBy:nil inContext:context error:NULL].firstObject;
}

+ (void)lb_makeMissingInContext:(NSManagedObjectContext *)context {
    for (NSArray<NSString *> *kind in LBKinds()) {
        if ([self lb_poolOf:kind[0] inContext:context]) continue;
        CodePool *pool = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([CodePool class]) inManagedObjectContext:context];
        pool.id = LBNamedUUID([@"codes of " stringByAppendingString:kind[0]]);
        pool.codedKind = kind[0];
        pool.codePrefix = kind[1];
        pool.codeDigits = 5;
        pool.nextNumber = 1;
    }
}

+ (NSArray<CodePool *> *)lb_allInContext:(NSManagedObjectContext *)context {
    NSMutableArray *pools = [NSMutableArray array];
    for (NSArray<NSString *> *kind in LBKinds()) {
        CodePool *pool = [self lb_poolOf:kind[0] inContext:context];
        if (pool) [pools addObject:pool];
    }
    return pools;
}

- (NSString *)lbTitle {
    for (NSArray<NSString *> *kind in LBKinds()) if ([kind[0] isEqualToString:self.codedKind ?: @""]) return kind[2];
    return self.codedKind ?: @"";
}

- (NSString *)codeOfNumber:(int64_t)number {
    NSString *digits = [NSString stringWithFormat:@"%lld", (long long)number];
    while ((NSInteger)digits.length < self.codeDigits) digits = [@"0" stringByAppendingString:digits];
    return [self.codePrefix ?: @"" stringByAppendingString:digits];
}

/* On something now, or given once: a label of it may still be somewhere. */
- (BOOL)wasGiven:(NSString *)code {
    if ([LBTags thingTagged:code besides:nil inContext:self.managedObjectContext]) return YES;
    return [TagAssignment lb_where:[NSPredicate predicateWithFormat:@"assetTag == %@", code] sortedBy:nil
                         inContext:self.managedObjectContext error:NULL].count > 0;
}

- (int64_t)nextFreeNumber {
    int64_t number = MAX(self.nextNumber, 1);
    while ([self wasGiven:[self codeOfNumber:number]]) number++;
    return number;
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbNextCode {
    return [NSSet setWithObjects:@"codePrefix", @"codeDigits", @"nextNumber", nil];
}

- (NSString *)lbNextCode {
    return self.managedObjectContext ? [self codeOfNumber:[self nextFreeNumber]] : @"";
}

- (NSString *)lb_takeCode {
    int64_t number = [self nextFreeNumber];
    self.nextNumber = number + 1;
    return [self codeOfNumber:number];
}

@end

@implementation StockUnit (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, LBKindUnit); }
@end

@implementation Location (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, LBKindLocation); }
@end

@implementation FunctionalLocation (LBTags)
- (NSString *)lb_tagMadeIfNone { return LBMadeTag(self, LBKindPlace); }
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
