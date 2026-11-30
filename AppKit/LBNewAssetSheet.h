// New Asset… (NewAsset.xib; docs/CSDP.md, A unit that is an asset): the
// shortcut that adds an asset in one go, a sheet over the main window.
// What it is (a vehicle's kind, or another asset's equipment class; a
// class typed is made), its name, make, model, year (a vehicle's), fuel
// and serial; when it was
// acquired, for how much, from whom; what its meter counts in, or that it
// has none, and what it read then. Add makes it as
// Stock does (LBMakeAsset): its product (found by its make and model, so
// that it follows the product's maintenance plan, or made), a unit of it,
// bought (or come in, where its price is not said) and put in service;
// then saved, chosen in the sidebar. Cancel (and Escape): nothing made.

#import <Cocoa/Cocoa.h>

@class LBMainWindowController, Asset;

NS_ASSUME_NONNULL_BEGIN

@interface LBNewAssetSheet : NSObject

- (instancetype)initWithWindowController:(LBMainWindowController *)windowController;

// The sheet shown over the window; the asset made, once added and saved
// (nil: cancelled).
- (void)beginWithCompletion:(void (^)(Asset *_Nullable asset))completion;

@property (nonatomic, strong) IBOutlet NSWindow *panel;

// What the sheet's fields show and set.
@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, copy, nullable) NSString *kind;
@property (nonatomic, copy, nullable) NSString *make;
@property (nonatomic, copy, nullable) NSString *model;
@property (nonatomic, copy, nullable) NSNumber *year;
@property (nonatomic, copy, nullable) NSString *fuel;
@property (nonatomic, copy, nullable) NSString *serial;
@property (nonatomic, copy, nullable) NSDate *acquiredOn;
@property (nonatomic, copy, nullable) NSDecimalNumber *price;
@property (nonatomic, copy, nullable) NSString *currency;
@property (nonatomic, copy, nullable) NSString *seller;
@property (nonatomic, copy, nullable) NSString *meter;
// What its meter read when it was acquired, in the meter's unit: what a
// plan by usage is counted from.
@property (nonatomic, copy, nullable) NSDecimalNumber *reading;
// Whether the kind is a vehicle's: its Year shown only then. Whether it has
// a meter: its reading then shown only so.
@property (nonatomic, readonly) BOOL isVehicle;
@property (nonatomic, readonly) BOOL isMetered;
// Why the last Add was refused; empty while none was.
@property (nonatomic, copy) NSString *problem;

// Its Kind pop-up's: the vehicle kinds, then the store's other equipment
// classes. Its Meter pop-up's: the units a meter counts in, then None.
@property (nonatomic, readonly, copy) NSArray<NSString *> *kinds;
@property (nonatomic, readonly, copy) NSArray<NSString *> *meters;
// Its Fuel box's: the common fuels (any other is typed).
@property (nonatomic, readonly, copy) NSArray<NSString *> *fuels;

- (IBAction)addAsset:(nullable id)sender;
- (IBAction)dismissNewAsset:(nullable id)sender;

@end

// What the Meter pop-up says of an asset with none.
FOUNDATION_EXPORT NSString * const LBNoMeter;

NS_ASSUME_NONNULL_END
