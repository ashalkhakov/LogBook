#import "LBLabelsView.h"
#import "LBQRCode.h"

static const CGFloat LBPageWidth = 595.28, LBPageHeight = 841.89;
static const NSInteger LBColumns = 3, LBRows = 8;
static const CGFloat LBMillimetre = 72.0 / 25.4;
static const NSInteger LBQuietModules = 4;

@implementation LBLabel

+ (instancetype)labelTitled:(NSString *)title tag:(NSString *)tag {
    LBLabel *label = [[LBLabel alloc] init];
    label->_title = [title copy] ?: @"";
    label->_tag = [tag copy] ?: @"";
    label->_code = [LBQRCode codeOfText:label->_tag];
    return label;
}

@end

@implementation LBLabelsView

- (instancetype)initWithLabels:(NSArray<LBLabel *> *)labels {
    NSInteger perPage = LBColumns * LBRows;
    NSInteger pages = MAX(1, ((NSInteger)labels.count + perPage - 1) / perPage);
    if ((self = [super initWithFrame:NSMakeRect(0, 0, LBPageWidth, LBPageHeight * pages)])) {
        _labels = [labels copy];
        _pageCount = pages;
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (NSRect)rectOfLabelAt:(NSUInteger)index {
    CGFloat width = 70 * LBMillimetre, height = 37 * LBMillimetre;
    CGFloat left = (LBPageWidth - LBColumns * width) / 2, top = (LBPageHeight - LBRows * height) / 2;
    NSUInteger perPage = LBColumns * LBRows, page = index / perPage, at = index % perPage;
    return NSMakeRect(left + (at % LBColumns) * width, page * LBPageHeight + top + (at / LBColumns) * height, width, height);
}

- (NSRect)rectOfCodeAt:(NSUInteger)index {
    NSRect label = [self rectOfLabelAt:index];
    CGFloat side = NSHeight(label) - 4 * LBMillimetre;
    return NSMakeRect(NSMinX(label) + 2 * LBMillimetre, NSMinY(label) + 2 * LBMillimetre, side, side);
}

- (BOOL)knowsPageRange:(NSRangePointer)range {
    *range = NSMakeRange(1, (NSUInteger)_pageCount);
    return YES;
}

- (NSRect)rectForPage:(NSInteger)page {
    return NSMakeRect(0, (page - 1) * LBPageHeight, LBPageWidth, LBPageHeight);
}

- (void)drawCode:(LBQRCode *)code inRect:(NSRect)rect {
    [[NSColor whiteColor] set];
    NSRectFill(rect);
    NSInteger modules = code.size + 2 * LBQuietModules;
    CGFloat module = floor(NSWidth(rect) / modules * 100) / 100;
    CGFloat inset = (NSWidth(rect) - module * modules) / 2;
    [[NSColor blackColor] set];
    /* Every dark module in one path, filled once: no seam between modules
       side by side where a module is a fraction of a pixel. */
    NSBezierPath *dark = [NSBezierPath bezierPath];
    for (NSInteger y = 0; y < code.size; y++) {
        for (NSInteger x = 0; x < code.size; x++) {
            if (![code isDarkAtX:x y:y]) continue;
            NSInteger run = 1;
            while (x + run < code.size && [code isDarkAtX:x + run y:y]) run++;
            [dark appendBezierPathWithRect:NSMakeRect(NSMinX(rect) + inset + (x + LBQuietModules) * module,
                                                      NSMinY(rect) + inset + (y + LBQuietModules) * module, module * run, module)];
            x += run - 1;
        }
    }
    [dark fill];
}

- (void)drawRect:(NSRect)dirty {
    [[NSColor whiteColor] set];
    NSRectFill(dirty);
    NSDictionary *titleStyle = @{ NSFontAttributeName: [NSFont boldSystemFontOfSize:11], NSForegroundColorAttributeName: [NSColor blackColor] };
    NSFont *mono = [NSFont userFixedPitchFontOfSize:10] ?: [NSFont systemFontOfSize:10];
    NSDictionary *tagStyle = @{ NSFontAttributeName: mono, NSForegroundColorAttributeName: [NSColor blackColor] };
    for (NSUInteger i = 0; i < _labels.count; i++) {
        NSRect label = [self rectOfLabelAt:i];
        if (!NSIntersectsRect(label, dirty)) continue;
        LBLabel *each = _labels[i];
        NSRect code = [self rectOfCodeAt:i];
        if (each.code) [self drawCode:each.code inRect:code];
        CGFloat textLeft = NSMaxX(code) + 2 * LBMillimetre;
        NSRect text = NSMakeRect(textLeft, NSMinY(code) + 4, NSMaxX(label) - textLeft - 3 * LBMillimetre, NSHeight(code) - 24);
        [each.title drawInRect:text withAttributes:titleStyle];
        [each.tag drawAtPoint:NSMakePoint(textLeft, NSMaxY(code) - 16) withAttributes:tagStyle];
    }
}

@end
