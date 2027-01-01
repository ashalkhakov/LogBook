// What an asset's class describes its assets by (docs/CSDP.md, An asset's
// class): a generator's rated power, in kW; and the asset's own value of
// each. The attributes are the class's, one list for everyone; the values
// the asset's owner's.

#pragma once
#import <Foundation/Foundation.h>
#import "Asset+CoreDataClass.h"
#import "EquipmentClass+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// One of an asset's details, a row: its value set on the asset (none: taken
// off it). Nothing saved.
@interface LBAssetDetail : NSObject
@property (nonatomic, readonly, strong) Asset *asset;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *unit;
@property (nonatomic, copy, nullable) NSDecimalNumber *value;
// "2.2 kW"; "" where it has no value.
@property (nonatomic, readonly) NSString *lbText;
@end

@interface Asset (LBAssetDetails)
// Its class: a vehicle's kind, another asset's class.
@property (nonatomic, readonly, nullable) EquipmentClass *lb_class;
// A row for each of its class's attributes, by name; then for each value it
// has of another (its class was changed since).
@property (nonatomic, readonly) NSArray<LBAssetDetail *> *lb_details;
@end

@interface EquipmentClass (LBAssetDetails)
// An attribute its assets are described by from now on, in the unit: kept
// for good, and everyone's (docs/CSDP.md, Permissions). NO, and why: no
// name or unit, or it has one of the name. Nothing saved.
- (BOOL)lb_addAttribute:(nullable NSString *)name unit:(nullable NSString *)unit error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
