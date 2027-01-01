#import "LBAssetDetails.h"
#import "LBAssets.h"
#import "LBProcedures.h"
#import "AssetRating+CoreDataClass.h"
#import "ClassAttributeUnit+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"
#import "VehicleKind+CoreDataClass.h"

@implementation LBAssetDetail

- (instancetype)initWithAsset:(Asset *)asset name:(NSString *)name unit:(NSString *)unit {
    if ((self = [super init])) {
        _asset = asset;
        _name = [name copy];
        _unit = [unit copy] ?: @"";
    }
    return self;
}

- (AssetRating *)rating {
    for (AssetRating *rating in _asset.assetRatings) {
        if (!rating.isDeleted && [rating.classAttribute isEqualToString:_name]) return rating;
    }
    return nil;
}

- (NSDecimalNumber *)value {
    return [self rating].rating;
}

- (void)setValue:(NSDecimalNumber *)value {
    AssetRating *rating = [self rating];
    if (!value) {
        rating.asset = nil;
        if (rating) [_asset.managedObjectContext deleteObject:rating];
        return;
    }
    if (!rating) {
        rating = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([AssetRating class])
                                               inManagedObjectContext:_asset.managedObjectContext];
        rating.id = [NSUUID UUID];
        rating.classAttribute = _name;
        rating.asset = _asset;
    }
    if (![rating.rating isEqual:value]) rating.rating = value;
}

- (NSString *)lbText {
    NSDecimalNumber *value = self.value;
    if (!value) return @"";
    NSString *number = [NSNumberFormatter localizedStringFromNumber:value numberStyle:NSNumberFormatterDecimalStyle];
    return _unit.length ? [NSString stringWithFormat:@"%@ %@", number, _unit] : number;
}

@end

@implementation Asset (LBAssetDetails)

- (EquipmentClass *)lb_class {
    return self.lb_isVehicle ? ((Vehicle *)self).kind : self.equipmentClass;
}

- (NSArray<LBAssetDetail *> *)lb_details {
    NSArray *byName = @[ [NSSortDescriptor sortDescriptorWithKey:@"classAttribute" ascending:YES selector:@selector(localizedStandardCompare:)] ];
    NSMutableArray<LBAssetDetail *> *details = [NSMutableArray array];
    NSMutableSet<NSString *> *named = [NSMutableSet set];
    for (ClassAttributeUnit *attribute in [self.lb_class.classAttributeUnits sortedArrayUsingDescriptors:byName]) {
        if (attribute.isDeleted || !attribute.classAttribute.length || [named containsObject:attribute.classAttribute]) continue;
        [named addObject:attribute.classAttribute];
        [details addObject:[[LBAssetDetail alloc] initWithAsset:self name:attribute.classAttribute unit:attribute.attributeUnit]];
    }
    for (AssetRating *rating in [self.assetRatings sortedArrayUsingDescriptors:byName]) {
        if (rating.isDeleted || !rating.classAttribute.length || [named containsObject:rating.classAttribute]) continue;
        [named addObject:rating.classAttribute];
        [details addObject:[[LBAssetDetail alloc] initWithAsset:self name:rating.classAttribute unit:nil]];
    }
    return details;
}

@end

@implementation EquipmentClass (LBAssetDetails)

- (BOOL)lb_addAttribute:(NSString *)name unit:(NSString *)unit error:(NSError **)error {
    NSCharacterSet *spaces = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *called = [name stringByTrimmingCharactersInSet:spaces], *in = [unit stringByTrimmingCharactersInSet:spaces];
    if (!called.length) return LBFail(error, @"Give the detail a name, as “Rated power”.");
    if (!in.length) return LBFail(error, @"Say what it is measured in, as “kW”.");
    for (ClassAttributeUnit *each in self.classAttributeUnits) {
        if (!each.isDeleted && [each.classAttribute caseInsensitiveCompare:called] == NSOrderedSame) {
            return LBFail(error, [NSString stringWithFormat:@"A %@ has “%@” already, in %@.", self.name, each.classAttribute, each.attributeUnit]);
        }
    }
    ClassAttributeUnit *attribute = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([ClassAttributeUnit class])
                                                                  inManagedObjectContext:self.managedObjectContext];
    attribute.id = [NSUUID UUID];
    attribute.classAttribute = called;
    attribute.attributeUnit = in;
    attribute.equipmentClass = self;
    return YES;
}

@end
