#import "LBPlaces.h"
#import "CrewMembership+CoreDataClass.h"

NSString * const LBStandingComing = @"Coming";
NSString * const LBStandingMember = @"Member";
NSString * const LBStandingFormer = @"Former";

static NSDate *LBUTCDay(NSDate *moment) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    return [calendar startOfDayForDate:moment];
}

NSString *LBStandingOf(NSDate *from, NSDate *until, NSDate *now) {
    NSDate *today = LBUTCDay(now);
    if ([LBUTCDay(from) compare:today] == NSOrderedDescending) return LBStandingComing;
    if (until && [LBUTCDay(until) compare:today] == NSOrderedAscending) return LBStandingFormer;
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
