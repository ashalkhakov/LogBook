#import "LBFieldHelp.h"

@implementation LBFieldHelp

+ (NSPopover *)showHint:(NSString *)hint required:(BOOL)required problem:(NSString *)problem from:(NSView *)badge {
    if (!hint.length && !required && !problem.length) return nil;
    LBFieldHelp *help = [[LBFieldHelp alloc] initWithNibName:@"FieldHelp" bundle:[NSBundle bundleForClass:[LBFieldHelp class]]];
    NSView *view = help.view;
    CGFloat width = NSWidth(view.frame) - 20;
    CGFloat y = 10;
    NSArray *lines = @[ @[ help.problemText, problem ?: @"" ], @[ help.requiredText, required ? help.requiredText.stringValue : @"" ],
                        @[ help.hintText, hint ?: @"" ] ];
    for (NSArray *line in lines) {
        NSTextField *text = line[0];
        NSString *said = line[1];
        text.hidden = !said.length;
        if (!said.length) continue;
        text.stringValue = said;
        CGFloat height = ceil([text.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000)].height);
        text.frame = NSMakeRect(10, y, width, height);
        y += height + 6;
    }
    [view setFrameSize:NSMakeSize(NSWidth(view.frame), y + 4)];
    NSPopover *popover = [[NSPopover alloc] init];
    popover.contentViewController = help;
    popover.contentSize = view.frame.size;
    popover.behavior = NSPopoverBehaviorTransient;
    [popover showRelativeToRect:badge.bounds ofView:badge preferredEdge:NSMaxYEdge];
    return popover;
}

@end
