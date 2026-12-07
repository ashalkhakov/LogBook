#import "LBFieldHelp.h"

@implementation LBFieldHelp

+ (NSPopover *)showHint:(NSString *)hint required:(BOOL)required problem:(NSString *)problem from:(NSView *)badge {
    if (!hint.length && !required && !problem.length) return nil;
    LBFieldHelp *help = [[LBFieldHelp alloc] initWithNibName:@"FieldHelp" bundle:[NSBundle bundleForClass:[LBFieldHelp class]]];
    NSView *view = help.view;
    CGFloat width = NSWidth(view.frame) - 20;
    NSArray *lines = @[ @[ help.problemText, problem ?: @"" ], @[ help.requiredText, required ? help.requiredText.stringValue : @"" ],
                        @[ help.hintText, hint ?: @"" ] ];
    NSMutableArray<NSNumber *> *heights = [NSMutableArray array];
    CGFloat total = 14;
    for (NSArray *line in lines) {
        NSTextField *text = line[0];
        NSString *said = line[1];
        text.hidden = !said.length;
        if (said.length) text.stringValue = said;
        CGFloat height = said.length ? ceil([text.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000)].height) : 0;
        [heights addObject:@(height)];
        if (said.length) total += height + 6;
    }
    [view setFrameSize:NSMakeSize(NSWidth(view.frame), total)];
    CGFloat y = 10;
    for (NSUInteger i = 0; i < lines.count; i++) {
        if (!heights[i].doubleValue) continue;
        NSTextField *text = lines[i][0];
        text.frame = NSMakeRect(10, y, width, heights[i].doubleValue);
        y += heights[i].doubleValue + 6;
    }
    NSPopover *popover = [[NSPopover alloc] init];
    popover.contentViewController = help;
    popover.contentSize = view.frame.size;
    popover.behavior = NSPopoverBehaviorTransient;
    [popover showRelativeToRect:badge.bounds ofView:badge preferredEdge:NSMaxYEdge];
    return popover;
}

@end
