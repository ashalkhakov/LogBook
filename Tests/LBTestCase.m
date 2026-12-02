#import "LBTestCase.h"
#import "LogbookValidation.h"

XCTestCase *LBCurrentTest;

void LBCheckAt(const char *file, int line, NSString *what, BOOL ok, id detail) {
    if (ok) return;
    NSString *said = detail ? [NSString stringWithFormat:@"%@: %@", what, detail] : what;
    if (!LBCurrentTest) {
        NSLog(@"%s:%d: a check outside a test failed: %@", file, line, said);
        return;
    }
#ifdef GNUSTEP
    [LBCurrentTest recordFailureWithDescription:said inFile:@(file) atLine:(NSUInteger)line expected:YES];
#else
    XCTSourceCodeContext *context = [[XCTSourceCodeContext alloc]
        initWithLocation:[[XCTSourceCodeLocation alloc] initWithFilePath:@(file) lineNumber:line]];
    [LBCurrentTest recordIssue:[[XCTIssue alloc] initWithType:XCTIssueTypeAssertionFailure compactDescription:said
                                          detailedDescription:nil sourceCodeContext:context associatedError:nil attachments:@[]]];
#endif
}

@implementation LBTestCase

static NSBundle *LBTestBundle(void) {
    return [NSBundle bundleForClass:[LBTestCase class]];
}

/* A resource of the bundle; raised where it is missing: every test of the
   suite fails then, said why. */
static NSString *LBResource(NSString *name, NSString *type) {
    NSString *path = [LBTestBundle() pathForResource:name ofType:type];
    if (!path) [NSException raise:NSInternalInconsistencyException format:@"%@.%@ is not in %@", name, type, LBTestBundle().bundlePath];
    return path;
}

+ (NSManagedObjectModel *)model {
    static NSManagedObjectModel *model;
    if (!model) {
        NSManagedObjectModel *read = [[NSManagedObjectModel alloc] initWithContentsOfURL:[NSURL fileURLWithPath:LBResource(@"Logbook", @"momd")]];
        NSError *error = nil;
        NSData *plans = [NSData dataWithContentsOfFile:LBResource(@"Logbook", @"ormplans")];
        id list = plans ? [NSPropertyListSerialization propertyListWithData:plans options:0 format:NULL error:&error] : nil;
        ORMTables *tables = list ? [ORMTables tablesWithPropertyList:list error:&error] : nil;
        if (!read.entities.count || !tables) {
            [NSException raise:NSInternalInconsistencyException format:@"the model or its tables did not load: %@", error.localizedDescription];
        }
        [ORMTables registerTables:tables named:@"Logbook"];
        model = read;
    }
    return model;
}

+ (NSURL *)modelURL {
    return [NSURL fileURLWithPath:LBResource(@"Logbook", @"momd")];
}

+ (NSString *)formsDirectory {
    NSString *path = [LBTestBundle() pathForResource:@"RecordFillUp" ofType:@"ormform" inDirectory:@"Forms"];
    if (!path) [NSException raise:NSInternalInconsistencyException format:@"no Forms/RecordFillUp.ormform in %@", LBTestBundle().bundlePath];
    return [path stringByDeletingLastPathComponent];
}

+ (NSString *)fixture:(NSString *)name {
    NSString *path = [[LBTestBundle().resourcePath stringByAppendingPathComponent:@"fixtures"] stringByAppendingPathComponent:name];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        [NSException raise:NSInternalInconsistencyException format:@"the fixture %@ is not in %@", name, LBTestBundle().bundlePath];
    }
    return path;
}

+ (NSURL *)serviceRoot {
    NSString *root = [NSProcessInfo processInfo].environment[@"LB_SERVICE_ROOT"];
    return root.length ? [NSURL URLWithString:root] : nil;
}

- (void)setUp {
    [super setUp];
    /* The model, where the bundle has it (a hosted suite's app has its own). */
    if ([LBTestBundle() pathForResource:@"Logbook" ofType:@"momd"]) [LBTestCase model];
    LBCurrentTest = self;
}

- (void)tearDown {
    LBCurrentTest = nil;
    [super tearDown];
}

@end
