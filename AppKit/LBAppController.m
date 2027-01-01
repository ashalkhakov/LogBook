#import "LBTasksWindowController.h"
#import "LBAppController.h"
#import "LBStore.h"
#import "LBLocalStore.h"
#import "LBConflicts.h"
#import "LBTasks.h"
#import "LBDisplay.h"
#import "LBMainWindowController.h"
#import "LBRun.h"
#import "LBPreferencesController.h"
#import "LBListsController.h"
#import "LBStockWindowController.h"
#import "LBUpdater.h"
#import "LBWorkspace.h"
#import "LBSelectors.h"

/* Logbook > Check for Updates… (MainMenu.xib), gone where there is no
   updater (LBUpdater.h). */
static const NSInteger LBCheckForUpdatesTag = 1001;

@implementation LBAppController {
    LBConnectPanel *_panel;
    ODataSignIn *_signIn;
    LBMainWindowController *_window;
    LBPreferencesController *_preferences;
    LBUpdater *_updater;
    /* The steps saved here that wait, submitted after each sync. */
    LBTasks *_waitingTasks;
    BOOL _submittingWaiting;
    /* Asked to sign in again, since the server last refused the sign-in:
       once, until a sync goes through. */
    BOOL _askedToSignIn;
}

/* Updates, set up before the app finishes launching (as Sparkle asks), not
   started in a run that keeps nothing (LBRun.h), which reaches no network. */
- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    _updater = [[LBUpdater alloc] initStarting:LBRunRoot == nil];
    if (!_updater.available) {
        NSMenu *menu = [[NSApp mainMenu] itemAtIndex:0].submenu;
        NSInteger index = [menu indexOfItemWithTag:LBCheckForUpdatesTag];
        if (index >= 0) [menu removeItemAtIndex:index];
    }
}

- (IBAction)checkForUpdates:(id)sender {
    [_updater checkForUpdates:sender];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self showPanelWithServer:LBRunRoot.absoluteString connecting:YES];
}

/* The last window closed by the user: the app done. Connecting
   elsewhere closes one and opens the other in the same event, which is
   not the last closing. */
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    return !_window || [_window shouldClose] ? NSTerminateNow : NSTerminateCancel;
}

- (void)showPanelWithServer:(NSString *)address connecting:(BOOL)connecting {
    _panel = [[LBConnectPanel alloc] init];
    _panel.delegate = self;
    [_panel showWithServer:address connecting:connecting];
}

- (IBAction)connect:(id)sender {
    if (_window && ![_window shouldClose]) return;
    [self closeLogbook];
    [self showPanelWithServer:nil connecting:NO];
}

- (IBAction)signOut:(id)sender {
    if (_window && ![_window shouldClose]) return;
    [LBConnectPanel signOut:_signIn];
    _signIn = nil;
    [self closeLogbook];
    [self showPanelWithServer:nil connecting:NO];
}

- (IBAction)showPreferences:(id)sender {
    if (!_window) return;
    if (!_preferences) _preferences = [[LBPreferencesController alloc] initWithLogbook:_window];
    [_preferences showWindow:sender];
}

/* The lists' screen, in the window (the sidebar's Lists). */
- (void)showLists:(NSString *)tab {
    if (!_window) return;
    [_window.workspace showListsTab:tab];
}

- (IBAction)showExpenseKinds:(id)sender {
    [self showLists:@"expenseKinds"];
}

- (IBAction)showChecklists:(id)sender {
    [self showLists:@"checklists"];
}

- (IBAction)showExchangeRates:(id)sender {
    [self showLists:@"exchangeRates"];
}

/* What stock and maintenance share (the sidebar's Settings). */
- (IBAction)showPrinters:(id)sender {
    [_window.workspace showSettingsTab:@"printers"];
}

- (IBAction)showLabelCodes:(id)sender {
    [_window.workspace showSettingsTab:@"codes"];
}

/* The processes' open tasks (LBTasksWindowController.h). */
- (IBAction)showTasks:(id)sender {
    if (!_window) return;
    [_window.workspace showTasks];
}

- (IBAction)showAssets:(id)sender {
    [_window.workspace showMaintenanceTab:@"assets"];
}

- (IBAction)showRequests:(id)sender {
    [_window.workspace showMaintenanceTab:@"requests"];
}

- (IBAction)showWorkOrders:(id)sender {
    [_window.workspace showMaintenanceTab:@"workOrders"];
}

- (IBAction)showPreventiveMaintenance:(id)sender {
    [_window.workspace showMaintenanceTab:@"preventive"];
}

- (IBAction)showMaintenanceCalendar:(id)sender {
    [_window.workspace showMaintenanceTab:@"calendar"];
}

- (IBAction)showIndicators:(id)sender {
    [_window.workspace showMaintenanceTab:@"indicators"];
}

- (IBAction)showLocations:(id)sender {
    [_window.workspace showMaintenanceTab:@"locations"];
}

- (IBAction)showCrews:(id)sender {
    [_window.workspace showMaintenanceTab:@"crews"];
}

- (IBAction)showLogbook:(id)sender {
    if (!_window) return;
    [_window showWindow:sender];
    [_window.workspace showLogbook];
}

- (IBAction)showHelp:(id)sender {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/ashalkhakov/LogBook#readme"]];
}

/* The stock's screen, in the window (the sidebar's Stock). */
- (IBAction)showStock:(id)sender {
    if (!_window) return;
    [_window.workspace showStockTab:nil ofCatalog:nil];
}

/* Preferences and lists only while there is a logbook, whose user they
   are; updates while the updater can look for them. */
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action = item.action;
    if (LBSameSelector(action, @selector(checkForUpdates:))) return _updater.canCheckForUpdates;
    BOOL needsLogbook = LBSameSelector(action, @selector(showPreferences:)) || LBSameSelector(action, @selector(showExpenseKinds:)) || LBSameSelector(action, @selector(showChecklists:))
                        || LBSameSelector(action, @selector(showExchangeRates:)) || LBSameSelector(action, @selector(showStock:))
                        || LBSameSelector(action, @selector(showTasks:)) || LBSameSelector(action, @selector(showLogbook:))
                        || LBSameSelector(action, @selector(showAssets:)) || LBSameSelector(action, @selector(showWorkOrders:)) || LBSameSelector(action, @selector(showRequests:))
                        || LBSameSelector(action, @selector(showPreventiveMaintenance:))
                        || LBSameSelector(action, @selector(showMaintenanceCalendar:)) || LBSameSelector(action, @selector(showIndicators:))
                        || LBSameSelector(action, @selector(showLocations:)) || LBSameSelector(action, @selector(showCrews:))
                        || LBSameSelector(action, @selector(showPrinters:)) || LBSameSelector(action, @selector(showLabelCodes:));
    return !needsLogbook || _window != nil;
}

- (void)closeLogbook {
    [_preferences close];
    _preferences = nil;
    [_window.workspace closeScreensAsking:NO];
    if (_store.local) [[NSNotificationCenter defaultCenter] removeObserver:self name:LBLocalStoreDidSyncNotification object:_store.local];
    if (_store.local) [[NSNotificationCenter defaultCenter] removeObserver:self name:LBLocalStoreSyncDidFailNotification object:_store.local];
    _askedToSignIn = NO;
    _waitingTasks = nil;
    LBMainWindowController *window = _window;
    _window = nil;
    _store = nil;
    [window close];
}

/* Offline first: a sync done, the steps saved here that wait (Window >
   Tasks) are submitted, once the sync has said it is done. */
- (void)storeDidSync:(NSNotification *)note {
    _askedToSignIn = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(submitWaiting) object:nil];
    [self performSelector:@selector(submitWaiting) withObject:nil afterDelay:0];
}

- (void)submitWaiting {
    LBAppState *state = _store.local.appState;
    if (_submittingWaiting || !state.pendingSubmissions.count) return;
    if (!_waitingTasks) _waitingTasks = [[LBTasks alloc] initWithServiceRoot:_store.serviceRoot signIn:_store.signIn];
    _submittingWaiting = YES;
    if ([_waitingTasks submitWaitingIn:state]) [_waitingTasks noteChange];
    _submittingWaiting = NO;
    [_store.local statusChanged];
}

/* The server refused who is signed in (a token for another audience,
   from another issuer, or run out for good): said, why in the server's
   words, and signing in again offered, once. Nothing syncs until then;
   what is saved here waits, and is kept when signing in again. */
- (void)storeSyncDidFail:(NSNotification *)note {
    LBLocalStore *local = _store.local;
    if (!local.signInRefused || _askedToSignIn || !_window.window) return;
    _askedToSignIn = YES;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:@"%@ refused your sign-in", _store.serviceRoot.host ?: @"The server"];
    alert.informativeText = [NSString stringWithFormat:@"It says: %@\n\nNothing syncs until you sign in again: what you change waits on this Mac. "
                                                       @"If signing in again does not help, the server's sign-in settings are to check "
                                                       @"(its JWTAudience and issuer, and the identity provider's client).",
                                                       local.lastSyncError.localizedDescription ?: @"no reason given."];
    [alert addButtonWithTitle:@"Sign In Again"];
    [alert addButtonWithTitle:@"Later"];
    if (LBRunRoot) {
        /* A run that keeps nothing answers no alert: it says what it would
           have shown. */
        NSLog(@"Logbook: would ask: %@ / %@", alert.messageText, alert.informativeText);
        return;
    }
    [alert beginSheetModalForWindow:(NSWindow *)_window.window completionHandler:^(NSModalResponse answer) {
        if (answer == NSAlertFirstButtonReturn) [self signInAgain:nil];
    }];
}

/* Signed in afresh to the same server: its tokens forgotten, the logbook
   closed and opened again once signed in -- the same store, so what waits
   here is kept and sent. */
- (IBAction)signInAgain:(id)sender {
    NSURL *root = _store.serviceRoot ?: _signIn.serviceRoot;
    if (!root || (_window && ![_window shouldClose])) return;
    [_signIn signOut];
    [self closeLogbook];
    [self showPanelWithServer:root.absoluteString connecting:YES];
}

- (void)connectPanel:(LBConnectPanel *)panel didConnect:(ODataSignIn *)signIn {
    _signIn = signIn;
    /* Offline first: kept on this Mac, one store for each server (a run's
       that keeps nothing, a new one of its own), synced with it. */
    NSURL *directory = LBRunRoot
        ? [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[[NSUUID UUID] UUIDString] isDirectory:YES]
        : [LBStore directoryForServiceRoot:signIn.serviceRoot];
    LBStore *store = [[LBStore alloc] initOfflineFirstWithServiceRoot:signIn.serviceRoot
                                                               signIn:signIn.kind == ODataSignInOpenID ? signIn : nil
                                                            directory:directory];
    NSError *error = nil;
    if (![store open:&error]) {
        /* A run that keeps nothing has no one to answer the alert: said,
           to whoever runs it. */
        if (LBRunRoot) {
            NSLog(@"Logbook: the store did not open: %@", error.localizedDescription);
            [[NSNotificationCenter defaultCenter] postNotificationName:LBLogbookDidNotOpenNotification object:nil
                                                              userInfo:@{ LBRunErrorKey: error }];
            return;
        }
        [[NSAlert alertWithError:error] runModal];
        [self showPanelWithServer:nil connecting:NO];
        return;
    }
    _store = store;
    if (store.local) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeDidSync:)
                                                                  name:LBLocalStoreDidSyncNotification object:store.local];
    if (store.local) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeSyncDidFail:)
                                                                  name:LBLocalStoreSyncDidFailNotification object:store.local];
    /* What a user has not said (a currency, a time zone) taken from this
       Mac. */
    if ([store.user lbTakeDeviceSettings] && ![store save:&error]) NSLog(@"Logbook: the user's settings not kept: %@", error.localizedDescription);
    _window = [[LBMainWindowController alloc] initWithStore:store];
    [_window showWindow:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:LBLogbookDidOpenNotification object:_window];
}

@end
