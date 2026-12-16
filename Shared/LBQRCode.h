// A QR code of a text (ISO/IEC 18004), as an asset's label carries its tag:
// its modules, dark or light, worked out by Vendor/qrcodegen. Drawn by the
// platform's code.

#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LBQRCode : NSObject
// The code of the text, at error correction level M (15% of it may be
// lost), the smallest version that holds it; nil where it is too long.
+ (nullable instancetype)codeOfText:(NSString *)text;
@property (nonatomic, readonly, copy) NSString *text;
// Modules on a side (21 for version 1), without the quiet zone.
@property (nonatomic, readonly) NSInteger size;
// Whether the module at the column and row (from the top left) is dark.
- (BOOL)isDarkAtX:(NSInteger)x y:(NSInteger)y;
@end

NS_ASSUME_NONNULL_END
