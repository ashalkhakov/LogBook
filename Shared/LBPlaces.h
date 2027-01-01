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
#import "FunctionalLocation+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "Asset+CoreDataClass.h"

@class CrewMembership, CrewCoverage, Installation, User;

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

@interface FunctionalLocation (LBPlaces)
// A new place within the one given (nil: a site, at the top), kept by the
// user: a site's an area, an area's a system (ISO 14224's levels 3 to 5);
// its labels printed where those of what it is within are.
// Nothing saved.
+ (FunctionalLocation *)lb_newWithin:(nullable FunctionalLocation *)within keeper:(nullable User *)keeper
                           inContext:(NSManagedObjectContext *)context;
// Whether it is the other, or within it.
- (BOOL)lb_isIn:(FunctionalLocation *)other;
@end

@interface Crew (LBPlaces)
// A new crew, kept by the user. Nothing saved.
+ (Crew *)lb_newKeptBy:(nullable User *)keeper inContext:(NSManagedObjectContext *)context;
// A membership of it from the day (its member the caller's). Nothing
// saved.
- (CrewMembership *)lb_newMembershipFrom:(NSDate *)day;
// It covering the place. Nothing saved.
- (CrewCoverage *)lb_cover:(FunctionalLocation *)place;
@end

@interface Asset (LBPlaces)
// It installed at the place (nil: taken away) now, recorded by the user.
// Nothing saved.
- (Installation *)lb_newInstallationAt:(nullable FunctionalLocation *)place by:(nullable User *)user;
@end

NS_ASSUME_NONNULL_END
