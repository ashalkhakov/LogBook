#import "LBLabelReport.h"
#import "LBProcedures.h"
#import <AppKit/AppKit.h>
#import <RDLKit/RDLKit.h>

@implementation LBLabelText
+ (instancetype)textWithCode:(NSString *)code title:(NSString *)title detail:(NSString *)detail {
    LBLabelText *text = [[self alloc] init];
    text->_code = [code copy];
    text->_title = [title copy];
    text->_detail = [detail copy];
    return text;
}
@end

@implementation LBLabelReport {
    NSArray<NSURL *> *_urls;
}

- (instancetype)initWithURLs:(NSArray<NSURL *> *)urls {
    if ((self = [super init])) _urls = [urls copy];
    return self;
}

/* The report whose shape fills a page so wide and high the most. */
- (RDLReport *)reportForWidth:(double)width height:(double)height error:(NSError **)error {
    RDLReport *best = nil;
    double filled = 0;
    for (NSURL *url in _urls) {
        NSString *xml = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
        RDLReport *report = xml ? [RDLParser reportFromXMLString:xml error:error] : nil;
        if (!report) return nil;
        double w = report.page.pageWidth, h = report.page.pageHeight;
        if (!(w > 0 && h > 0)) return LBFail(error, @"The label's report has no page size."), nil;
        double by = MIN(width / w, height / h), fills = by * by * w * h;
        if (best && fills <= filled) continue;
        best = report;
        filled = fills;
    }
    return best;
}

/* The report's own text sizes, in a style: a text's, or a run's. */
static void LBScaleFont(RDLStyle *style, double by) {
    if (style.fontSize) style.fontSize = [RDLLength points:style.fontSize.points * by];
}

/* Fitted to a page so wide and high (inches), its shape kept, centred; its
   codes for a printer of so many dots an inch. */
static void LBFit(RDLReport *report, double width, double height, NSInteger dotsPerInch) {
    double by = MIN(width / report.page.pageWidth, height / report.page.pageHeight);
    double left = (width - report.page.pageWidth * by) / 2, top = (height - report.page.pageHeight * by) / 2;
    for (RDLItem *item in report.body.items) {
        item.left = item.left * by + left;
        item.top = item.top * by + top;
        item.width *= by;
        item.height *= by;
        LBScaleFont(item.style, by);
        if ([item isKindOfClass:[RDLTextbox class]]) {
            for (RDLParagraph *paragraph in ((RDLTextbox *)item).paragraphs) {
                for (RDLTextRun *run in paragraph.runs) LBScaleFont(run.style, by);
            }
        } else if ([item isKindOfClass:[RDLBarcode class]]) {
            ((RDLBarcode *)item).resolution = [RDLValue valueWithSource:[NSString stringWithFormat:@"%ld", (long)dotsPerInch]];
        }
    }
    report.width = width;
    report.body.height = height;
    report.page.pageWidth = width;
    report.page.pageHeight = height;
}

/* How wide a character is at most on the average, of its font's size: the
   labels' font is DejaVu Sans, wide, bold wider still. Counted, not
   measured: the same on every system. */
static const double LBRegularWidth = 0.62, LBBoldWidth = 0.74, LBLineHeight = 1.2;
/* As small as a text is made to fit, of its own size. */
static const double LBSmallest = 0.45;

/* The lines the text takes, so many characters in each; a word longer than
   a line is broken: NSNotFound, where words are to be left whole. */
static NSUInteger LBLines(NSString *text, NSUInteger perLine, BOOL breaking) {
    NSUInteger lines = 1, at = 0;
    for (NSString *word in [text componentsSeparatedByString:@" "]) {
        NSUInteger length = word.length;
        if (length > perLine && !breaking) return NSNotFound;
        if (at && at + 1 + length > perLine) {
            lines++;
            at = 0;
        }
        at += (at ? 1 : 0) + length;
        while (at > perLine) {
            lines++;
            at -= perLine;
        }
    }
    return lines;
}

/* The font size at which the text fits the box (points), its own or
   smaller; what still does not fit at the smallest is left off, said so by
   an ellipsis (the text given back). */
static double LBFitText(NSString **text, double size, double width, double height, double em) {
    for (double by = 1; by >= LBSmallest; by -= 0.05) {
        NSUInteger perLine = (NSUInteger)(width / (size * by * em));
        NSUInteger room = MAX((NSUInteger)(height / (size * by * LBLineHeight)), 1);
        NSUInteger lines = perLine ? LBLines(*text, perLine, by < LBSmallest + 0.1) : NSNotFound;
        if (lines <= room) return size * by;
    }
    double smallest = size * LBSmallest;
    NSUInteger perLine = MAX((NSUInteger)(width / (smallest * em)), 1), room = MAX((NSUInteger)(height / (smallest * LBLineHeight)), 1);
    NSString *said = *text;
    while (said.length > 1 && LBLines(said, perLine, YES) > room) {
        NSRange last = [said rangeOfComposedCharacterSequenceAtIndex:said.length - ([said hasSuffix:@"…"] ? 2 : 1)];
        said = [[said substringToIndex:last.location] stringByAppendingString:@"…"];
    }
    *text = said;
    return smallest;
}

/* The report's texts sized for the label's: what its parameters are then. */
static NSDictionary *LBFitTexts(RDLReport *report, LBLabelText *label) {
    NSMutableDictionary *parameters = [@{ @"Code" : label.code, @"Title" : label.title, @"Detail" : label.detail } mutableCopy];
    for (RDLItem *item in report.body.items) {
        if (![item isKindOfClass:[RDLTextbox class]]) continue;
        RDLTextRun *run = ((RDLTextbox *)item).paragraphs.firstObject.runs.firstObject;
        NSString *value = run.value.source;
        for (NSString *name in parameters.allKeys) {
            if (![value isEqualToString:[NSString stringWithFormat:@"=Parameters!%@.Value", name]] || !run.style.fontSize) continue;
            NSString *text = parameters[name];
            BOOL bold = run.style.fontWeight == RDLFontWeightBold;
            double size = LBFitText(&text, run.style.fontSize.points, item.width * 72, item.height * 72, bold ? LBBoldWidth : LBRegularWidth);
            run.style.fontSize = [RDLLength points:size];
            /* The code's text is the code: never shortened. */
            if (![name isEqualToString:@"Code"]) parameters[name] = text;
        }
    }
    return parameters;
}

- (NSData *)PDFOfLabels:(NSArray<LBLabelText *> *)labels width:(double)millimetresWide height:(double)millimetresHigh
            dotsPerInch:(NSInteger)dotsPerInch error:(NSError **)error {
    @synchronized([LBLabelReport class]) {
#if defined(GNUSTEP) && defined(__linux__)
        /* A server has no display: gnustep-back's headless backend draws
           (gnustep-patches' libgnustep-headless), unless another is asked for. */
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{ @"GSBackend" : @"libgnustep-headless" }];
#endif
        NSMutableArray<RDLLaidOutPage *> *pages = [NSMutableArray array];
        for (LBLabelText *label in labels) {
            /* A report each: a page is drawn by its report's styles, which
               are fitted to the label's texts. */
            RDLReport *report = [self reportForWidth:millimetresWide height:millimetresHigh error:error];
            if (!report) return nil;
            LBFit(report, millimetresWide / 25.4, millimetresHigh / 25.4, dotsPerInch);
            NSArray *its = [RDLGenerator pagesForReport:report parameters:LBFitTexts(report, label)];
            if (its.count != 1) {
                return LBFail(error, [NSString stringWithFormat:@"The label of %@ takes %lu pages.", label.code, (unsigned long)its.count]), nil;
            }
            [pages addObjectsFromArray:its];
        }
        NSData *pdf = [RDLGenerator renderPages:pages title:@"Labels" usingBackend:[RDLGenerator backendNamed:@"PDF"]];
        if (!pdf.length) return LBFail(error, @"The labels were not drawn."), nil;
        return pdf;
    }
}

@end
