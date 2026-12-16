#import "LBPlaceLists.h"
#import "LBPlaces.h"
#import "LBDisplay.h"
#import "LogbookValidation.h"
#import "User+CoreDataClass.h"
#import "Installation+CoreDataClass.h"
#import "CrewCoverage+CoreDataClass.h"
#import "CrewMembership+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "PlaceOversight+CoreDataClass.h"
#import <ORMRuntime/ORMQueryInterpreter.h>

@implementation FunctionalLocation (LBPlaceLists)

- (NSArray<User *> *)lbAssignees {
    NSMutableArray<User *> *keepers = [NSMutableArray array];
    NSMutableArray<User *> *members = [NSMutableArray array];
    for (FunctionalLocation *up = self; up; up = up.container) {
        if (up.keeper && ![keepers containsObject:up.keeper]) [keepers addObject:up.keeper];
        for (CrewCoverage *coverage in up.crewCoverages) {
            for (CrewMembership *membership in coverage.crew.crewMemberships) {
                User *member = membership.member;
                if (!membership.isDeleted && member && [membership.standing isEqualToString:LBStandingMember] && ![members containsObject:member])
                    [members addObject:member];
            }
        }
    }
    [members removeObjectsInArray:keepers];
    [keepers sortUsingDescriptors:LBByTitle()];
    [members sortUsingDescriptors:LBByTitle()];
    return [keepers arrayByAddingObjectsFromArray:members];
}

- (NSString *)lbTitle {
    return self.placeName ?: @"";
}

- (NSUInteger)lbDepth {
    NSUInteger depth = 0;
    for (FunctionalLocation *at = self.container; at && depth < 8; at = at.container) depth++;
    return depth;
}

- (NSString *)lbTreeTitle {
    NSMutableString *indent = [NSMutableString string];
    for (NSUInteger i = 0; i < self.lbDepth; i++) [indent appendString:@"    "];
    return [indent stringByAppendingString:self.lbTitle];
}

- (NSString *)lbPath {
    NSMutableArray *names = [NSMutableArray array];
    for (FunctionalLocation *at = self; at && names.count < 8; at = at.container) [names insertObject:at.lbTitle atIndex:0];
    return [names componentsJoinedByString:@" / "];
}

- (NSString *)lbKindText {
    return self.placeKind ?: @"";
}

- (NSArray<Asset *> *)lbAssets {
    NSMutableArray *assets = [NSMutableArray array];
    for (Asset *asset in self.assets) {
        if (!asset.isDeleted) [assets addObject:asset];
    }
    [assets sortUsingDescriptors:LBByTitle()];
    return assets;
}

- (NSString *)lbAssetCountText {
    NSUInteger count = self.lbAssets.count;
    return count ? [NSString stringWithFormat:@"%lu", (unsigned long)count] : @"";
}

- (NSArray<Crew *> *)lbCrews {
    NSMutableOrderedSet *crews = [NSMutableOrderedSet orderedSet];
    NSUInteger depth = 0;
    for (FunctionalLocation *at = self; at && depth < 8; at = at.container, depth++) {
        for (CrewCoverage *coverage in at.crewCoverages) {
            if (!coverage.isDeleted && coverage.crew && !coverage.crew.isDeleted) [crews addObject:coverage.crew];
        }
    }
    return [crews.array sortedArrayUsingDescriptors:LBByTitle()];
}

- (NSString *)lbCrewsText {
    return [[self.lbCrews valueForKey:@"lbTitle"] componentsJoinedByString:@", "];
}

@end

@implementation Crew (LBPlaceLists)

- (NSString *)lbTitle {
    return self.crewName ?: @"";
}

- (NSArray<CrewMembership *> *)lbMemberships {
    NSMutableArray *memberships = [NSMutableArray array];
    for (CrewMembership *membership in self.crewMemberships) {
        if (!membership.isDeleted) [memberships addObject:membership];
    }
    [memberships sortUsingComparator:^NSComparisonResult(CrewMembership *a, CrewMembership *b) {
        NSComparisonResult byName = [a.lbMemberText localizedCaseInsensitiveCompare:b.lbMemberText];
        return byName != NSOrderedSame ? byName : [a.fromDate compare:b.fromDate];
    }];
    return memberships;
}

- (NSString *)lbMembersText {
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
    for (CrewMembership *membership in self.lbMemberships) {
        if (membership.fromDate && [LBStandingOf(membership.fromDate, membership.untilDate, [NSDate date]) isEqualToString:LBStandingMember])
            [names addObject:membership.lbMemberText];
    }
    return [names.array componentsJoinedByString:@", "];
}

- (NSArray<FunctionalLocation *> *)lbPlaces {
    NSMutableArray *places = [NSMutableArray array];
    for (CrewCoverage *coverage in self.crewCoverages) {
        if (!coverage.isDeleted && coverage.functionalLocation && ![places containsObject:coverage.functionalLocation])
            [places addObject:coverage.functionalLocation];
    }
    [places sortUsingComparator:^NSComparisonResult(FunctionalLocation *a, FunctionalLocation *b) {
        return [a.lbPath localizedCaseInsensitiveCompare:b.lbPath];
    }];
    return places;
}

- (NSString *)lbPlacesText {
    return [[self.lbPlaces valueForKey:@"lbPath"] componentsJoinedByString:@", "];
}

@end

@implementation CrewMembership (LBPlaceLists)

- (NSString *)lbMemberText {
    return self.member.lbTitle ?: @"";
}

- (NSString *)lbFromText {
    return LBDayText(self.fromDate) ?: @"";
}

- (NSString *)lbUntilText {
    return LBDayText(self.untilDate) ?: @"";
}

- (NSString *)lbStandingText {
    if (!self.fromDate) return @"";
    NSString *standing = LBStandingOf(self.fromDate, self.untilDate, [NSDate date]);
    return [standing isEqualToString:LBStandingMember] ? @"In force"
        : [standing isEqualToString:LBStandingComing] ? @"From its first day" : @"Ended";
}

@end

@implementation Asset (LBPlaceLists)

- (NSString *)lbPlaceText {
    return self.installedAt.lbPath ?: @"";
}

- (NSString *)lbInstalledSinceText {
    Installation *latest = nil;
    for (Record *record in self.records) {
        if (![record isKindOfClass:[Installation class]] || record.isDeleted) continue;
        Installation *each = (Installation *)record;
        if (!latest || [each.timestamp compare:latest.timestamp] == NSOrderedDescending) latest = each;
    }
    return latest.installedAt ? LBDayText(latest.timestamp) ?: @"" : @"";
}

@end

/* The objects of the query's result of the class, each once, not removed. */
static NSArray *LBObjectsOf(ORMQueryResult *result, NSError *error, NSString *name, Class cls) {
    if (!result) NSLog(@"Logbook: %@ not listed: %@", name, error.localizedDescription);
    NSMutableOrderedSet *objects = [NSMutableOrderedSet orderedSet];
    for (id object in result.objects ?: @[]) {
        if ([object isKindOfClass:cls] && ![object isDeleted] && ![object isInserted]) [objects addObject:object];
    }
    return objects.array;
}

@implementation LBPlaceLists

+ (NSArray<FunctionalLocation *> *)placesInContext:(NSManagedObjectContext *)context {
    NSError *error = nil;
    NSArray *places = LBObjectsOf([LogbookQueries placesInContext:context error:&error], error, @"Places",
                                  [FunctionalLocation class]);
    /* Each place after what it is within: depth first, by name at each
       level; one whose container is not listed, at the top. */
    NSSet *listed = [NSSet setWithArray:places];
    NSMutableArray *tree = [NSMutableArray array];
    __block void (^add)(FunctionalLocation *);
    void (^addTree)(FunctionalLocation *) = ^(FunctionalLocation *place) {
        [tree addObject:place];
        NSMutableArray *children = [NSMutableArray array];
        for (FunctionalLocation *each in places) {
            if (each.container == place) [children addObject:each];
        }
        [children sortUsingDescriptors:LBByTitle()];
        for (FunctionalLocation *child in children) {
            if (![tree containsObject:child]) add(child);
        }
    };
    add = addTree;
    NSMutableArray *tops = [NSMutableArray array];
    for (FunctionalLocation *place in places) {
        if (!place.container || ![listed containsObject:place.container]) [tops addObject:place];
    }
    [tops sortUsingDescriptors:LBByTitle()];
    for (FunctionalLocation *top in tops) addTree(top);
    add = nil;
    return tree;
}

+ (NSArray<Crew *> *)crewsInContext:(NSManagedObjectContext *)context {
    NSError *error = nil;
    NSArray *crews = LBObjectsOf([LogbookQueries crewsInContext:context error:&error], error, @"Crews", [Crew class]);
    return [crews sortedArrayUsingDescriptors:LBByTitle()];
}

+ (NSArray<FunctionalLocation *> *)placesOfUser:(User *)user inContext:(NSManagedObjectContext *)context {
    if (!user) return @[];
    NSMutableSet<FunctionalLocation *> *roots = [NSMutableSet set];
    for (CrewMembership *membership in user.crewMembershipsAsMember) {
        if (membership.isDeleted || ![membership.standing isEqualToString:LBStandingMember]) continue;
        for (CrewCoverage *coverage in membership.crew.crewCoverages) {
            if (!coverage.isDeleted && coverage.functionalLocation) [roots addObject:coverage.functionalLocation];
        }
    }
    for (PlaceOversight *oversight in user.placeOversights) {
        if (!oversight.isDeleted && oversight.functionalLocation) [roots addObject:oversight.functionalLocation];
    }
    NSMutableArray<FunctionalLocation *> *mine = [NSMutableArray array];
    for (FunctionalLocation *place in [self placesInContext:context]) {
        BOOL in = place.keeper == user;
        for (FunctionalLocation *up = place; up && !in; up = up.container) in = [roots containsObject:up];
        if (in) [mine addObject:place];
    }
    return mine;
}

+ (NSArray<Asset *> *)assetsOfUser:(User *)user inContext:(NSManagedObjectContext *)context {
    NSMutableSet<Asset *> *assets = [NSMutableSet set];
    for (FunctionalLocation *place in [self placesOfUser:user inContext:context]) [assets addObjectsFromArray:place.lbAssets];
    return [assets.allObjects sortedArrayUsingDescriptors:LBByTitle()];
}

@end
