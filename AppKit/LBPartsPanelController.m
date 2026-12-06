#import "LBPartsPanelController.h"
#import "LBStockProcedures.h"
#import "LBStockDisplay.h"
#import "LBDisplay.h"
#import "LBProcedures.h"
#import "Service+CoreDataClass.h"

@interface LBPartsPanelController ()
@property (nonatomic, readwrite, copy) NSArray<SaleLine *> *parts;
@end

@implementation LBPartsPanelController

- (instancetype)initWithEvent:(Event *)event {
    if ((self = [super initWithWindowNibName:@"Parts"])) {
        _event = event;
        _parts = @[];
        _quantityText = @"1";
        NSManagedObjectContext *context = event.managedObjectContext;
        _locations = [self all:[Location class] in:context sortedBy:@"lbTitle"];
        _items = [self all:[StockItem class] in:context sortedBy:@"lbTitle"];
        _chosenItem = _items.firstObject;
        [self listParts];
    }
    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    /* A work order not done yet: its parts reserved, shipped once done. */
    NSString *state = [_event isKindOfClass:[Service class]] ? ((Service *)_event).workState : nil;
    BOOL reserved = state && ![state isEqualToString:LBWorkDone] && ![state isEqualToString:LBWorkClosed];
    self.window.title = [NSString stringWithFormat:reserved ? @"Parts reserved for %@" : @"Parts of %@", _event.lbTitle ?: @"the record"];
}

- (NSArray *)all:(Class)cls in:(NSManagedObjectContext *)context sortedBy:(NSString *)key {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    NSArray *found = [context executeFetchRequest:fetch error:NULL] ?: @[];
    return [found sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:key ascending:YES
                                                                                selector:@selector(localizedCaseInsensitiveCompare:)] ]];
}

- (void)listParts {
    self.parts = _event.lb_parts;
}

- (Location *)partsLocation {
    return [_event lb_partsLocationAmong:_locations];
}

- (void)setPartsLocation:(Location *)location {
    [self willChangeValueForKey:@"partsLocation"];
    [_event lb_takePartsFrom:location];
    [self didChangeValueForKey:@"partsLocation"];
}

- (void)refuse:(NSString *)why {
    _lastError = LBRefusal(why);
    if (!_quiet) [self presentError:_lastError];
}

- (IBAction)usePart:(id)sender {
    if (self.isWindowLoaded && ![self.window makeFirstResponder:nil]) return;
    StockItem *item = _chosenItem;
    NSDecimalNumber *quantity = _quantityText.length ? [NSDecimalNumber decimalNumberWithString:_quantityText locale:[NSLocale currentLocale]] : nil;
    if (!item) return [self refuse:@"Choose what was used."];
    if (!quantity || quantity == [NSDecimalNumber notANumber]) return [self refuse:@"Say how many: a number."];
    NSError *error = nil;
    if (![_event lb_usePart:item quantity:quantity among:_locations error:&error]) return [self refuse:error.localizedDescription];
    _lastError = nil;
    [self willChangeValueForKey:@"partsLocation"];
    [self didChangeValueForKey:@"partsLocation"];
    [self listParts];
}

/* The parts so many were used of, by whoever entered the event. */
- (void)set:(NSArray<SaleLine *> *)lines used:(NSDecimalNumber *)used {
    NSDate *now = [NSDate date];
    for (SaleLine *line in lines) {
        NSError *error = nil;
        if (![_event lb_setUsed:used ofPart:line by:_event.enteredBy at:now error:&error]) {
            [self listParts];
            return [self refuse:error.localizedDescription];
        }
    }
    _lastError = nil;
    [self listParts];
}

- (IBAction)setUsed:(id)sender {
    if (self.isWindowLoaded && ![self.window makeFirstResponder:nil]) return;
    if (_partList.selectedObjects.count != 1) return [self refuse:@"Choose a part."];
    NSDecimalNumber *used = _quantityText.length ? [NSDecimalNumber decimalNumberWithString:_quantityText locale:[NSLocale currentLocale]] : nil;
    if (!used || used == [NSDecimalNumber notANumber]) return [self refuse:@"Say how many: a number."];
    [self set:_partList.selectedObjects used:used];
}

- (IBAction)removePart:(id)sender {
    [self set:_partList.selectedObjects used:[NSDecimalNumber zero]];
}

- (IBAction)done:(id)sender {
    [self close];
}

@end
