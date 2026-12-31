// A crew's work on the phone (docs/MAINTENANCE.md, On the phone): its areas,
// its jobs, and the labels it scans.
//
//   LBAreasViewController  the user's areas (the places their crews cover,
//                          those they oversee or keep), each with its assets
//                          and open orders; the open work at those places;
//                          the open jobs of their assets; a place chosen
//                          shows its assets' work orders, its (i) its page;
//                          the labels to stick on; Scan reads a label
//   LBPlaceViewController  a place: its code and its label (LBLabelsPhone.h),
//                          the assets in it, the open work there
//   LBJobViewController    a job: when, by whom, and its orders as a
//                          checklist, each ticked once done; Scan opens the
//                          order of the asset whose label it reads
//   LBScanViewController   the camera, reading a QR code: the text it holds
//
// Work Orders' Areas shows the first; the app opens on it where the user
// has areas.

#pragma once
#import <UIKit/UIKit.h>
#import "LBiOSControllers.h"

@class FunctionalLocation, Job, Service;

NS_ASSUME_NONNULL_BEGIN

@interface LBAreasViewController : UITableViewController
- (instancetype)initWithPhone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSArray<FunctionalLocation *> *places;
@property (nonatomic, readonly, copy) NSArray<Job *> *jobs;
// The open work orders at the user's areas, on no one asset.
@property (nonatomic, readonly, copy) NSArray<Service *> *placeWork;
// "Leipzig yard — 2 assets · 1 open order" (its assets' orders and the work
// at it and within it), then "Work: Sweep the yard — Leipzig yard ·
// Planned", then "Job: Oil service — 12/10/26 · 0 of 2 done".
- (NSArray<NSString *> *)shownRows;
- (void)reload;
// A place chosen (a row tapped): its assets chosen, Work Orders shown.
- (void)choosePlace:(FunctionalLocation *)place;
// A work order's page shown (a row of Work at Places tapped).
- (UIViewController *)showOrder:(Service *)order;
// A job's page shown (a row tapped).
- (UIViewController *)showJob:(Job *)job;
// Scan: the camera over the screen; what it reads, -scanned:.
- (IBAction)scan:(nullable id)sender;
// A place's page shown (its (i) tapped, its label scanned).
- (UIViewController *)showPlace:(FunctionalLocation *)place;
// A tag read: a place's, its page; an asset's, its order in an open job,
// shown, else its work orders. nil, and said, where neither has the tag.
- (nullable UIViewController *)scanned:(NSString *)tag;
@property (nonatomic, readonly, copy, nullable) NSString *lastSaid;
@end

@interface LBPlaceViewController : UITableViewController
- (instancetype)initWithPlace:(FunctionalLocation *)place phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly) FunctionalLocation *place;
// "Where: Leipzig yard / Generator room", "Code: PL-1A2B3C4D", "Label: To
// stick on", then its assets' names, then its open work's titles.
- (NSArray<NSString *> *)shownRows;
@end

@interface LBJobViewController : UITableViewController
- (instancetype)initWithJob:(Job *)job phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly) Job *job;
// "Planned for: 12/10/26", …, then "✓ Golf — Leipzig yard / Generator room · Done".
- (NSArray<NSString *> *)shownRows;
// An order's page shown (a row tapped).
- (UIViewController *)showOrder:(Service *)order;
- (IBAction)scan:(nullable id)sender;
// A tag read: its asset's order in the job, shown; nil, and said, where
// the job has none.
- (nullable UIViewController *)scanned:(NSString *)tag;
// What was said last (a tag of no asset, or of none in the job).
@property (nonatomic, readonly, copy, nullable) NSString *lastSaid;
@end

// The camera over the controller; what it reads (a QR code, a bar code),
// handed on once it is gone.
FOUNDATION_EXPORT void LBPresentScanner(UIViewController *over, void (^read)(NSString *text));

@interface LBScanViewController : UIViewController
// The camera's view; the completion called once with what a code holds,
// or nil for Cancel.
- (instancetype)initWithCompletion:(void (^)(NSString *_Nullable text))completion NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
// What a code read, as the camera's output calls it.
- (void)read:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
