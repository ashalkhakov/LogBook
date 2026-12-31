// The server's services asked beside the sync: its processes' tasks
// (LBTasks.h), its printing (LBPrinting.h). A request sent signed in as the
// logbook is, its answer waited for, the run loop turning meanwhile; what
// the server refuses said in its own words. Foundation only.

#import <Foundation/Foundation.h>

@class ODataSignIn;

NS_ASSUME_NONNULL_BEGIN

// Its code the server's status (0: none, the request not answered).
FOUNDATION_EXPORT NSString *const LBServerErrorDomain;
FOUNDATION_EXPORT NSError *LBServerError(NSString *message, NSInteger status);

@interface LBServerCalls : NSObject

- (instancetype)initWithSignIn:(nullable ODataSignIn *)signIn;
// The answer's body (empty where it has none); nil, and why.
- (nullable NSData *)send:(NSMutableURLRequest *)request error:(NSError **)error;
// The object posted to the URL, as JSON.
- (nullable NSData *)post:(NSDictionary *)body to:(NSURL *)url error:(NSError **)error;
// Whether the server could not be reached (no answer, or a 5xx), rather
// than refusing.
+ (BOOL)isUnreachable:(nullable NSError *)error;

@end

NS_ASSUME_NONNULL_END
