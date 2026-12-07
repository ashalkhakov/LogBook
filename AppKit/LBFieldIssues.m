#import "LBFieldIssues.h"
#import "LBTiming.h"
#import "LBFormValues.h"
#import "LBRuleIssues.h"
#import <objc/runtime.h>
#import <ORMRuntime/ORMForm.h>
#import <ORMRuntime/ORMFormSession.h>

/* A field: the control, the object its controller's selection is (a
   record's, behind its form values), the property it shows; and of a
   form's values, those and the element it shows. */
@interface LBIssueField : NSObject
@property (nonatomic, weak) NSView *view;
@property (nonatomic, strong) NSManagedObject *object;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) LBFormValues *values;
@property (nonatomic, copy) NSString *element;
@end

@implementation LBIssueField
@end

static NSColor *LBInvalidColor(void) {
    if ([[NSColor class] respondsToSelector:@selector(systemRedColor)]) return [[NSColor class] performSelector:@selector(systemRedColor)];
    return [NSColor redColor];
}

static char LBLabelWas, LBFieldWas, LBMark, LBLine, LBGap, LBProblems;

/* A refused save's problems of a form's values, by element: what was said,
   and the value the element had then. */
static NSMutableDictionary<NSString *, NSArray *> *LBProblemsOf(LBFormValues *values) {
    NSMutableDictionary *problems = objc_getAssociatedObject(values, &LBProblems);
    if (!problems) {
        problems = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(values, &LBProblems, problems, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return problems;
}

static BOOL LBNoValue(id value) {
    return value == nil || value == [NSNull null] || ([value isKindOfClass:[NSString class]] && ![value length])
           || ([value respondsToSelector:@selector(count)] && ![value count]);
}

static BOOL LBSameValue(id a, id b) {
    return a == b || [a isEqual:b];
}

/* The ✱ before a required field's label: a 14-point grey disc with a
   six-spoke asterisk, drawn with NSBezierPath, alike on Apple and GNUstep. */
@interface LBRequiredMark : NSView
@end

@implementation LBRequiredMark

- (void)drawRect:(NSRect)dirtyRect {
    NSRect disc = NSInsetRect(NSMakeRect(1, 1, 14, 14), 0.5, 0.5);
    [[NSColor colorWithCalibratedWhite:0.55 alpha:1.0] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:disc] fill];
    NSBezierPath *star = [NSBezierPath bezierPath];
    for (int spoke = 0; spoke < 3; spoke++) {
        CGFloat angle = M_PI / 2 + spoke * M_PI / 3;
        [star moveToPoint:NSMakePoint(NSMidX(disc) + 4 * cos(angle), NSMidY(disc) + 4 * sin(angle))];
        [star lineToPoint:NSMakePoint(NSMidX(disc) - 4 * cos(angle), NSMidY(disc) - 4 * sin(angle))];
    }
    star.lineWidth = 1.6;
    star.lineCapStyle = NSLineCapStyleRound;
    [[NSColor whiteColor] setStroke];
    [star stroke];
}

@end

/* A label's text and colour as the window has it. */
static NSArray *LBWasOf(NSTextField *label) {
    NSArray *was = objc_getAssociatedObject(label, &LBLabelWas);
    if (!was) {
        was = @[ label.stringValue ?: @"", label.textColor ?: [NSColor controlTextColor] ];
        objc_setAssociatedObject(label, &LBLabelWas, was, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return was;
}

@implementation LBFieldIssues {
    NSPointerArray *_roots;
    /* The fields with room made under them for a problem. */
    NSHashTable<NSView *> *_spaced;
    /* The controllers whose selection is watched. (Each label's text as
       the window has it, and each field's ⚠, are theirs: associated, so
       gone with them; GNUstep's weak-keyed tables keep a freed key's
       entry.) */
    NSMutableArray *_watched;
    NSDictionary *_issues;
    NSArray *_tabs;
    BOOL _scheduled;
}

- (instancetype)initWithView:(NSView *)root {
    return [self initWithViews:@[ root ]];
}

- (instancetype)initWithViews:(NSArray<NSView *> *)roots {
    if ((self = [super init])) {
        _roots = [NSPointerArray weakObjectsPointerArray];
        for (NSView *root in roots) [_roots addPointer:(__bridge void *)root];
        _watched = [NSMutableArray array];
        _spaced = [NSHashTable weakObjectsHashTable];
        _issues = @{};
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contextChanged:)
                                                     name:NSManagedObjectContextObjectsDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(windowUpdated:)
                                                     name:NSWindowDidUpdateNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    for (id controller in _watched) [controller removeObserver:self forKeyPath:@"selectedObjects"];
}

/* A tab chosen: other fields shown. */
static void LBChosenTabs(NSView *view, NSMutableArray *into) {
    if ([view isKindOfClass:[NSTabView class]]) {
        NSTabViewItem *chosen = [(NSTabView *)view selectedTabViewItem];
        [into addObject:chosen ? [NSValue valueWithNonretainedObject:chosen] : [NSNull null]];
    }
    for (NSView *each in view.subviews) LBChosenTabs(each, into);
}

/* Its views, and the sheets over their windows (a form's sheet, and one
   over that): what it says at. */
- (NSArray<NSView *> *)shownRoots {
    NSMutableArray<NSView *> *shown = [NSMutableArray arrayWithArray:_roots.allObjects];
    NSMutableArray<NSWindow *> *windows = [NSMutableArray array];
    for (NSView *root in _roots.allObjects) if (root.window && ![windows containsObject:root.window]) [windows addObject:root.window];
    for (NSWindow *window in windows) {
        for (NSWindow *sheet = window.attachedSheet; sheet; sheet = sheet.attachedSheet)
            if (sheet.contentView) [shown addObject:sheet.contentView];
    }
    return shown;
}

- (void)windowUpdated:(NSNotification *)note {
    NSArray<NSView *> *roots = [self shownRoots];
    if (!roots.count || ![[roots valueForKey:@"window"] containsObject:note.object]) return;
    NSMutableArray *tabs = [NSMutableArray array];
    for (NSView *root in roots) {
        [tabs addObject:[NSValue valueWithNonretainedObject:root]];
        LBChosenTabs(root, tabs);
    }
    if ([tabs isEqualToArray:_tabs]) return;
    _tabs = tabs;
    [self setNeedsRefresh];
}

- (void)contextChanged:(NSNotification *)note {
    [self setNeedsRefresh];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    [self setNeedsRefresh];
}

- (void)setNeedsRefresh {
    /* A context of another thread's (a sync's) says so on its thread. */
    if (![NSThread isMainThread]) {
        __weak LBFieldIssues *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf setNeedsRefresh]; });
        return;
    }
    if (_scheduled) return;
    _scheduled = YES;
    [self performSelector:@selector(refreshSoon) withObject:nil afterDelay:0];
}

- (void)refreshSoon {
    _scheduled = NO;
    [self refresh];
}

- (NSDictionary *)issues {
    return _issues;
}

#pragma mark Fields

/* Every bound field under the view (a tab view's chosen tab's only). */
- (void)collectFieldsIn:(NSView *)view into:(NSMutableArray<LBIssueField *> *)fields {
    if (view.isHidden) return;
    LBIssueField *field = [self fieldOf:view];
    if (field) [fields addObject:field];
    for (NSView *each in view.subviews) [self collectFieldsIn:each into:fields];
}

- (LBIssueField *)fieldOf:(NSView *)view {
    if (![view isKindOfClass:[NSControl class]] && ![view isKindOfClass:[NSTextView class]]) return nil;
    for (NSString *binding in view.exposedBindings) {
        /* What it shows, not when it is shown or enabled (a label hidden
           with what it names is no field of that). */
        if ([binding hasPrefix:@"hidden"] || [binding hasPrefix:@"enabled"] || [binding hasPrefix:@"editable"] || [binding isEqualToString:@"toolTip"]
            || [binding isEqualToString:@"textColor"])
            continue;
        NSDictionary *info = [view infoForBinding:binding];
        NSString *path = info[NSObservedKeyPathKey];
        id controller = info[NSObservedObjectKey];
        if (![path hasPrefix:@"selection."] || ![controller isKindOfClass:[NSObjectController class]]) continue;
        NSString *key = [path componentsSeparatedByString:@"."][1];
        if (![_watched containsObject:controller]) {
            [_watched addObject:controller];
            [controller addObserver:self forKeyPath:@"selectedObjects" options:0 context:NULL];
        }
        NSArray *chosen = [controller selectedObjects];
        id object = chosen.count == 1 ? chosen.firstObject : nil;
        LBFormValues *values = [object isKindOfClass:[LBFormValues class]] ? object : nil;
        if (values) object = values.object;
        NSString *element = [path componentsSeparatedByString:@"."][1];
        /* A form's values of no object yet (what a submission makes): its
           element's hint and problems, no rules. */
        if (values && !object && [values.session.form elementNamed:element]) {
            LBIssueField *field = [[LBIssueField alloc] init];
            field.view = view;
            field.element = element;
            field.key = element;
            field.values = values;
            return field;
        }
        if (![object isKindOfClass:[NSManagedObject class]] || [(NSManagedObject *)object isDeleted]) continue;
        /* An accessor standing for a property (lb_manufactureYear): that
           property's issues. */
        if ([key hasPrefix:@"lb_"] && ![[(NSManagedObject *)object entity] propertiesByName][key]) key = [key substringFromIndex:3];
        if (![[(NSManagedObject *)object entity] propertiesByName][key]) continue;
        LBIssueField *field = [[LBIssueField alloc] init];
        field.view = view;
        field.object = object;
        field.element = element;
        field.key = key;
        field.values = values;
        return field;
    }
    return nil;
}

/* The label left of the field, on its row: the nearest, of the fields that
   show no value (a price's amount, left of its currency, is no label). */
- (NSTextField *)labelOf:(NSView *)field {
    NSTextField *best = nil;
    NSRect frame = field.frame;
    for (NSView *each in field.superview.subviews) {
        if (each == field || ![each isKindOfClass:[NSTextField class]]) continue;
        NSTextField *text = (NSTextField *)each;
        if (text.isEditable || text.isBezeled) continue;
        if ([text infoForBinding:NSValueBinding]) continue;
        if (fabs(NSMidY(text.frame) - NSMidY(frame)) > 8 || NSMaxX(text.frame) > NSMinX(frame) + 4) continue;
        if (!best || NSMaxX(text.frame) > NSMaxX(best.frame)) best = text;
    }
    return best;
}

/* The checkbox that says an optional field has a value (bound to its
   has_<element>), on its row before it: its label where it has no other. */
- (NSButton *)toggleOf:(NSView *)field {
    NSRect frame = field.frame;
    for (NSView *each in field.superview.subviews) {
        if (each == field || ![each isKindOfClass:[NSButton class]]) continue;
        NSString *path = [each infoForBinding:NSValueBinding][NSObservedKeyPathKey];
        if (![path containsString:@".has_"]) continue;
        if (fabs(NSMidY(each.frame) - NSMidY(frame)) > 8 || NSMaxX(each.frame) > NSMinX(frame) + 4) continue;
        return (NSButton *)each;
    }
    return nil;
}

- (NSView *)requiredMarkOf:(NSView *)field {
    NSView *mark = objc_getAssociatedObject(field, &LBMark);
    return mark.isHidden || !mark.superview ? nil : mark;
}

- (NSTextField *)problemOf:(NSView *)field {
    NSTextField *line = objc_getAssociatedObject(field, &LBLine);
    return line.isHidden || !line.superview ? nil : line;
}

#pragma mark A refused save's problems

- (NSArray<NSString *> *)showProblems:(NSDictionary<NSString *, NSString *> *)problems of:(LBFormValues *)values {
    NSMutableDictionary *kept = LBProblemsOf(values);
    [kept removeAllObjects];
    for (NSString *element in problems) {
        if (!element.length || ![values.session.form elementNamed:element]) continue;
        kept[element] = @[ problems[element], [values valueForKey:element] ?: [NSNull null] ];
    }
    [self refresh];
    NSMutableSet *shown = [NSMutableSet set];
    NSMutableArray<LBIssueField *> *fields = [NSMutableArray array];
    for (NSView *root in [self shownRoots]) [self collectFieldsIn:root into:fields];
    for (LBIssueField *field in fields) if (field.values == values) [shown addObject:field.element];
    NSMutableArray *rest = [NSMutableArray array];
    for (NSString *element in problems) {
        if ([shown containsObject:element]) continue;
        ORMFormElement *known = element.length ? [values.session.form elementNamed:element] : nil;
        [rest addObject:known.label.length ? [NSString stringWithFormat:@"%@: %@", known.label, problems[element]] : problems[element]];
    }
    return rest;
}

/* What a refused save said of the field, while its value is as it was. */
- (NSString *)problemAt:(LBIssueField *)field {
    if (!field.values) return nil;
    NSMutableDictionary *kept = objc_getAssociatedObject(field.values, &LBProblems);
    NSArray *said = kept[field.element];
    if (!said) return nil;
    id was = said[1] == [NSNull null] ? nil : said[1];
    if (!LBSameValue(was, [field.values valueForKey:field.element])) {
        [kept removeObjectForKey:field.element];
        return nil;
    }
    return said[0];
}

#pragma mark Checking

- (void)refresh {
    LBTimed(@"fields' issues", ^{ [self refreshIssues]; });
}

- (void)refreshIssues {
    NSArray<NSView *> *roots = [self shownRoots];
    if (!roots.count) return;
    NSMutableArray<LBIssueField *> *fields = [NSMutableArray array];
    for (NSView *root in roots) [self collectFieldsIn:root into:fields];
    /* Each object checked once: its sentences by key. */
    NSMapTable *byObject = [NSMapTable strongToStrongObjectsMapTable];
    NSMutableDictionary *issues = [NSMutableDictionary dictionary];
    for (LBIssueField *field in fields) {
        if (!field.object || [byObject objectForKey:field.object]) continue;
        NSDictionary *said = [LBRuleIssues issuesOf:field.object];
        [byObject setObject:said forKey:field.object];
        for (NSString *key in said)
            issues[[NSString stringWithFormat:@"%@.%@", field.object.entity.name, key]] = said[key];
    }
    _issues = issues;

    /* A rule of several fields said where it wants a value: at the shown
       fields of its object that have none, not at those that have one. */
    NSMapTable *wanting = [NSMapTable strongToStrongObjectsMapTable];
    for (LBIssueField *field in fields) {
        if (!field.object || !LBNoValue([field.object valueForKey:field.key])) continue;
        NSMutableSet *sentences = [wanting objectForKey:field.object];
        if (!sentences) [wanting setObject:(sentences = [NSMutableSet set]) forKey:field.object];
        [sentences addObjectsFromArray:[[byObject objectForKey:field.object] objectForKey:field.key] ?: @[]];
    }
    for (LBIssueField *field in fields) {
        NSView *view = field.view;
        if (!view) continue;
        NSDictionary *said = field.object ? [byObject objectForKey:field.object] : nil;
        NSMutableArray *sentences = [NSMutableArray arrayWithArray:said[field.key] ?: @[]];
        if (field.object && !LBNoValue([field.object valueForKey:field.key]))
            [sentences removeObjectsInArray:[[wanting objectForKey:field.object] allObjects] ?: @[]];
        NSString *refused = [self problemAt:field];
        if (refused.length && !sentences.count) [sentences addObject:refused];
        /* A checkbox always has a value: never one to give. */
        BOOL required = [view isKindOfClass:[NSButton class]] ? NO
                      : field.object ? [LBRuleIssues isRequired:field.key of:field.object issues:said]
                                     : [field.values.session.form elementNamed:field.element].required;
        NSString *hint = field.values ? [field.values.session.form elementNamed:field.element].hint : nil;
        NSTextField *label = [self labelOf:view];
        if (label) {
            NSArray *was = LBWasOf(label);
            label.textColor = sentences.count ? LBInvalidColor() : was[1];
        }
        [self showHint:hint at:view];
        [self markRequired:required field:view label:label];
        [self showProblem:sentences.count ? [sentences componentsJoinedByString:@"\n"] : nil under:view];
        [_spaced removeObject:view];
    }
    /* Fields no longer shown (a sheet closed, a tab left): their room given
       back. */
    for (NSView *gone in _spaced.allObjects) [self showProblem:nil under:gone];
    [_spaced removeAllObjects];
    for (LBIssueField *field in fields)
        if (field.view && [self problemOf:field.view]) [_spaced addObject:field.view];
}

/* The hint as the field's tip, and as its placeholder where it is a text
   field with none of its own. */
- (void)showHint:(NSString *)hint at:(NSView *)view {
    NSArray *was = objc_getAssociatedObject(view, &LBFieldWas);
    BOOL text = [view isKindOfClass:[NSTextField class]] && [(NSTextField *)view isEditable];
    if (!was) {
        NSString *placeholder = text ? [[(NSTextField *)view cell] placeholderString] : nil;
        was = @[ view.toolTip ?: @"", placeholder ?: @"" ];
        objc_setAssociatedObject(view, &LBFieldWas, was, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    view.toolTip = [was[0] length] ? was[0] : hint.length ? hint : nil;
    if (text) [[(NSTextField *)view cell] setPlaceholderString:[was[1] length] ? was[1] : hint.length ? hint : nil];
}

/* The ✱ just before its label's text (before the field where it has none;
   a checkbox saying its own: before its title). */
- (void)markRequired:(BOOL)required field:(NSView *)field label:(NSTextField *)label {
    LBRequiredMark *mark = objc_getAssociatedObject(field, &LBMark);
    if (!required) {
        mark.hidden = YES;
        return;
    }
    if (!mark) {
        mark = [[LBRequiredMark alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        mark.toolTip = @"Required";
        objc_setAssociatedObject(field, &LBMark, mark, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSRect frame = field.frame;
    CGFloat textLeft = NSMinX(frame) - 2;
    NSButton *toggle = label ? nil : [self toggleOf:field];
    if (label) {
        CGFloat width = ceil(label.attributedStringValue.size.width) + 6;
        textLeft = label.alignment == NSTextAlignmentRight ? NSMaxX(label.frame) - width : NSMinX(label.frame);
    } else if (toggle) {
        CGFloat width = ceil(toggle.attributedTitle.size.width) + 26;
        textLeft = toggle.alignment == NSTextAlignmentRight ? NSMaxX(toggle.frame) - width : NSMinX(toggle.frame);
    }
    mark.frame = NSMakeRect(MAX(0, textLeft - 16), NSMidY(frame) - 8, 16, 16);
    mark.autoresizingMask = NSViewMaxXMargin | (field.autoresizingMask & (NSViewMinYMargin | NSViewMaxYMargin));
    if (mark.superview != field.superview) [field.superview addSubview:mark];
    mark.hidden = NO;
}

/* What is wrong with the field, in red under it, the rows below moved down
   to make room for it (nil: none, the room given back). */
- (void)showProblem:(NSString *)problem under:(NSView *)field {
    NSTextField *line = objc_getAssociatedObject(field, &LBLine);
    CGFloat gap = [objc_getAssociatedObject(field, &LBGap) doubleValue];
    NSView *row = field.superview;
    if (!problem.length || !row) {
        line.hidden = YES;
        if (gap) [self makeRoom:-gap under:field];
        objc_setAssociatedObject(field, &LBGap, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!line) {
        line = [NSTextField labelWithString:@""];
        line.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
        line.textColor = LBInvalidColor();
        [line.cell setWraps:YES];
        [line.cell setLineBreakMode:NSLineBreakByWordWrapping];
        line.selectable = YES;
        line.identifier = @"problemLine";
        objc_setAssociatedObject(field, &LBLine, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    line.stringValue = problem;
    /* As wide as the field; wider where nothing is right of it. */
    BOOL lastColumn = YES;
    for (NSView *each in row.subviews)
        if (each != line && !each.isHidden && ![each isKindOfClass:[LBRequiredMark class]] && ![each.identifier isEqual:@"problemLine"]
            && NSMinX(each.frame) >= NSMaxX(field.frame) - 1)
            lastColumn = NO;
    CGFloat width = lastColumn ? MAX(NSWidth(field.frame), MIN(340, NSWidth(row.bounds) - NSMinX(field.frame) - 8)) : NSWidth(field.frame);
    CGFloat height = ceil([line.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000)].height);
    CGFloat wanted = height + 4;
    line.hidden = YES;
    line.frame = NSMakeRect(NSMinX(field.frame), NSMinY(line.frame), width, height);
    if (wanted != gap) [self makeRoom:wanted - gap under:field];
    objc_setAssociatedObject(field, &LBGap, @(wanted), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSRect frame = field.frame;
    line.frame = NSMakeRect(NSMinX(frame), row.isFlipped ? NSMaxY(frame) + 2 : NSMinY(frame) - 2 - height, width, height);
    line.autoresizingMask = NSViewMaxXMargin | (field.autoresizingMask & (NSViewMinYMargin | NSViewMaxYMargin));
    if (line.superview != row) [row addSubview:line];
    line.hidden = NO;
}

/* Room under the field, by: what is below it moved down (up for less),
   and what holds it grown with it, up to a scroll view's document, or a
   sheet's content (the sheet grown down). Where its holder cannot grow (a
   split view's pane, a tab, its own window's content) the rows below are
   moved only. */
- (void)makeRoom:(CGFloat)by under:(NSView *)field {
    NSMutableSet *own = [NSMutableSet set];
    for (NSView *root in _roots.allObjects) if (root.window) [own addObject:[NSValue valueWithNonretainedObject:root.window]];
    NSView *line = objc_getAssociatedObject(field, &LBLine);
    NSView *view = field;
    while (view.superview) {
        NSView *holder = view.superview;
        NSView *outer = holder.superview;
        NSWindow *window = holder.window;
        BOOL content = holder == window.contentView;
        BOOL sheet = content && ![own containsObject:[NSValue valueWithNonretainedObject:window]];
        BOOL document = [outer isKindOfClass:[NSClipView class]];
        BOOL box = [outer isKindOfClass:[NSBox class]] && [(NSBox *)outer contentView] == holder;
        BOOL grows = sheet || document || box
                  || (outer && !content && ![outer isKindOfClass:[NSSplitView class]] && ![outer isKindOfClass:[NSTabView class]]);
        NSRect at = view.frame;
        BOOL autoresizes = holder.autoresizesSubviews;
        holder.autoresizesSubviews = NO;
        for (NSView *each in holder.subviews) {
            if (each == line) continue;
            BOOL below = each != view
                      && (holder.isFlipped ? NSMinY(each.frame) >= NSMaxY(at) - 1 : NSMaxY(each.frame) <= NSMinY(at) + 1);
            CGFloat dy = holder.isFlipped ? (below ? by : 0) : grows ? (below ? 0 : by) : (below ? -by : 0);
            if (dy) [each setFrameOrigin:NSMakePoint(NSMinX(each.frame), NSMinY(each.frame) + dy)];
        }
        if (sheet) {
            NSRect frame = window.frame;
            frame.origin.y -= by;
            frame.size.height += by;
            [window setFrame:frame display:YES];
        } else if (grows) {
            NSView *grown = box ? outer : holder;
            NSRect frame = grown.frame;
            frame.size.height += by;
            if (!grown.superview.isFlipped && !document) frame.origin.y -= by;
            grown.frame = frame;
            view = grown;
        }
        holder.autoresizesSubviews = autoresizes;
        if (!grows || sheet || document) break;
    }
    [field.superview setNeedsDisplay:YES];
}

@end
