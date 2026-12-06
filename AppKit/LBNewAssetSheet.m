#import "LBNewAssetSheet.h"
#import "LBProcedures.h"
#import "LBStockDisplay.h"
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
    return [EquipmentClass lb_namesOfVehicles:vehicles inContext:self.context];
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
    return [[DistanceUnit lb_codesOf:nil inContext:self.context] arrayByAddingObject:LBNoMeter];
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
    self.meter = _windowController.store.user.lb_distanceUnit.code ?: @"km";
    [_windowController.window beginSheet:_panel completionHandler:nil];
}

- (void)endWith:(Asset *)asset {
    [_windowController.window endSheet:_panel];
    [_panel orderOut:nil];
    void (^completion)(Asset *) = _completion;
    _completion = nil;
    if (completion) completion(asset);
}

- (IBAction)addAsset:(id)sender {
    if (![_panel makeFirstResponder:nil]) return;
    NSString *name = [self.name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!name.length) {
        self.problem = @"Name it: what it is called in your logbook.";
        return;
    }
    NSError *error = nil;
    BOOL noMeter = [self.meter isEqualToString:LBNoMeter];
    DistanceUnit *meter = noMeter ? nil : [DistanceUnit lb_withCode:self.meter inContext:self.context];
    Asset *asset = [_windowController.store.user lb_newAssetNamed:name vehicle:self.isVehicle make:self.make model:self.model serial:self.serial
                                                         acquired:LBLocalDay(self.acquiredOn ?: [NSDate date]) price:self.price
                                                         currency:self.currency seller:self.seller kind:self.kind year:self.year
                                                             fuel:self.fuel meter:meter noMeter:noMeter reading:self.reading error:&error];
    if (!asset) {
        self.problem = error.localizedDescription ?: @"It was not made.";
        return;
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
