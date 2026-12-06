// The places and crews as the maintenance pages list them (docs/MAINTENANCE.md,
// Locations; Crews), the model's queries Places and Crews; the desktop's
// pages and the phone's alike.

#pragma once
#import <Foundation/Foundation.h>
#import "FunctionalLocation+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "CrewMembership+CoreDataClass.h"
#import "Asset+CoreDataClass.h"
#import "User+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

@interface FunctionalLocation (LBPlaceLists)
// As the lists say it: its name; its name indented by how deep it is (a
// site none, an area one step); its path from its site ("Leipzig yard /
// Generator room"); its kind.
@property (nonatomic, readonly) NSString *lbTitle;
@property (nonatomic, readonly) NSString *lbTreeTitle;
@property (nonatomic, readonly) NSString *lbPath;
@property (nonatomic, readonly) NSUInteger lbDepth;
@property (nonatomic, readonly) NSString *lbKindText;
// The assets that lie in it: installed at it, or at a place within it, by
// name.
@property (nonatomic, readonly) NSArray<Asset *> *lbAssets;
@property (nonatomic, readonly) NSString *lbAssetCountText;
// The crews that cover it, or a place it is within, by name ("Leipzig
// crew, Berlin crew").
@property (nonatomic, readonly) NSArray<Crew *> *lbCrews;
// Whom work at it may be assigned to: its keepers (of it and of what it
// is within), then the members in force of the crews covering those, by
// name.
@property (nonatomic, readonly) NSArray<User *> *lbAssignees;
@property (nonatomic, readonly) NSString *lbCrewsText;
@end

@interface Crew (LBPlaceLists)
@property (nonatomic, readonly) NSString *lbTitle;
// Its memberships, by member's name then first day; those in force now,
// said by name ("Ben Morgan, Cid"); the places it covers, by path.
@property (nonatomic, readonly) NSArray<CrewMembership *> *lbMemberships;
@property (nonatomic, readonly) NSString *lbMembersText;
@property (nonatomic, readonly) NSArray<FunctionalLocation *> *lbPlaces;
@property (nonatomic, readonly) NSString *lbPlacesText;
@end

@interface CrewMembership (LBPlaceLists)
// Its member, first and last day ("" for none), and standing, as a list
// says them.
@property (nonatomic, readonly) NSString *lbMemberText;
@property (nonatomic, readonly) NSString *lbFromText;
@property (nonatomic, readonly) NSString *lbUntilText;
@property (nonatomic, readonly) NSString *lbStandingText;
@end

@interface Asset (LBPlaceLists)
// Where it is installed, by path ("" for nowhere), and since when.
@property (nonatomic, readonly) NSString *lbPlaceText;
@property (nonatomic, readonly) NSString *lbInstalledSinceText;
@end

@interface LBPlaceLists : NSObject
// The places the user sees (the model's query Places), each after what it
// is within, those of one place by name: a tree, read top down.
+ (NSArray<FunctionalLocation *> *)placesInContext:(NSManagedObjectContext *)context;
// The crews the user sees (the model's query Crews), by name.
+ (NSArray<Crew *> *)crewsInContext:(NSManagedObjectContext *)context;
// The user's areas: the places a crew of theirs covers while their
// membership is in force, those they oversee and those they keep, each with
// what is within it; a tree, read top down.
+ (NSArray<FunctionalLocation *> *)placesOfUser:(nullable User *)user inContext:(NSManagedObjectContext *)context;
// The assets that lie in the user's areas, by name.
+ (NSArray<Asset *> *)assetsOfUser:(nullable User *)user inContext:(NSManagedObjectContext *)context;
@end

NS_ASSUME_NONNULL_END
