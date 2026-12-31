// Locations and labels on the phone (docs/STOCK.md, Labels), reached from
// Stock's Overview: the catalog's locations, one's page (what it holds, its
// code, its label printed), and the labels printed and not stuck on yet,
// each ticked off by scanning it where it now is. The server prints; the
// phone asks it (LBPrinting.h). An asset's and a place's label are the same
// (LBAreasPhone.h; the Asset tab).

#pragma once
#import <UIKit/UIKit.h>
#import "LBLabels.h"

@class LBStockPhone, LBLocalStore;

NS_ASSUME_NONNULL_BEGIN

// The objects' titles offered in a sheet over the cell; the one chosen
// given. Places (locations, what a count may be of): a location's label
// may be scanned for it instead.
FOUNDATION_EXPORT void LBOfferChoices(UIViewController *over, UITableViewCell *_Nullable cell, NSString *title, NSArray *objects,
                                      void (^chosen)(id object));
FOUNDATION_EXPORT void LBOfferPlaces(UIViewController *over, UITableViewCell *_Nullable cell, NSString *title, NSArray *places,
                                     LBStockPhone *phone, void (^chosen)(id place));
// The thing's label printed: on the catalog's printer, chosen where it has
// several; what came of it said, then done.
FOUNDATION_EXPORT void LBPrintLabel(UIViewController *over, UITableViewCell *_Nullable cell, LBLocalStore *store,
                                    NSManagedObject<LBLabelled> *thing, void (^done)(void));
// A code already on the thing scanned, and given to it: asked first where
// it is on something else (it moves); what was refused said, then done.
FOUNDATION_EXPORT void LBScanCodeOnto(UIViewController *over, LBLocalStore *store, NSManagedObject<LBLabelled> *thing, void (^done)(void));

// A thing's code and label, title and value, as its page's rows; what its
// page says under Print Label and Scan the Code on It.
FOUNDATION_EXPORT NSArray<NSArray<NSString *> *> *LBLabelFacts(NSManagedObject<LBLabelled> *thing);
FOUNDATION_EXPORT NSString * const LBLabelNote;

// A thing's label: what it is of, its code, printed or not; print it, or
// scan the code on it. An asset's (its unit's), from its page.
@interface LBLabelViewController : UITableViewController
- (instancetype)initWithThing:(NSManagedObject<LBLabelled> *)thing store:(LBLocalStore *)store NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// "Label of: Family Golf", "Code: LB-1A2B3C4D", "Label: To stick on"
- (NSArray<NSString *> *)shownRows;
@end

@interface LBStockLocationsViewController : UITableViewController
- (instancetype)initWithStockPhone:(LBStockPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// "Main / Shelf A: To stick on"
- (NSArray<NSString *> *)shownRows;
@end

@interface LBStockLocationViewController : UITableViewController
- (instancetype)initWithLocation:(Location *)location phone:(LBStockPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly) Location *location;
// "Where: Main / Shelf A", "Code: LC-1A2B3C4D", "Label: To stick on"; what
// it holds: "Bolt: 5".
- (NSArray<NSString *> *)shownRows;
- (NSArray<NSString *> *)heldRows;
@end

@interface LBStockLabelsViewController : UITableViewController
// Those the block gives, asked again as the store changes: a catalog's in
// stock, everything's in maintenance.
- (instancetype)initWithStore:(LBLocalStore *)store labels:(NSArray<Label *> *(^)(void))labels NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStockPhone:(LBStockPhone *)phone;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// "Shelf A: LC-1A2B3C4D"
- (NSArray<NSString *> *)shownRows;
// The camera, again after each label read while any are left.
- (IBAction)scan:(nullable id)sender;
// The label of that code, stuck on: off the list. NO, said (lastSaid):
// none of those.
- (BOOL)scanned:(NSString *)code;
@property (nonatomic, readonly, copy, nullable) NSString *lastSaid;
@end

NS_ASSUME_NONNULL_END
