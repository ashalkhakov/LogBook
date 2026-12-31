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
    NSURL *_url;
}

- (instancetype)initWithURL:(NSURL *)url {
    if ((self = [super init])) _url = url;
    return self;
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

- (NSData *)PDFOfLabels:(NSArray<LBLabelText *> *)labels width:(double)millimetresWide height:(double)millimetresHigh
            dotsPerInch:(NSInteger)dotsPerInch error:(NSError **)error {
    @synchronized([LBLabelReport class]) {
#if defined(GNUSTEP) && defined(__linux__)
        /* A server has no display: gnustep-back's headless backend draws
           (gnustep-patches' libgnustep-headless), unless another is asked for. */
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{ @"GSBackend" : @"libgnustep-headless" }];
#endif
        NSString *xml = [NSString stringWithContentsOfURL:_url encoding:NSUTF8StringEncoding error:error];
        RDLReport *report = xml ? [RDLParser reportFromXMLString:xml error:error] : nil;
        if (!report) return nil;
        if (!(report.page.pageWidth > 0 && report.page.pageHeight > 0)) return LBFail(error, @"The label's report has no page size."), nil;
        LBFit(report, millimetresWide / 25.4, millimetresHigh / 25.4, dotsPerInch);
        NSMutableArray<RDLLaidOutPage *> *pages = [NSMutableArray array];
        for (LBLabelText *label in labels) {
            NSArray *its = [RDLGenerator pagesForReport:report
                                             parameters:@{ @"Code" : label.code, @"Title" : label.title, @"Detail" : label.detail }];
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
