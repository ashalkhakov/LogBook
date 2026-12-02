#import "LBNewAssetSheet.h"
#import "LBMainWindowController.h"
#import "LBStore.h"
#import "LBAssets.h"
#import "LBDisplay.h"
#import "DistanceUnit+CoreDataClass.h"
#import "EquipmentClass+CoreDataClass.h"
#import "VehicleKind+CoreDataClass.h"

NSString * const LBNoMeter = @"None";

@implementation LBNewAssetSheet {
    __weak LBMainWindowController *_windowController;
    void (^_completion)(Asset *);
    NSArray *_topLevel;
}

- (instancetype)initWithWindowController:(LBMainWindowController *)windowController {
    if ((self = [super init])) {
        _windowController = windowController;
        _problem = @"";
        NSNib *nib = [[NSNib alloc] initWithNibNamed:@"NewAsset" bundle:[NSBundle bundleForClass:[LBNewAssetSheet class]]];
        NSArray *objects = nil;
        [nib instantiateWithOwner:self topLevelObjects:&objects];
        _topLevel = objects;
    }
    return self;
}

- (NSManagedObjectContext *)context {
    return _windowController.context;
}

/* The classes of the context: vehicle kinds or the others. */
- (NSArray<NSString *> *)classNamesVehicles:(BOOL)vehicles {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([EquipmentClass class])];
    NSMutableArray *names = [NSMutableArray array];
    for (EquipmentClass *each in [self.context executeFetchRequest:fetch error:NULL]) {
        if (each.name && [each isKindOfClass:[VehicleKind class]] == vehicles) [names addObject:each.name];
    }
    return [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

- (NSArray<NSString *> *)kinds {
    /* The vehicle kinds in the order the vehicle's own Kind pop-up has them. */
    NSMutableArray *kinds = [NSMutableArray array];
    NSArray *vehicleKinds = [self classNamesVehicles:YES];
    for (NSString *name in _windowController.vehicleKinds) {
        if ([vehicleKinds containsObject:name]) [kinds addObject:name];
    }
    [kinds addObjectsFromArray:[self classNamesVehicles:NO]];
    return kinds;
}

+ (NSSet *)keyPathsForValuesAffectingIsVehicle {
    return [NSSet setWithObject:@"kind"];
}

- (BOOL)isVehicle {
    return [_windowController.vehicleKinds containsObject:self.kind ?: @""] && [[self classNamesVehicles:YES] containsObject:self.kind];
}

+ (NSSet *)keyPathsForValuesAffectingIsMetered {
    return [NSSet setWithObject:@"meter"];
}

- (BOOL)isMetered {
    return ![self.meter isEqualToString:LBNoMeter];
}

- (NSArray<NSString *> *)fuels {
    /* The common ones, as the logbook's own vehicles say them; any other
       typed. */
    return @[ @"Petrol", @"Diesel", @"Electricity", @"LPG", @"CNG", @"Hydrogen" ];
}

- (NSArray<NSString *> *)meters {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([DistanceUnit class])];
    fetch.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:@"dimension" ascending:YES],
                               [NSSortDescriptor sortDescriptorWithKey:@"code" ascending:YES] ];
    NSMutableArray *codes = [NSMutableArray array];
    for (DistanceUnit *unit in [self.context executeFetchRequest:fetch error:NULL]) {
        if (unit.code) [codes addObject:unit.code];
    }
    [codes addObject:LBNoMeter];
    return codes;
}

- (void)beginWithCompletion:(void (^)(Asset *))completion {
    _completion = [completion copy];
    User *user = _windowController.store.user;
    self.name = nil;
    self.make = nil;
    self.model = nil;
    self.serial = nil;
    self.year = nil;
    self.fuel = nil;
    self.reading = nil;
    self.price = nil;
    self.seller = nil;
    self.problem = @"";
    self.kind = [self.kinds containsObject:@"Car"] ? @"Car" : self.kinds.firstObject;
    self.acquiredOn = [NSDate date];
    self.currency = user.lbCurrency;
    self.meter = [_windowController distanceUnit].code ?: @"km";
    [_windowController.window beginSheet:_panel completionHandler:nil];
}

- (void)endWith:(Asset *)asset {
    [_windowController.window endSheet:_panel];
    [_panel orderOut:nil];
    void (^completion)(Asset *) = _completion;
    _completion = nil;
    if (completion) completion(asset);
}

/* The day the user means, in the model's terms: midnight UTC of the day
   the field shows here. */
static NSDate *LBModelDayOf(NSDate *date) {
    NSDateComponents *day = [[NSCalendar currentCalendar] components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                            fromDate:date];
    NSCalendar *utc = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    return [utc dateFromComponents:day];
}

- (IBAction)addAsset:(id)sender {
    if (![_panel makeFirstResponder:nil]) return;
    NSString *name = [self.name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!name.length) {
        self.problem = @"Name it: what it is called in your logbook.";
        return;
    }
    User *user = _windowController.store.user;
    BOOL vehicle = self.isVehicle;
    NSString *make = self.make.length ? self.make : nil, *model = self.model.length ? self.model : nil;
    NSDate *day = LBModelDayOf(self.acquiredOn ?: [NSDate date]);
    NSError *error = nil;
    Class cls = vehicle ? [Vehicle class] : [Asset class];
    /* Its product by its make and model, so that it follows the product's
       plan; one of its own where neither is said. */
    Asset *asset = make || model ? LBMakeAsset(cls, user, make ?: @"", model ?: name, self.serial.length ? self.serial : nil, day,
                                               self.price, self.price ? self.currency : nil, self.seller.length ? self.seller : nil, &error)
                                 : LBMakeNewAsset(cls, user, name, day, &error);
    if (asset && !make && !model && self.serial.length) asset.lb_serial = self.serial;
    if (!asset) {
        self.problem = error.localizedDescription ?: @"It was not made.";
        return;
    }
    asset.vehicleName = name;
    NSString *kind = [self.kind stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    /* A class of no asset yet, typed: made, a class of the taxonomy. */
    if (kind.length && !vehicle && ![self.kinds containsObject:kind]) {
        EquipmentClass *made = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([EquipmentClass class])
                                                             inManagedObjectContext:self.context];
        made.name = kind;
    }
    asset.lb_kind = kind;
    if (vehicle && self.year) ((Vehicle *)asset).manufactureYear = self.year.intValue;
    if (self.fuel.length) asset.fuel = self.fuel;
    if ([self.meter isEqualToString:LBNoMeter]) {
        asset.lb_hasNoMeter = YES;
    } else {
        NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([DistanceUnit class])];
        fetch.predicate = [NSPredicate predicateWithFormat:@"code == %@", self.meter];
        asset.meterUnit = [[self.context executeFetchRequest:fetch error:NULL] firstObject] ?: asset.meterUnit;
        if (self.reading) {
            asset.purchaseMileageQuantity = self.reading;
            asset.purchaseMileageDistanceUnit = asset.meterUnit;
        }
    }
    if (![_windowController.store save:&error]) {
        [self.context rollback];
        self.problem = error.localizedDescription ?: @"It was not saved.";
        return;
    }
    [self endWith:asset];
}

- (IBAction)dismissNewAsset:(id)sender {
    [self endWith:nil];
}

@end
