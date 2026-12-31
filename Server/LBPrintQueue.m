#import "LBPrintQueue.h"
#import "LBProcedures.h"

/* An address as it is asked over HTTP: nil for one of no host or of
   another kind. */
static NSURL *LBQueueURL(NSString *address) {
    NSString *trimmed = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURLComponents *parts = trimmed.length ? [NSURLComponents componentsWithString:trimmed] : nil;
    NSString *scheme = @{ @"ipp" : @"http", @"http" : @"http", @"ipps" : @"https", @"https" : @"https" }[parts.scheme.lowercaseString ?: @""];
    if (!scheme || !parts.host.length || parts.user || parts.password || parts.query || parts.fragment) return nil;
    parts.scheme = scheme;
    parts.host = parts.host.lowercaseString;
    if (!parts.port) parts.port = @631;
    return parts.URL;
}

@implementation LBPrintAllowance {
    NSArray<NSURL *> *_places;
}

- (instancetype)initWithSetting:(NSString *)setting {
    if ((self = [super init])) {
        NSMutableArray *places = [NSMutableArray array];
        NSCharacterSet *between = [NSCharacterSet characterSetWithCharactersInString:@", \t\r\n"];
        for (NSString *each in [setting ?: @"" componentsSeparatedByCharactersInSet:between]) {
            if (!each.length) continue;
            NSURL *url = LBQueueURL([each rangeOfString:@"://"].length ? each : [@"ipp://" stringByAppendingString:each]);
            if (url) [places addObject:url];
            else NSLog(@"Printers: '%@' is no print server's address: passed over", each);
        }
        _places = places;
    }
    return self;
}

- (BOOL)allowsNone { return _places.count == 0; }

- (BOOL)allows:(NSURL *)url {
    for (NSURL *place in _places) {
        if (![place.host isEqualToString:url.host] || ![place.port isEqual:url.port]) continue;
        if (place.path.length <= 1 || [place.path isEqualToString:url.path]) return YES;
    }
    return NO;
}

@end

/* One request to a print server, and its answer. The server is asked where
   it is said to be, and nowhere it sends us: a redirect is the answer. By
   the delegate's methods, not a completion block, with which GNUstep's
   session follows redirects and does not ask. */
@interface LBPrintExchange : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, readonly) NSData *answer;
@property (nonatomic, readonly) NSInteger status;
@property (nonatomic, readonly) NSError *failure;
/* NO where nothing came of it in so many seconds. */
- (BOOL)send:(NSURLRequest *)request within:(NSTimeInterval)seconds;
@end

@implementation LBPrintExchange {
    NSMutableData *_received;
    dispatch_semaphore_t _answered;
}

- (BOOL)send:(NSURLRequest *)request within:(NSTimeInterval)seconds {
    _received = [NSMutableData data];
    _answered = dispatch_semaphore_create(0);
    NSURLSession *session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration ephemeralSessionConfiguration]
                                                          delegate:self delegateQueue:nil];
    [[session dataTaskWithRequest:request] resume];
    BOOL late = dispatch_semaphore_wait(_answered, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC))) != 0;
    if (late) [session invalidateAndCancel];
    else [session finishTasksAndInvalidate];
    return !late;
}

- (NSData *)answer { return _received; }

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    [_received appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    NSURLResponse *response = task.response;
    _status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
    /* A redirect not followed: GNUstep's session ends it as aborted. */
    _failure = _status >= 300 && _status < 400 ? nil : error;
    dispatch_semaphore_signal(_answered);
}

@end

enum { LBPrintJob = 0x0002 };
enum { LBOperationAttributes = 0x01, LBJobAttributes = 0x02, LBEndOfAttributes = 0x03 };
enum { LBTextTag = 0x41, LBNameTag = 0x42, LBKeywordTag = 0x44, LBURITag = 0x45, LBCharsetTag = 0x47, LBLanguageTag = 0x48, LBMediaTypeTag = 0x49 };

static void LBPut16(NSMutableData *data, NSUInteger value) {
    uint8_t bytes[2] = { (uint8_t)(value >> 8), (uint8_t)value };
    [data appendBytes:bytes length:2];
}

static void LBPutByte(NSMutableData *data, uint8_t value) {
    [data appendBytes:&value length:1];
}

static void LBPutAttribute(NSMutableData *data, uint8_t tag, NSString *name, NSString *value) {
    NSData *n = [name dataUsingEncoding:NSUTF8StringEncoding], *v = [value dataUsingEncoding:NSUTF8StringEncoding];
    LBPutByte(data, tag);
    LBPut16(data, n.length);
    [data appendData:n];
    LBPut16(data, v.length);
    [data appendData:v];
}

/* What the answer says of its status (status-message), where it does. */
static NSString *LBStatusMessage(NSData *answer) {
    const uint8_t *b = answer.bytes;
    NSUInteger length = answer.length, at = 8;
    while (at < length && b[at] != LBEndOfAttributes) {
        uint8_t tag = b[at++];
        if (tag < 0x10) continue; /* a group's beginning */
        if (at + 2 > length) break;
        NSUInteger n = (NSUInteger)b[at] << 8 | b[at + 1];
        if (at + 2 + n + 2 > length) break;
        NSString *name = [[NSString alloc] initWithBytes:b + at + 2 length:n encoding:NSUTF8StringEncoding];
        at += 2 + n;
        NSUInteger v = (NSUInteger)b[at] << 8 | b[at + 1];
        if (at + 2 + v > length) break;
        if ([name isEqualToString:@"status-message"]) return [[NSString alloc] initWithBytes:b + at + 2 length:v encoding:NSUTF8StringEncoding];
        at += 2 + v;
    }
    return nil;
}

/* The media as IPP names one of a size (PWG 5101.1): in millimetres, no
   more digits than it has. */
static NSString *LBMediaOfSize(double width, double height) {
    NSNumberFormatter *plain = [[NSNumberFormatter alloc] init];
    plain.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    plain.numberStyle = NSNumberFormatterDecimalStyle;
    plain.usesGroupingSeparator = NO;
    plain.maximumFractionDigits = 2;
    NSString *size = [NSString stringWithFormat:@"%@x%@mm", [plain stringFromNumber:@(width)], [plain stringFromNumber:@(height)]];
    return [NSString stringWithFormat:@"custom_%@_%@", size, size];
}

@implementation LBPrintQueue

+ (instancetype)queueAt:(NSString *)address allowed:(LBPrintAllowance *)allowance error:(NSError **)error {
    NSURL *url = LBQueueURL(address);
    if (url.path.length <= 1) {
        return LBFail(error, @"The printer's address is its queue's on the print server: ipp://192.168.1.5/printers/Labels."), nil;
    }
    if (allowance.allowsNone) {
        return LBFail(error, @"This server is not set up to print: name the print server in its settings (LB_PRINTERS)."), nil;
    }
    if (![allowance allows:url]) {
        return LBFail(error, [NSString stringWithFormat:@"This server may not print at %@: its settings (LB_PRINTERS) name where it may.", url.host]), nil;
    }
    LBPrintQueue *queue = [[self alloc] init];
    queue->_url = url;
    NSURLComponents *uri = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    uri.scheme = [url.scheme isEqualToString:@"https"] ? @"ipps" : @"ipp";
    queue->_printerURI = uri.string;
    return queue;
}

- (BOOL)printPDF:(NSData *)pdf named:(NSString *)jobName width:(double)width height:(double)height error:(NSError **)error {
    NSMutableData *body = [NSMutableData data];
    LBPut16(body, 0x0101); /* IPP 1.1, which every server takes */
    LBPut16(body, LBPrintJob);
    LBPut16(body, 0);
    LBPut16(body, 1); /* the request's id */
    LBPutByte(body, LBOperationAttributes);
    LBPutAttribute(body, LBCharsetTag, @"attributes-charset", @"utf-8");
    LBPutAttribute(body, LBLanguageTag, @"attributes-natural-language", @"en");
    LBPutAttribute(body, LBURITag, @"printer-uri", _printerURI);
    LBPutAttribute(body, LBNameTag, @"requesting-user-name", @"logbook");
    LBPutAttribute(body, LBNameTag, @"job-name", jobName);
    LBPutAttribute(body, LBMediaTypeTag, @"document-format", @"application/pdf");
    LBPutByte(body, LBJobAttributes);
    LBPutAttribute(body, LBKeywordTag, @"media", LBMediaOfSize(width, height));
    LBPutAttribute(body, LBKeywordTag, @"print-scaling", @"none");
    LBPutByte(body, LBEndOfAttributes);
    [body appendData:pdf];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:_url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/ipp" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = body;
    LBPrintExchange *exchange = [[LBPrintExchange alloc] init];
    BOOL late = ![exchange send:request within:30];
    if (late || exchange.failure) {
        NSString *why = late ? @"it took too long" : exchange.failure.localizedDescription ?: @"";
        return LBFail(error, [NSString stringWithFormat:@"The print server at %@ does not answer: %@", _url.host, why]);
    }
    NSData *answer = exchange.answer;
    if (exchange.status != 200 || answer.length < 8) {
        return LBFail(error, [NSString stringWithFormat:@"The print server at %@ answered %ld.", _url.host, (long)exchange.status]);
    }
    const uint8_t *bytes = answer.bytes;
    NSUInteger code = (NSUInteger)bytes[2] << 8 | bytes[3];
    if (code < 0x0100) return YES; /* successful-ok, and what it says of attributes passed over */
    NSString *said = LBStatusMessage(answer);
    if (!said.length) said = code == 0x0406 ? @"it has no such printer" : [NSString stringWithFormat:@"IPP status %04lx", (unsigned long)code];
    return LBFail(error, [NSString stringWithFormat:@"The print server refused it: %@", said]);
}

@end
