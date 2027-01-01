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

/* Done in a context of its own, over the request's store, one at a time:
   what comes out of a printer is not taken back, so two asked for at once
   must neither get one code nor spoil each other's save. NO, the reply
   failed. */
static BOOL LBOneAtATime(ODataReply *reply, NSManagedObjectContext *asked, BOOL (^work)(NSManagedObjectContext *context, NSError **error)) {
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
    context.persistentStoreCoordinator = asked.persistentStoreCoordinator;
    __block BOOL done = NO;
    __block NSError *failure = nil;
    @synchronized ([CodePool class]) {
        [context performBlockAndWait:^{
            NSError *why = nil;
            LBActsIn(context, reply.request);
            done = work(context, &why);
            failure = why;
        }];
    }
    if (!done) LBRefuseReply(reply, failure);
    return done;
}

/* The things, in the context. */
static NSArray<NSManagedObject<LBLabelled> *> *LBThere(NSArray<NSManagedObjectID *> *ids, NSManagedObjectContext *context, NSError **error) {
    NSMutableArray *things = [NSMutableArray array];
    for (NSManagedObjectID *each in ids) {
        id thing = [context existingObjectWithID:each error:error];
        if (!thing) return nil;
        [things addObject:thing];
    }
    return things;
}

/* Each given the next code of its kind where it has none, and that saved. */
static BOOL LBMakeCodes(NSArray<NSManagedObject<LBLabelled> *> *things, NSManagedObjectContext *context, NSError **error) {
    for (NSManagedObject<LBTagged> *thing in (NSArray *)things) {
        if (![thing lb_tagMadeIfNone].length) return LBFail(error, @"There is no code to give it.");
    }
    if (!context.hasChanges) return YES;
    [context lb_keepChangedTagsBy:LBWriterIn(context) at:[NSDate date]];
    return [context lb_prepareForSave:error] && [context save:error];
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
   one there is not, or that is not theirs to label. */
- (BOOL)lb_add:(NSArray *)ids of:(Class)cls to:(NSMutableArray *)things reply:(ODataReply *)reply {
    if (!ids || (id)ids == [NSNull null]) return YES;
    for (id each in [ids isKindOfClass:[NSArray class]] ? ids : @[ [NSNull null] ]) {
        NSManagedObject<LBLabelled> *thing = [each isKindOfClass:[NSString class]] ? [cls lb_withID:each inContext:self.managedObjectContext] : nil;
        if (!thing) {
            [reply failWithError:ODataServiceError(400, @"Locations, Units and Places are the ids of those to print: [\"<id>\", ...]")];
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
    NSArray<NSManagedObjectID *> *ids = [things valueForKey:@"objectID"];
    NSManagedObjectID *its = self.objectID;
    __block NSArray<NSManagedObjectID *> *printed = nil;
    BOOL done = LBOneAtATime(reply, self.managedObjectContext, ^BOOL(NSManagedObjectContext *context, NSError **why) {
        Printer *printer = (Printer *)[context existingObjectWithID:its error:why];
        NSArray<NSManagedObject<LBLabelled> *> *there = printer ? LBThere(ids, context, why) : nil;
        if (!there || !LBMakeCodes(there, context, why)) return NO;
        NSDate *now = [NSDate date];
        NSMutableArray<Label *> *labels = [NSMutableArray array];
        NSMutableArray<LBLabelText *> *texts = [NSMutableArray array];
        for (NSManagedObject<LBLabelled> *thing in there) {
            [labels addObject:[thing lb_labelPrintedOn:printer at:now]];
            [texts addObject:[LBLabelText textWithCode:thing.assetTag ?: @"" title:thing.lb_labelTitle detail:thing.lb_labelDetail]];
        }
        /* What would not be saved is not printed either; printed, it is
           saved over what else was changed of the same rows meanwhile. */
        if (![context lb_prepareForSave:why]
            || ![printer lb_print:texts named:[NSString stringWithFormat:@"LogBook: %lu labels", (unsigned long)texts.count] error:why]) return NO;
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
        if (![context save:why]) return NO;
        printed = [labels valueForKey:@"objectID"];
        return YES;
    });
    if (!done) return nil;
    NSMutableArray<Label *> *labels = [NSMutableArray array];
    for (NSManagedObjectID *each in printed) {
        Label *label = (Label *)[self.managedObjectContext existingObjectWithID:each error:NULL];
        if (!label) continue;
        [self.managedObjectContext refreshObject:label mergeChanges:NO];
        [labels addObject:label];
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

static void LBMakeCodeOf(NSManagedObject<LBLabelled> *thing, ODataReply *reply) {
    NSArray *ids = @[ thing.objectID ];
    LBOneAtATime(reply, thing.managedObjectContext, ^BOOL(NSManagedObjectContext *context, NSError **error) {
        NSArray *there = LBThere(ids, context, error);
        return there && LBMakeCodes(there, context, error);
    });
}

@implementation Location (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
- (void)makeCode:(ODataReply *)reply { LBMakeCodeOf(self, reply); }
@end

@implementation StockUnit (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
- (void)makeCode:(ODataReply *)reply { LBMakeCodeOf(self, reply); }
@end

@implementation FunctionalLocation (LBCodeActions)
- (void)takeCodeWithCode:(NSString *)code from:(NSString *)from reply:(ODataReply *)reply { LBTakeCode(self, code, from, reply); }
- (void)makeCode:(ODataReply *)reply { LBMakeCodeOf(self, reply); }
@end
