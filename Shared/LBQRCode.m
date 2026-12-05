#import "LBQRCode.h"
#include "../Vendor/qrcodegen/qrcodegen.c"

@implementation LBQRCode {
    NSData *_modules;
}

+ (instancetype)codeOfText:(NSString *)text {
    const char *utf8 = text.UTF8String;
    if (!utf8) return nil;
    NSMutableData *code = [NSMutableData dataWithLength:qrcodegen_BUFFER_LEN_MAX];
    NSMutableData *work = [NSMutableData dataWithLength:qrcodegen_BUFFER_LEN_MAX];
    if (!qrcodegen_encodeText(utf8, work.mutableBytes, code.mutableBytes, qrcodegen_Ecc_MEDIUM, qrcodegen_VERSION_MIN,
                              qrcodegen_VERSION_MAX, qrcodegen_Mask_AUTO, true)) {
        return nil;
    }
    LBQRCode *qr = [[LBQRCode alloc] init];
    qr->_text = [text copy];
    qr->_modules = code;
    qr->_size = qrcodegen_getSize(code.bytes);
    return qr;
}

- (BOOL)isDarkAtX:(NSInteger)x y:(NSInteger)y {
    return qrcodegen_getModule(_modules.bytes, (int)x, (int)y);
}

@end
