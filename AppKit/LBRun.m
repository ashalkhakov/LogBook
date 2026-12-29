#import "LBRun.h"
#import "LBSignIn.h"

NSURL *LBRunRoot;
NSNotificationName const LBLogbookDidOpenNotification = @"LBLogbookDidOpenNotification";
NSNotificationName const LBLogbookDidNotOpenNotification = @"LBLogbookDidNotOpenNotification";
NSString *const LBRunErrorKey = @"LBRunError";

void LBRunBegin(NSURL *root) {
    LBRunRoot = root;
    LBSignInKeepNothing();
}

void LBSetDefault(NSString *key, id value) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (!LBRunRoot) {
        if (value) [defaults setObject:value forKey:key];
        else [defaults removeObjectForKey:key];
        return;
    }
    NSMutableDictionary *run = [[defaults volatileDomainForName:NSArgumentDomain] mutableCopy] ?: [NSMutableDictionary dictionary];
    /* Removed, it is hidden: what the user's own defaults have must not
       show through to the run. */
    run[key] = value ?: @"";
    [defaults removeVolatileDomainForName:NSArgumentDomain];
    [defaults setVolatileDomain:run forName:NSArgumentDomain];
}
