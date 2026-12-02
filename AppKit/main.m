// Logbook on AppKit (macOS and GNUstep). MainMenu.xib makes the rest.
//
//   Logbook -LBServer logbook.example.com      the server (else asked for)
//   Logbook --connect <server root>            that server at once, keeping
//                                              nothing (LBRun.h); quits if
//                                              its logbook does not open

#import <AppKit/AppKit.h>
#import "LBRun.h"

int main(int argc, const char *argv[]) {
    for (int i = 1; i + 1 < argc; i++)
        if (!strcmp(argv[i], "--connect")) {
            LBRunBegin([NSURL URLWithString:@(argv[i + 1])]);
            [[NSNotificationCenter defaultCenter] addObserverForName:LBLogbookDidNotOpenNotification object:nil queue:nil
                                                          usingBlock:^(NSNotification *note) { exit(1); }];
        }
    return NSApplicationMain(argc, argv);
}
