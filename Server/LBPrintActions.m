#import "LBPrintActions.h"
#import "LBActions.h"
#import "LBPermissions.h"
#import "LBProcedures.h"
#import <ODataKit/ODataError.h>

static LBLabelReport *LBReport;
static LBPrintAllowance *LBAllowance;

/* As many as a person sticks on after one print. */
static const NSUInteger LBMostLabels = 200;

void LBSetUpPrinting(LBLabelReport *report, LBPrintAllowance *allowance) {
    LBReport = report;
    LBAllowance = allowance;
}

@implementation Printer (LBPrintActions)

+ (NSDictionary<NSString *, NSString *> *)ODataOperationTypes {
    return @{ @"printLabelsWithLocations:units:places:reply:" : @"Collection(Default.Label)",
              @"printLabelsWithLocations:units:places:reply:.locations" : @"Edm.Untyped",
              @"printLabelsWithLocations:units:places:reply:.units" : @"Edm.Untyped",
              @"printLabelsWithLocations:units:places:reply:.places" : @"Edm.Untyped" };
}

/* The labels drawn and sent to it. */
- (BOOL)lb_print:(NSArray<LBLabelText *> *)labels named:(NSString *)jobName error:(NSError **)error {
    double width = self.labelWidth.doubleValue, height = self.labelHeight.doubleValue;
    LBPrintQueue *queue = [LBPrintQueue queueAt:self.printerAddress allowed:LBAllowance error:error];
    NSData *pdf = queue ? [LBReport PDFOfLabels:labels width:width height:height dotsPerInch:self.dotsPerInch error:error] : nil;
    return pdf && [queue printPDF:pdf named:jobName width:width height:height error:error];
}

/* The things of the class the ids name, added; NO, the reply failed, for
   one that is none of this catalog's. */
- (BOOL)lb_add:(NSArray *)ids of:(Class)cls to:(NSMutableArray *)things reply:(ODataReply *)reply {
    if (!ids || (id)ids == [NSNull null]) return YES;
    for (id each in [ids isKindOfClass:[NSArray class]] ? ids : @[ [NSNull null] ]) {
        NSManagedObject<LBLabelled> *thing = [each isKindOfClass:[NSString class]] ? [cls lb_withID:each inContext:self.managedObjectContext] : nil;
        if (!thing || thing.lb_labelCatalog != self.catalog) {
            [reply failWithError:ODataServiceError(400, @"Locations, Units and Places are the ids of those of the printer's catalog: [\"<id>\", ...]")];
            return NO;
        }
        if (!LBHolds(reply.request, @"labeller", thing)) {
            [reply failWithError:ODataServiceError(403, [NSString stringWithFormat:@"The labels of %@ are printed by who works there", thing.lb_labelTitle])];
            return NO;
        }
        if (![things containsObject:thing]) [things addObject:thing];
    }
    return YES;
}

- (NSArray<Label *> *)printLabelsWithLocations:(NSArray *)locations units:(NSArray *)units places:(NSArray *)places
                                           reply:(ODataReply *)reply {
    NSMutableArray<NSManagedObject<LBLabelled> *> *things = [NSMutableArray array];
    if (![self lb_add:locations of:[Location class] to:things reply:reply] || ![self lb_add:units of:[StockUnit class] to:things reply:reply]
        || ![self lb_add:places of:[FunctionalLocation class] to:things reply:reply]) return nil;
    NSError *error = nil;
    if (!things.count || things.count > LBMostLabels) {
        LBFail(&error, things.count ? [NSString stringWithFormat:@"Print at most %lu labels at once.", (unsigned long)LBMostLabels]
                                    : @"Say what to print the labels of.");
        return LBRefuseReply(reply, error), nil;
    }
    LBActsIn(self.managedObjectContext, reply.request);
    NSDate *now = [NSDate date];
    NSMutableArray<Label *> *labels = [NSMutableArray array];
    NSMutableArray<LBLabelText *> *texts = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in things) {
        [labels addObject:[thing lb_labelPrintedOn:self at:now]];
        [texts addObject:[LBLabelText textWithCode:thing.assetTag ?: @"" title:thing.lb_labelTitle detail:thing.lb_labelDetail]];
    }
    /* What would not be saved is not printed either. */
    if (![self.managedObjectContext lb_prepareForSave:&error]
        || ![self lb_print:texts named:[NSString stringWithFormat:@"LogBook: %lu labels", (unsigned long)texts.count] error:&error]) {
        return LBRefuseReply(reply, error), nil;
    }
    return labels;
}

- (void)testPrint:(ODataReply *)reply {
    LBLabelText *text = [LBLabelText textWithCode:@"LOGBOOK-TEST" title:self.printerName ?: @"" detail:@"A test of the printer"];
    NSError *error = nil;
    if (![self lb_print:@[ text ] named:@"LogBook: test" error:&error]) LBRefuseReply(reply, error);
}

@end

/* The code given to the thing by who is responsible for it, and for what
   has it now. */
static void LBTakeCode(NSManagedObject<LBLabelled> *thing, NSString *code, NSString *from, ODataReply *reply) {
    NSManagedObject<LBTagged> *has = [LBTags thingTagged:code inContext:thing.managedObjectContext];
    if (has && (id)has != thing) {
        NSUUID *said = from.length ? [[NSUUID alloc] initWithUUIDString:from] : nil;
        NSString *title = ((NSManagedObject<LBLabelled> *)has).lb_labelTitle;
        if (![[has valueForKey:@"id"] isEqual:said])
            return [reply failWithError:ODataServiceError(400, [NSString stringWithFormat:@"The code %@ is on %@ already.", code, title])];
        if (!LBHolds(reply.request, @"tagger", has))
            return [reply failWithError:ODataServiceError(403, [NSString stringWithFormat:@"The code is on %@: only who is responsible for that takes it", title])];
    }
    LBActsIn(thing.managedObjectContext, reply.request);
    NSError *error = nil;
    if (!LBGiveCode(thing, code, &error)) LBRefuseReply(reply, error);
}

@implementation Location (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
@end

@implementation StockUnit (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
@end

@implementation FunctionalLocation (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
@end
