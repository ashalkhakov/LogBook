// Locations and labels on the phone (docs/STOCK.md, Labels), reached from
// Stock's Overview: the catalog's locations, one's page (what it holds, its
// code, its label printed), and the labels printed and not stuck on yet,
// each ticked off by scanning it where it now is. The server prints; the
// phone asks it (LBPrinting.h).

#pragma once
#import <UIKit/UIKit.h>
#import "LBStockPhone.h"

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
FOUNDATION_EXPORT void LBPrintLabel(UIViewController *over, UITableViewCell *_Nullable cell, LBStockPhone *phone,
                                    NSManagedObject<LBLabelled> *thing, void (^done)(void));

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
// A code on it already, read off it: kept as its own, saved.
- (BOOL)takeCode:(NSString *)code problems:(NSArray<NSString *> *_Nullable *_Nullable)problems;
@end

@interface LBStockLabelsViewController : UITableViewController
- (instancetype)initWithStockPhone:(LBStockPhone *)phone NS_DESIGNATED_INITIALIZER;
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
