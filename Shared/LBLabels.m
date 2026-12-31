#import "LBLabels.h"
#import "LBProcedures.h"
#import "StockItem+CoreDataClass.h"

static NSArray<NSSortDescriptor *> *LBSortedBy(NSString *key, BOOL ascending) {
    return @[ [NSSortDescriptor sortDescriptorWithKey:key ascending:ascending] ];
}

/* The thing's label, made the first time: named by it, so that two made
   at once are one. */
static Label *LBLabelPrinted(NSManagedObject<LBLabelled> *thing, Printer *printer, NSDate *moment) {
    [(NSManagedObject<LBTagged> *)thing lb_tagMadeIfNone];
    Label *label = thing.label;
    if (!label) {
        label = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Label class])
                                              inManagedObjectContext:thing.managedObjectContext];
        label.id = LBNamedUUID([NSString stringWithFormat:@"label of %@", thing.id.UUIDString]);
        thing.label = label;
    }
    label.printer = printer;
    label.printedAt = moment;
    label.stuckOnAt = nil;
    return label;
}

static NSString *LBLabelState(Label *label) {
    return !label || label.isDeleted ? @"" : label.lb_isToStickOn ? @"To stick on" : @"Stuck on";
}

@implementation Location (LBLabels)
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbLabelState { return [NSSet setWithObjects:@"label", @"label.stuckOnAt", nil]; }
- (NSString *)lbLabelState { return LBLabelState(self.label); }
- (Catalog *)lb_labelCatalog { return self.warehouse.catalog; }
- (NSArray<Printer *> *)lb_labelPrinters { return self.lb_labelCatalog.lb_printers ?: @[]; }
- (void)lb_isPrintedOn:(Printer *)printer {}
- (NSString *)lb_labelTitle { return self.locationName ?: @""; }
- (NSString *)lb_labelDetail {
    NSMutableArray *names = [NSMutableArray array];
    for (Location *at = self.container; at; at = at.container) [names insertObject:at.locationName ?: @"" atIndex:0];
    if (self.warehouse) [names insertObject:self.warehouse.warehouseName ?: @"" atIndex:0];
    return [names componentsJoinedByString:@" / "];
}
- (Label *)lb_labelPrintedOn:(Printer *)printer at:(NSDate *)moment { return LBLabelPrinted(self, printer, moment); }
@end

@implementation StockUnit (LBLabels)
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbLabelState { return [NSSet setWithObjects:@"label", @"label.stuckOnAt", nil]; }
- (NSString *)lbLabelState { return LBLabelState(self.label); }
- (Catalog *)lb_labelCatalog { return self.stockItem.catalog; }
- (NSArray<Printer *> *)lb_labelPrinters { return self.lb_labelCatalog.lb_printers ?: @[]; }
- (void)lb_isPrintedOn:(Printer *)printer {}
- (NSString *)lb_labelTitle { return self.stockItem.itemName ?: @""; }
- (NSString *)lb_labelDetail { return self.serialNumber.length ? [@"S/N " stringByAppendingString:self.serialNumber] : @""; }
- (Label *)lb_labelPrintedOn:(Printer *)printer at:(NSDate *)moment { return LBLabelPrinted(self, printer, moment); }
@end

@implementation FunctionalLocation (LBLabels)
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbLabelState { return [NSSet setWithObjects:@"label", @"label.stuckOnAt", nil]; }
- (NSString *)lbLabelState { return LBLabelState(self.label); }
- (Catalog *)lb_labelCatalog { return self.labelCatalog; }
- (NSArray<Printer *> *)lb_labelPrinters {
    return self.labelCatalog ? self.labelCatalog.lb_printers
        : [Printer lb_where:nil sortedBy:LBSortedBy(@"printerName", YES) inContext:self.managedObjectContext error:NULL] ?: @[];
}
- (void)lb_isPrintedOn:(Printer *)printer {
    if (!self.labelCatalog) self.labelCatalog = printer.catalog;
}
- (NSString *)lb_labelTitle { return self.placeName ?: @""; }
- (NSString *)lb_labelDetail {
    NSMutableArray *names = [NSMutableArray array];
    for (FunctionalLocation *at = self.container; at && names.count < 8; at = at.container) [names insertObject:at.placeName ?: @"" atIndex:0];
    return [names componentsJoinedByString:@" / "];
}
- (Label *)lb_labelPrintedOn:(Printer *)printer at:(NSDate *)moment { return LBLabelPrinted(self, printer, moment); }
@end

BOOL LBGiveCode(NSManagedObject<LBLabelled> *thing, NSString *code, NSError **error) {
    NSString *read = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!read.length) return LBFail(error, @"Say which code.");
    NSManagedObject<LBLabelled> *had = (NSManagedObject<LBLabelled> *)[LBTags thingTagged:read inContext:thing.managedObjectContext];
    if (had == thing) return YES;
    if (had) {
        had.assetTag = nil;
        if (had.label) [thing.managedObjectContext deleteObject:had.label];
    }
    /* Its own label, printed with the code it had, is no longer its. */
    if (thing.label) [thing.managedObjectContext deleteObject:thing.label];
    thing.assetTag = read;
    return YES;
}

@implementation LBCodeMove

- (instancetype)initWithThing:(NSManagedObject<LBLabelled> *)thing from:(NSManagedObject<LBLabelled> *)from code:(NSString *)code {
    if ((self = [super init])) {
        _thing = thing;
        _from = from;
        _code = [code copy];
    }
    return self;
}

- (NSString *)question {
    return [NSString stringWithFormat:@"Move the label %@ to %@?", _code, _thing.lb_labelTitle];
}

- (NSString *)consequence {
    return [NSString stringWithFormat:@"It is on %@, which is left with no label. What was recorded of each stays its own.", _from.lb_labelTitle];
}

@end

@implementation NSManagedObjectContext (LBCodeMoves)

- (NSArray<LBCodeMove *> *)lb_takeBackCodesInUse {
    NSMutableArray<LBCodeMove *> *moves = [NSMutableArray array];
    for (NSManagedObject<LBLabelled> *thing in (NSArray *)[self lb_newlyTagged]) {
        NSManagedObject<LBLabelled> *from = (NSManagedObject<LBLabelled> *)[LBTags thingTagged:thing.assetTag besides:thing inContext:self];
        /* Typed on two new things: the rule's to refuse. */
        if (!from || from.isInserted) continue;
        [moves addObject:[[LBCodeMove alloc] initWithThing:thing from:from code:thing.assetTag]];
        id was = thing.isInserted ? nil : [thing committedValuesForKeys:@[ @"assetTag" ]][@"assetTag"];
        thing.assetTag = [was isKindOfClass:[NSString class]] ? was : nil;
    }
    return moves;
}

@end

@implementation Label (LBLabels)
- (NSManagedObject<LBLabelled> *)lb_thing {
    return self.location ?: self.stockUnit ?: (NSManagedObject<LBLabelled> *)self.functionalLocation;
}
+ (NSArray<Label *> *)lb_toStickOnInContext:(NSManagedObjectContext *)context {
    return [Label lb_where:[NSPredicate predicateWithFormat:@"stuckOnAt == nil"] sortedBy:LBSortedBy(@"printedAt", NO) inContext:context error:NULL] ?: @[];
}
- (BOOL)lb_isToStickOn { return self.stuckOnAt == nil; }
- (void)lb_stuckOnAt:(NSDate *)moment { self.stuckOnAt = moment; }
- (NSString *)lbTitle { return self.lb_thing.lb_labelTitle ?: @""; }
- (NSString *)lbDetail { return self.lb_thing.lb_labelDetail ?: @""; }
- (NSString *)lbCode { return self.lb_thing.assetTag ?: @""; }
@end

@implementation Printer (LBLabels)
+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbTitle {
    return [NSSet setWithObjects:@"printerName", @"labelWidth", @"labelHeight", nil];
}
- (NSString *)lbTitle {
    return [NSString stringWithFormat:@"%@ (%@ × %@ mm)", self.printerName ?: @"", self.labelWidth ?: @"?", self.labelHeight ?: @"?"];
}
@end

@implementation Catalog (LBLabels)

- (NSArray<Printer *> *)lb_printers {
    return [Printer lb_where:[NSPredicate predicateWithFormat:@"catalog == %@", self] sortedBy:LBSortedBy(@"printerName", YES)
                   inContext:self.managedObjectContext error:NULL] ?: @[];
}

- (Printer *)lb_newPrinterNamed:(NSString *)name {
    Printer *printer = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Printer class])
                                                     inManagedObjectContext:self.managedObjectContext];
    printer.id = [NSUUID UUID];
    printer.catalog = self;
    printer.printerName = name;
    printer.printerAddress = @"";
    printer.labelWidth = [NSDecimalNumber decimalNumberWithString:@"76.2"];
    printer.labelHeight = [NSDecimalNumber decimalNumberWithString:@"88.9"];
    printer.dotsPerInch = 203;
    return printer;
}

- (NSArray<Label *> *)lb_labelsToStickOn {
    NSPredicate *waiting = [NSPredicate predicateWithFormat:@"stuckOnAt == nil AND (location.warehouse.catalog == %@ OR stockUnit.stockItem.catalog == %@ "
                                                            @"OR functionalLocation.labelCatalog == %@)", self, self, self];
    return [Label lb_where:waiting sortedBy:LBSortedBy(@"printedAt", NO) inContext:self.managedObjectContext error:NULL] ?: @[];
}

@end

@implementation NSManagedObjectContext (LBLabels)

- (void)lb_removeLabelsOfNothing {
    NSMutableSet<Label *> *gone = [NSMutableSet set];
    for (NSManagedObject *object in self.deletedObjects) {
        if (![object conformsToProtocol:@protocol(LBLabelled)]) continue;
        Label *label = ((id<LBLabelled>)object).label;
        if (label) [gone addObject:label];
    }
    /* Taken off it already, as the deletion was worked out. */
    for (NSManagedObject *object in self.updatedObjects) {
        if ([object isKindOfClass:[Label class]] && !((Label *)object).lb_thing) [gone addObject:(Label *)object];
    }
    /* Its thing has another code now, or none: what was printed is not its. */
    for (NSManagedObject *object in self.updatedObjects) {
        if (![object conformsToProtocol:@protocol(LBLabelled)] || !object.changedValues[@"assetTag"]) continue;
        id was = [object committedValuesForKeys:@[ @"assetTag" ]][@"assetTag"];
        if (![was isKindOfClass:[NSString class]] || [was isEqual:((id<LBLabelled>)object).assetTag]) continue;
        Label *label = ((id<LBLabelled>)object).label;
        if (label && !label.isInserted && !label.changedValues[@"printedAt"]) [gone addObject:label];
    }
    for (Label *label in gone) {
        if (!label.isDeleted) [self deleteObject:label];
    }
}

@end
