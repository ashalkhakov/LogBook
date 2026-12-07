#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// What a field's badges stand for, in a popover from the badge clicked
// (FieldHelp.xib): its hint, that it is required, what is wrong with it;
// each line only where there is something to say.
@interface LBFieldHelp : NSViewController
@property (nonatomic, weak) IBOutlet NSTextField *hintText;
@property (nonatomic, weak) IBOutlet NSTextField *requiredText;
@property (nonatomic, weak) IBOutlet NSTextField *problemText;
// Shown from the badge; the popover returned (nil: nothing to say).
+ (nullable NSPopover *)showHint:(nullable NSString *)hint required:(BOOL)required problem:(nullable NSString *)problem
                            from:(NSView *)badge;
@end

NS_ASSUME_NONNULL_END
