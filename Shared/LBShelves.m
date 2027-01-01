#import "LBShelves.h"
#import "LBStockProcedures.h"

const NSUInteger LBMostShelves = 200;

static NSString *LBTrimmed(NSString *text) {
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

static BOOL LBIsNumber(NSString *text) {
    return text.length && text.length <= 6
           && [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location == NSNotFound;
}

static BOOL LBIsLetter(NSString *text) {
    return text.length == 1 && [@"ABCDEFGHIJKLMNOPQRSTUVWXYZ" rangeOfString:text.uppercaseString].location != NSNotFound;
}

/* From the first to the last, one letter or number at a time: nil where
   they are not of a kind, or the last comes before the first. */
static NSArray<NSString *> *LBRun(NSString *from, NSString *to) {
    NSString *first = LBTrimmed(from), *last = LBTrimmed(to);
    if (!first.length) return last.length ? nil : @[];
    if (!last.length) last = first;
    NSMutableArray<NSString *> *run = [NSMutableArray array];
    if (LBIsLetter(first) && LBIsLetter(last)) {
        unichar end = [last.uppercaseString characterAtIndex:0];
        for (unichar at = [first.uppercaseString characterAtIndex:0]; at <= end; at++) [run addObject:[NSString stringWithFormat:@"%C", at]];
    } else if (LBIsNumber(first) && LBIsNumber(last)) {
        /* No more than can be added, and one: that it is too many shows. */
        for (NSInteger at = first.integerValue; at <= last.integerValue && run.count <= LBMostShelves; at++) {
            [run addObject:[NSString stringWithFormat:@"%0*ld", (int)first.length, (long)at]];
        }
    }
    return run.count ? run : nil;
}

@implementation LBShelves

- (instancetype)initInWarehouse:(Warehouse *)warehouse within:(Location *)within {
    if ((self = [super init])) {
        _warehouse = warehouse;
        _within = within;
        _firstSection = @"A";
        _lastSection = @"D";
        _firstShelf = @"1";
        _lastShelf = @"5";
    }
    return self;
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingSummary {
    return [NSSet setWithObjects:@"within", @"rack", @"firstSection", @"lastSection", @"firstShelf", @"lastShelf", nil];
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingCanAdd {
    return [self keyPathsForValuesAffectingSummary];
}

- (NSArray<NSString *> *)names {
    NSArray<NSString *> *sections = LBRun(_firstSection, _lastSection), *shelves = LBRun(_firstShelf, _lastShelf);
    if (!sections || !shelves) return @[];
    if (!sections.count) return shelves;
    if (!shelves.count) return sections;
    NSString *between = LBIsNumber(sections[0]) == LBIsNumber(shelves[0]) ? @"-" : @"";
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *section in sections) {
        for (NSString *shelf in shelves) [names addObject:[NSString stringWithFormat:@"%@%@%@", section, between, shelf]];
    }
    return names;
}

/* The rack of that name there already. */
- (Location *)rackThere {
    return [_warehouse lb_locationNamed:LBTrimmed(_rack) within:_within];
}

/* The names of those not there yet. */
- (NSArray<NSString *> *)newNames {
    BOOL named = LBTrimmed(_rack).length > 0;
    Location *rack = named ? [self rackThere] : _within;
    if (named && !rack) return self.names;
    NSMutableArray *missing = [NSMutableArray array];
    for (NSString *name in self.names) {
        if (![_warehouse lb_locationNamed:name within:rack]) [missing addObject:name];
    }
    return missing;
}

- (NSString *)problem {
    if (!LBRun(_firstSection, _lastSection)) return @"Sections go from a letter to a later one, or from a number to a higher one: A to D.";
    if (!LBRun(_firstShelf, _lastShelf)) return @"Shelves go from a number to a higher one, or from a letter to a later one: 1 to 5.";
    NSArray *names = self.names;
    if (!names.count) return @"Say which sections, or which shelves.";
    if (names.count > LBMostShelves) return [NSString stringWithFormat:@"That is more than %lu at once.", (unsigned long)LBMostShelves];
    if (![self newNames].count) return @"They are all there already.";
    return nil;
}

- (BOOL)canAdd {
    return !self.problem;
}

- (NSString *)summary {
    NSString *problem = self.problem;
    if (problem) return problem;
    NSArray<NSString *> *names = [self newNames];
    NSString *rack = LBTrimmed(_rack);
    BOOL newRack = rack.length && ![self rackThere];
    NSUInteger makes = names.count + (newRack ? 1 : 0), there = self.names.count - names.count;
    NSString *listed = names.count <= 4 ? [names componentsJoinedByString:@", "]
                                        : [NSString stringWithFormat:@"%@, %@, %@ … %@", names[0], names[1], names[2], names.lastObject];
    NSMutableString *said = [NSMutableString stringWithFormat:@"Makes %lu location%@: ", (unsigned long)makes, makes == 1 ? @"" : @"s"];
    if (newRack) [said appendFormat:@"%@, and in it ", rack];
    [said appendFormat:@"%@.", listed];
    if (there) [said appendFormat:@" %lu there already stay%@ as %@.", (unsigned long)there, there == 1 ? @"s" : @"", there == 1 ? @"it is" : @"they are"];
    return said;
}

- (NSArray<Location *> *)add {
    if (self.problem) return @[];
    NSArray<NSString *> *names = [self newNames];
    NSMutableArray<Location *> *made = [NSMutableArray array];
    Location *within = _within;
    NSString *rack = LBTrimmed(_rack);
    if (rack.length) {
        within = [self rackThere];
        if (!within) {
            within = [_warehouse lb_newLocationNamed:rack within:_within];
            [made addObject:within];
        }
    }
    for (NSString *name in names) [made addObject:[_warehouse lb_newLocationNamed:name within:within]];
    return made;
}

@end
