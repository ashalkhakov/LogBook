// Places and crews (docs/CSDP.md, Places; Crews): what the server and the
// apps work out alike.
//
// A crew's membership is in force from its first day to its last (a
// day's start in UTC, as the model's dates are): its standing says so,
// stored, as the permissions read it (Server/Logbook.permissions.plist,
// CrewMembership's tuples: 'Member' grants a crew's places). It is worked
// out when a membership is saved, and again each day.

#pragma once
#import <CoreData/CoreData.h>

@class CrewMembership;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const LBStandingComing;  // @"Coming": before its first day
FOUNDATION_EXPORT NSString * const LBStandingMember;  // @"Member": in force
FOUNDATION_EXPORT NSString * const LBStandingFormer;  // @"Former": after its last day

// A membership's standing on the day of the moment.
FOUNDATION_EXPORT NSString *LBStandingOf(NSDate *from, NSDate *_Nullable until, NSDate *now);

@interface NSManagedObjectContext (LBPlaces)
// The standing of each membership inserted or changed here set, as of now:
// before a save (the server's willSave).
- (void)lb_standChangedMemberships;
// Every membership's standing as of the moment, where it is not so: how
// many changed (not saved).
- (NSUInteger)lb_restandMembershipsAsOf:(NSDate *)now;
@end

NS_ASSUME_NONNULL_END
