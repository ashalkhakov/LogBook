// Shelves added at once (docs/STOCK.md, Setup): a rack or a wall, its
// sections lettered from left to right, its shelves numbered from the
// bottom up, a location each, "B3". What the sheet Add Shelves… shows and
// sets; Core Data only.

#pragma once
#import <CoreData/CoreData.h>
#import "Location+CoreDataClass.h"
#import "Warehouse+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// The most added at once: a page or two of labels, not a typing mistake.
FOUNDATION_EXPORT const NSUInteger LBMostShelves;

@interface LBShelves : NSObject

// To be added in the warehouse, within the location (nil: the warehouse
// itself): sections A to D of shelves 1 to 5, until said otherwise.
- (instancetype)initInWarehouse:(Warehouse *)warehouse within:(nullable Location *)within;

@property (nonatomic, readonly, strong) Warehouse *warehouse;
@property (nonatomic, strong, nullable) Location *within;
// The rack's (the wall's) name: one there already is added to, another is
// made; none: the shelves are straight within.
@property (nonatomic, copy, nullable) NSString *rack;
// A letter to a letter, or a number to a number ("01" to "12" keeps its
// zero). The last left empty: the first alone; both: no sections, or no
// shelves.
@property (nonatomic, copy, nullable) NSString *firstSection;
@property (nonatomic, copy, nullable) NSString *lastSection;
@property (nonatomic, copy, nullable) NSString *firstShelf;
@property (nonatomic, copy, nullable) NSString *lastShelf;

// The names they come to: each section's shelves, "A1", "A2" ("1-1" where
// the two are both letters, or both numbers); none where they come to
// nothing.
@property (nonatomic, readonly, copy) NSArray<NSString *> *names;
// Why they cannot be added; nil: they can.
@property (nonatomic, readonly, copy, nullable) NSString *problem;
@property (nonatomic, readonly) BOOL canAdd;
// The problem, else what adding them makes: "Makes 21 locations: …".
@property (nonatomic, readonly, copy) NSString *summary;

// Those not there yet made, the rack first where it is new; those there
// left as they are. None where there is a problem. Nothing saved.
- (NSArray<Location *> *)add;

@end

NS_ASSUME_NONNULL_END
