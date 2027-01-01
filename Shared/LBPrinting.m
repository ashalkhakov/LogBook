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

/* What is here at the server, which is to act on it. */
- (BOOL)sendWhatIsHere:(NSError **)error {
    if (!_store.serviceRoot) {
        if (error) *error = LBServerError(@"Labels and codes are the server's to give: this logbook has none.", 0);
        return NO;
    }
    NSError *failure = nil;
    if ([_store syncAndWait:&failure]) return YES;
    if (error) *error = LBServerError([NSString stringWithFormat:@"Labels and codes are the server's to give, and it cannot be reached now. %@",
                                                                 failure.localizedDescription ?: @""], 0);
    return NO;
}

/* The thing's action at the server. */
- (BOOL)post:(NSString *)action of:(NSManagedObject *)thing with:(NSDictionary *)parameters error:(NSError **)error {
    NSString *path = [NSString stringWithFormat:@"%@(%@)/Default.%@", thing.entity.userInfo[@"OData.entitySet"],
                                                [[thing valueForKey:@"id"] UUIDString].lowercaseString, action];
    NSURL *root = _store.serviceRoot;
    if (![root.absoluteString hasSuffix:@"/"]) root = [NSURL URLWithString:[root.absoluteString stringByAppendingString:@"/"]];
    return [[[LBServerCalls alloc] initWithSignIn:_store.signIn] post:parameters to:[NSURL URLWithString:path relativeToURL:root] error:error] != nil;
}

- (BOOL)call:(NSString *)action of:(NSManagedObject *)thing with:(NSDictionary *)parameters error:(NSError **)error {
    return [self sendWhatIsHere:error] && [self post:action of:thing with:parameters error:error];
}

- (BOOL)makeCodesOf:(NSArray<NSManagedObject<LBLabelled> *> *)things error:(NSError **)error {
    NSArray *without = [things filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"assetTag == nil OR assetTag == ''"]];
    if (!without.count) return YES;
    if (_store.context.hasChanges && ![_store save:error]) return NO;
    if (![self sendWhatIsHere:error]) return NO;
    BOOL made = YES;
    for (NSManagedObject *thing in without) if (!(made = [self post:@"MakeCode" of:thing with:@{} error:error])) break;
    /* Printed with what came of it here: it is to have come. */
    NSError *failure = nil;
    if (![_store syncAndWait:&failure] && made) {
        if (error) *error = failure;
        return NO;
    }
    return made;
}

- (BOOL)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer error:(NSError **)error {
    NSMutableArray *locations = [NSMutableArray array], *units = [NSMutableArray array], *places = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in things) {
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
