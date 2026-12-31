#import "LBPrinting.h"
#import "LBLocalStore.h"
#import "LBServerCalls.h"

@implementation LBPrinting {
    LBLocalStore *_store;
}

- (instancetype)initWithStore:(LBLocalStore *)store {
    if ((self = [super init])) _store = store;
    return self;
}

/* The printer's action at the server, once it has what is here. */
- (BOOL)call:(NSString *)action of:(Printer *)printer with:(NSDictionary *)parameters error:(NSError **)error {
    if (!_store.serviceRoot) {
        if (error) *error = LBServerError(@"Labels are printed by the server: this logbook has none.", 0);
        return NO;
    }
    NSString *path = [NSString stringWithFormat:@"Printers(%@)/Default.%@", printer.id.UUIDString.lowercaseString, action];
    NSError *failure = nil;
    if (![_store syncAndWait:&failure]) {
        if (error) *error = LBServerError([NSString stringWithFormat:@"Labels are printed by the server, and it cannot be reached now. %@",
                                                                     failure.localizedDescription ?: @""], 0);
        return NO;
    }
    NSURL *root = _store.serviceRoot;
    if (![root.absoluteString hasSuffix:@"/"]) root = [NSURL URLWithString:[root.absoluteString stringByAppendingString:@"/"]];
    return [[[LBServerCalls alloc] initWithSignIn:_store.signIn] post:parameters to:[NSURL URLWithString:path relativeToURL:root] error:error] != nil;
}

- (BOOL)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer error:(NSError **)error {
    NSMutableArray *locations = [NSMutableArray array], *units = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in things) {
        [[thing isKindOfClass:[Location class]] ? locations : units addObject:thing.id.UUIDString.lowercaseString];
    }
    if (![self call:@"PrintLabels" of:printer with:@{ @"Locations" : locations, @"Units" : units } error:error]) return NO;
    /* Printed, whether or not this is heard of now: the next sync's. */
    [_store syncAndWait:NULL];
    return YES;
}

- (BOOL)testPrinter:(Printer *)printer error:(NSError **)error {
    return [self call:@"TestPrint" of:printer with:@{} error:error];
}

@end
