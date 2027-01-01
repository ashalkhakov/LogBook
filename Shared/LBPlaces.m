#import "LBPlaces.h"
#import "LBProcedures.h"
#import "CrewMembership+CoreDataClass.h"
#import "CrewCoverage+CoreDataClass.h"
#import "Installation+CoreDataClass.h"
#import "User+CoreDataClass.h"

NSString * const LBStandingComing = @"Coming";
NSString * const LBStandingMember = @"Member";
NSString * const LBStandingFormer = @"Former";

NSString *LBStandingOf(NSDate *from, NSDate *until, NSDate *now) {
    NSDate *today = LBDay(now);
    if ([LBDay(from) compare:today] == NSOrderedDescending) return LBStandingComing;
    if (until && [LBDay(until) compare:today] == NSOrderedAscending) return LBStandingFormer;
    return LBStandingMember;
}

static BOOL LBRestand(CrewMembership *membership, NSDate *now) {
    if (!membership.fromDate || membership.isDeleted) return NO;
    NSString *standing = LBStandingOf(membership.fromDate, membership.untilDate, now);
    if ([membership.standing isEqualToString:standing]) return NO;
    membership.standing = standing;
    return YES;
}

@implementation NSManagedObjectContext (LBPlaces)

- (void)lb_standChangedMemberships {
    NSDate *now = [NSDate date];
    NSMutableSet *changed = [NSMutableSet setWithSet:self.insertedObjects];
    [changed unionSet:self.updatedObjects];
    for (NSManagedObject *object in changed) {
        if ([object isKindOfClass:[CrewMembership class]]) LBRestand((CrewMembership *)object, now);
    }
}

- (NSUInteger)lb_restandMembershipsAsOf:(NSDate *)now {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([CrewMembership class])];
    NSUInteger changed = 0;
    for (CrewMembership *membership in [self executeFetchRequest:fetch error:NULL]) {
        if (LBRestand(membership, now)) changed++;
    }
    return changed;
}

@end

@implementation FunctionalLocation (LBPlaces)

+ (FunctionalLocation *)lb_newWithin:(FunctionalLocation *)within keeper:(User *)keeper inContext:(NSManagedObjectContext *)context {
    FunctionalLocation *place = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([FunctionalLocation class])
                                                               inManagedObjectContext:context];
    place.id = [NSUUID UUID];
    place.keeper = keeper;
    place.container = within;
    place.placeKind = !within ? @"Site" : [within.placeKind isEqualToString:@"Site"] ? @"Area" : @"System";
    return place;
}

- (BOOL)lb_isIn:(FunctionalLocation *)other {
    for (FunctionalLocation *at = self; at; at = at.container) {
        if (at == other) return YES;
    }
    return NO;
}

@end

@implementation Crew (LBPlaces)

+ (Crew *)lb_newKeptBy:(User *)keeper inContext:(NSManagedObjectContext *)context {
    Crew *crew = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Crew class]) inManagedObjectContext:context];
    crew.id = [NSUUID UUID];
    crew.keeper = keeper;
    return crew;
}

- (CrewMembership *)lb_newMembershipFrom:(NSDate *)day {
    CrewMembership *membership = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([CrewMembership class])
                                                                inManagedObjectContext:self.managedObjectContext];
    membership.id = [NSUUID UUID];
    membership.crew = self;
    membership.fromDate = LBDay(day);
    return membership;
}

- (CrewCoverage *)lb_cover:(FunctionalLocation *)place {
    CrewCoverage *coverage = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([CrewCoverage class])
                                                           inManagedObjectContext:self.managedObjectContext];
    coverage.id = [NSUUID UUID];
    coverage.crew = self;
    coverage.functionalLocation = place;
    return coverage;
}

@end

@implementation Asset (LBPlaces)

- (Installation *)lb_newInstallationAt:(FunctionalLocation *)place by:(User *)user {
    Installation *installation = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Installation class])
                                                                inManagedObjectContext:self.managedObjectContext];
    installation.id = [NSUUID UUID];
    installation.vehicle = (Vehicle *)self;
    installation.installedAt = place;
    installation.timestamp = [NSDate date];
    installation.driver = user;
    installation.enteredBy = user;
    return installation;
}

@end
