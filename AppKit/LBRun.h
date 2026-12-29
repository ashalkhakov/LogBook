// A run of the app that keeps nothing: connected at once to a server, its
// store in a temporary directory, its settings and sign-in for this run
// only, and no alert waiting for an answer (what it would have asked, said instead).
// The tests run it so (Tests/LBAppTestCase.h), and so does
//
//   Logbook --connect http://127.0.0.1:8080/odata/
//
// (Tests/installed-check.sh: the installed app, opened against a server).

#import <AppKit/AppKit.h>

@class LBMainWindowController;

NS_ASSUME_NONNULL_BEGIN

// The server of the run; nil, an ordinary one (the user's server, asked
// for, and their settings).
FOUNDATION_EXPORT NSURL *_Nullable LBRunRoot;
FOUNDATION_EXPORT void LBRunBegin(NSURL *root);

// A setting kept: the user's, saved; during a run, for the run only (the
// argument domain, over everything else and never saved), so that it
// leaves the user's settings as they were, and theirs do not reach it.
// nil removes it.
FOUNDATION_EXPORT void LBSetDefault(NSString *key, id _Nullable value);

// The logbook's window opened (the notification's object), connected and
// its store open; or the store did not open (the object nil, the error
// under LBRunErrorKey).
FOUNDATION_EXPORT NSNotificationName const LBLogbookDidOpenNotification;
FOUNDATION_EXPORT NSNotificationName const LBLogbookDidNotOpenNotification;
FOUNDATION_EXPORT NSString *const LBRunErrorKey;

NS_ASSUME_NONNULL_END
