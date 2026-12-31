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

/* The thing's action at the server, once it has what is here. */
- (BOOL)call:(NSString *)action of:(NSManagedObject *)thing with:(NSDictionary *)parameters error:(NSError **)error {
    if (!_store.serviceRoot) {
        if (error) *error = LBServerError(@"Labels are the server's to print and move: this logbook has none.", 0);
        return NO;
    }
    NSString *path = [NSString stringWithFormat:@"%@(%@)/Default.%@", thing.entity.userInfo[@"OData.entitySet"],
                                                [[thing valueForKey:@"id"] UUIDString].lowercaseString, action];
    NSError *failure = nil;
    if (![_store syncAndWait:&failure]) {
        if (error) *error = LBServerError([NSString stringWithFormat:@"Labels are the server's to print and move, and it cannot be reached now. %@",
                                                                     failure.localizedDescription ?: @""], 0);
        return NO;
    }
    NSURL *root = _store.serviceRoot;
    if (![root.absoluteString hasSuffix:@"/"]) root = [NSURL URLWithString:[root.absoluteString stringByAppendingString:@"/"]];
    return [[[LBServerCalls alloc] initWithSignIn:_store.signIn] post:parameters to:[NSURL URLWithString:path relativeToURL:root] error:error] != nil;
}

- (BOOL)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer error:(NSError **)error {
    NSMutableArray *locations = [NSMutableArray array], *units = [NSMutableArray array], *places = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in things) {
        [thing lb_isPrintedOn:printer];
        [[thing isKindOfClass:[Location class]] ? locations : [thing isKindOfClass:[StockUnit class]] ? units : places addObject:thing.id.UUIDString.lowercaseString];
    }
    if (_store.context.hasChanges && ![_store save:error]) return NO;
    if (![self call:@"PrintLabels" of:printer with:@{ @"Locations" : locations, @"Units" : units, @"Places" : places } error:error]) return NO;
    /* Printed, whether or not this is heard of now: the next sync's. */
    [_store syncAndWait:NULL];
    return YES;
}

- (BOOL)giveCode:(NSString *)code to:(NSManagedObject<LBLabelled> *)thing moving:(BOOL)moving
          usedBy:(NSManagedObject<LBLabelled> **)had error:(NSError **)error {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSManagedObject<LBLabelled> *on = (NSManagedObject<LBLabelled> *)[LBTags thingTagged:read inContext:thing.managedObjectContext];
    if (had) *had = on == thing ? nil : on;
    if (on == thing) return YES;
    if (!on) {
        if (LBGiveCode(thing, read, error) && [_store save:error]) return YES;
        [_store.context rollback];
        return NO;
    }
    if (!moving) {
        if (error) *error = LBServerError([NSString stringWithFormat:@"The code %@ is on %@ already.", read, on.lb_labelTitle], 0);
        return NO;
    }
    if (![self call:@"TakeCode" of:thing with:@{ @"Code" : read, @"From" : on.id.UUIDString.lowercaseString } error:error]) return NO;
    [_store syncAndWait:NULL];
    return YES;
}

- (BOOL)testPrinter:(Printer *)printer error:(NSError **)error {
    return [self call:@"TestPrint" of:printer with:@{} error:error];
}

@end
