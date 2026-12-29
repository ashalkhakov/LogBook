#import "LBUnseen.h"

// Its own file: <objc/runtime.h>'s Category is not the catalog's.
#ifndef GNUSTEP
#import <objc/runtime.h>

BOOL LBShowsWindows(void) {
    return [[NSProcessInfo processInfo].environment[@"LB_SHOW_WINDOWS"] boolValue];
}

void LBHideWindows(void) {
    SEL alpha = @selector(setAlphaValue:), order = @selector(orderWindow:relativeTo:);
    Method setting = class_getInstanceMethod([NSWindow class], alpha);
    void (*setAlpha)(id, SEL, CGFloat) = (void (*)(id, SEL, CGFloat))method_getImplementation(setting);
    method_setImplementation(setting, imp_implementationWithBlock(^(NSWindow *window, CGFloat asked) {
        setAlpha(window, alpha, 0);
    }));
    Method ordering = class_getInstanceMethod([NSWindow class], order);
    void (*orderWindow)(id, SEL, NSWindowOrderingMode, NSInteger) =
        (void (*)(id, SEL, NSWindowOrderingMode, NSInteger))method_getImplementation(ordering);
    method_setImplementation(ordering, imp_implementationWithBlock(^(NSWindow *window, NSWindowOrderingMode mode, NSInteger other) {
        window.alphaValue = 0;
        window.ignoresMouseEvents = YES;
        orderWindow(window, order, mode, other);
    }));
}
#endif
