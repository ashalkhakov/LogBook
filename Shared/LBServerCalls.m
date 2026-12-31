#import "LBServerCalls.h"
#import <ODataSync/ODataSignIn.h>

NSString *const LBServerErrorDomain = @"LBServer";

NSError *LBServerError(NSString *message, NSInteger status) {
    return [NSError errorWithDomain:LBServerErrorDomain code:status userInfo:@{ NSLocalizedDescriptionKey : message }];
}

@implementation LBServerCalls {
    ODataSignIn *_signIn;
}

- (instancetype)initWithSignIn:(ODataSignIn *)signIn {
    if ((self = [super init])) _signIn = signIn;
    return self;
}

/* The request sent, signed in where the store is (the sign-in's access
   token as a bearer: refreshed, and sent again, once the server refuses
   it), and its answer awaited. ODataSignIn's -send: is its own way to the
   identity provider, and signs nothing. */
- (NSData *)send:(NSMutableURLRequest *)request error:(NSError **)error {
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    __block NSData *data = nil;
    __block NSHTTPURLResponse *response = nil;
    __block NSError *failure = nil;
    __block BOOL done = NO;
    ODataSignIn *signIn = _signIn.isSignedIn && _signIn.kind == ODataSignInOpenID ? _signIn : nil;
    /* Off the main thread: a refresh asks the identity provider, waited for. */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (int attempt = 0; attempt < 2; attempt++) {
            NSString *token = signIn ? [signIn accessTokenForAuthorization:nil refresh:attempt > 0] : nil;
            if (token.length) [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
            dispatch_semaphore_t answered = dispatch_semaphore_create(0);
            [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                data = d;
                response = [r isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)r : nil;
                failure = e;
                dispatch_semaphore_signal(answered);
            }] resume];
            dispatch_semaphore_wait(answered, DISPATCH_TIME_FOREVER);
            if (!signIn || response.statusCode != 401) break;
        }
        done = YES;
    });
    while (!done) [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    if (failure || response.statusCode >= 400) {
        NSDictionary *body = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSString *said = [body isKindOfClass:[NSDictionary class]] ? body[@"error"][@"message"] : nil;
        if (error) *error = failure ?: LBServerError(said ?: [NSString stringWithFormat:@"The server answered %ld.", (long)response.statusCode],
                                                    response.statusCode);
        return nil;
    }
    return data ?: [NSData data];
}

- (NSData *)post:(NSDictionary *)body to:(NSURL *)url error:(NSError **)error {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:error];
    return request.HTTPBody ? [self send:request error:error] : nil;
}

+ (BOOL)isUnreachable:(NSError *)error {
    if ([error.domain isEqualToString:NSURLErrorDomain]) return YES;
    return [error.domain isEqualToString:LBServerErrorDomain] && (error.code == 0 || error.code >= 500);
}

@end
