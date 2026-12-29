// The desktop suites run out of the user's way on a Mac: no Dock icon, never
// the active app, their windows (sheets too) transparent and passing clicks
// through. LB_SHOW_WINDOWS=1 shows them, to watch a run. (GNUstep's suites
// run under Xvfb.)

#import <AppKit/AppKit.h>

FOUNDATION_EXPORT BOOL LBShowsWindows(void);
// From here on, each window is ordered in unseen.
FOUNDATION_EXPORT void LBHideWindows(void);
