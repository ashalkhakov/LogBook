// Work asked for, on the phone (docs/MAINTENANCE.md, On the phone): asked by
// whoever drives the asset, decided by its owner (Shared/LBWorkRequests.h).
//
//   LBRequestsViewController    the requests on the assets chosen, to be
//                               decided, answered or all; + asks for work
//   LBRequestViewController     a request: what it says, and Make Work
//                               Order, Turn Down or Ask Again where it is
//                               the user's to decide; its order, shown
//   LBNewRequestViewController  New Request: the asset, what, how soon, a
//                               note (the model's form RequestWork)

#pragma once
#import <UIKit/UIKit.h>
#import "LBiOSControllers.h"

@class WorkRequest, Asset, Service, LBFormRows;

NS_ASSUME_NONNULL_BEGIN

@interface LBRequestsViewController : UITableViewController
- (instancetype)initWithPhone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
// Which are listed (LBRequestFilter): the segments above the list.
@property (nonatomic) NSInteger filter;
@property (nonatomic, readonly, copy) NSArray<WorkRequest *> *requests;
// "Mirror cracked — Golf · High · Open", as each row says it.
- (NSArray<NSString *> *)shownRows;
- (void)reload;
- (IBAction)newRequest:(nullable id)sender;
// A request's page shown (a row tapped).
- (UIViewController *)showRequest:(WorkRequest *)request;
@end

@interface LBRequestViewController : UITableViewController
- (instancetype)initWithRequest:(WorkRequest *)request phone:(LBPhone *)phone NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, readonly) WorkRequest *request;
// "Asset: Golf", "Priority: High"…, then what it offers.
- (NSArray<NSString *> *)shownRows;
// Make Work Order: a draft of it, saved, its page shown with Plan over it;
// nil where it was refused (said).
- (nullable UIViewController *)makeWorkOrder:(nullable id)sender;
- (void)turnDown:(nullable id)sender;
- (void)askAgain:(nullable id)sender;
@end

@interface LBNewRequestViewController : UITableViewController <UITextFieldDelegate>
- (instancetype)initWithPhone:(LBPhone *)phone asset:(nullable Asset *)asset NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibName bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
@property (nonatomic, strong, nullable) Asset *asset;
@property (nonatomic, copy) NSString *what;
@property (nonatomic, copy) NSString *priority;
@property (nonatomic, copy) NSString *note;
@property (nonatomic, readonly) LBFormRows *formRows;
// Ask: saved; the block given it. nil where refused, said at its fields.
@property (nonatomic, copy, nullable) void (^asked)(WorkRequest *request);
- (nullable WorkRequest *)ask:(nullable id)sender;
// The same; why it was refused, every reason.
- (nullable WorkRequest *)askWithProblems:(NSArray<NSString *> *_Nullable *_Nullable)problems;
@end

// New Request's form over the controller, in a navigation bar of its own.
FOUNDATION_EXPORT void LBPresentNewRequest(UIViewController *over, LBPhone *phone, Asset *_Nullable asset, void (^_Nullable asked)(WorkRequest *request));

NS_ASSUME_NONNULL_END
