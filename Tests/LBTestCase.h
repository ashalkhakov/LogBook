// The suites' base (XCTest's, as ORMKit's and WorkflowKit's): what every
// suite of Logbook's shares.
//
// - LBCheck(what, ok, detail): a check as the suites write them, in the
//   model's words: when not ok, a failure of the test running, said with
//   what was checked and what was found. It records into LBCurrentTest, so
//   the helpers a suite shares (C functions, outside any test method) check
//   too.
// - the model and its rules' tables, from the bundle's resources
//   (Logbook.momd and Logbook.ormplans, generated from Model/Logbook.orm
//   as the app's and the server's are), loaded once and registered;
// - the forms' contracts (Forms/, ormtool xforms') and the fixtures
//   (fixtures/: another app's exports, from Tests/), in the bundle too;
// - a server's root, where a suite needs one: LB_SERVICE_ROOT, set by the
//   script that starts the server (Tests/form-check.sh, Tests/sync-check.sh).
#import <XCTest/XCTest.h>
#import <CoreData/CoreData.h>

NS_ASSUME_NONNULL_BEGIN

extern XCTestCase *_Nullable LBCurrentTest;

// Variadic, so that a check's commas (an array's, a format's) are its own:
// the failure is said at the check's file and line.
#define LBCheck(...) LBCheckAt(__FILE__, __LINE__, __VA_ARGS__)
void LBCheckAt(const char *file, int line, NSString *what, BOOL ok, id _Nullable detail);

@interface LBTestCase : XCTestCase
// Logbook's model, loaded once, its rules' tables registered (as "Logbook").
+ (NSManagedObjectModel *)model;
// Where it is (a store that opens it itself: the offline store).
+ (NSURL *)modelURL;
// Where the forms' contracts are (<Form>.ormform).
+ (NSString *)formsDirectory;
// A fixture's path in the bundle (fixtures/<name>, from Tests/).
+ (NSString *)fixture:(NSString *)name;
// The server's root a suite runs against; nil, none started.
+ (nullable NSURL *)serviceRoot;
@end

NS_ASSUME_NONNULL_END
