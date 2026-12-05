// Asset labels to print (docs/MAINTENANCE.md, Tags): A4 sheets of 3 by 8
// labels, 70 by 37 mm each (as Avery 3474's), one per asset: its tag's QR
// code, its name and its tag. Drawn here, a page at a time as a print
// operation asks.

#import <AppKit/AppKit.h>

@class LBQRCode;

NS_ASSUME_NONNULL_BEGIN

@interface LBLabel : NSObject
+ (instancetype)labelTitled:(NSString *)title tag:(NSString *)tag;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *tag;
@property (nonatomic, readonly, strong, nullable) LBQRCode *code;
@end

@interface LBLabelsView : NSView
- (instancetype)initWithLabels:(NSArray<LBLabel *> *)labels;
@property (nonatomic, readonly, copy) NSArray<LBLabel *> *labels;
@property (nonatomic, readonly) NSInteger pageCount;
// Where a label is drawn, in the view (pages one under another).
- (NSRect)rectOfLabelAt:(NSUInteger)index;
// Where its QR code is drawn, quiet zone included.
- (NSRect)rectOfCodeAt:(NSUInteger)index;
@end

NS_ASSUME_NONNULL_END
