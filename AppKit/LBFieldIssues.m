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

static char LBLabelWas, LBBadge, LBHintBadge, LBProblems;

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

static BOOL LBSameValue(id a, id b) {
    return a == b || [a isEqual:b];
}

/* A field's ⓘ or ⚠: XFormsKit's badge (XFBadgeView), a 14-point disc drawn
   with NSBezierPath, alike on Apple and GNUstep: blue-grey with an "i" for
   a hint, red with an "!" for what is wrong; what it stands for its tip. */
@interface LBBadgeView : NSView
@property (nonatomic) BOOL problem;
@end

@implementation LBBadgeView

- (void)drawRect:(NSRect)dirtyRect {
    NSRect disc = NSInsetRect(NSMakeRect(1, 1, 14, 14), 0.5, 0.5);
    NSColor *fill = _problem ? [NSColor colorWithCalibratedRed:0.80 green:0.10 blue:0.10 alpha:1.0]
                             : [NSColor colorWithCalibratedRed:0.40 green:0.50 blue:0.70 alpha:1.0];
    [fill setFill];
    [[NSBezierPath bezierPathWithOvalInRect:disc] fill];
    NSString *glyph = _problem ? @"!" : @"i";
    NSDictionary *attributes = @{ NSFontAttributeName: [NSFont boldSystemFontOfSize:10], NSForegroundColorAttributeName: [NSColor whiteColor] };
    NSSize size = [glyph sizeWithAttributes:attributes];
    [glyph drawAtPoint:NSMakePoint(NSMidX(disc) - size.width / 2, NSMidY(disc) - size.height / 2) withAttributes:attributes];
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

- (NSView *)badgeOf:(NSView *)field {
    NSView *badge = objc_getAssociatedObject(field, &LBBadge);
    return badge.isHidden || !badge.superview ? nil : badge;
}

- (NSView *)hintBadgeOf:(NSView *)field {
    NSView *badge = objc_getAssociatedObject(field, &LBHintBadge);
    return badge.isHidden || !badge.superview ? nil : badge;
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

    /* The shown fields' labels as they were, their ⚠ hidden; then marked
       again. */
    for (LBIssueField *field in fields) {
        NSView *view = field.view;
        NSTextField *label = view ? [self labelOf:view] : nil;
        if (label) {
            NSArray *was = LBWasOf(label);
            label.stringValue = was[0];
            label.textColor = was[1];
        }
        [(NSView *)objc_getAssociatedObject(view, &LBBadge) setHidden:YES];
        [(NSView *)objc_getAssociatedObject(view, &LBHintBadge) setHidden:YES];
    }
    for (LBIssueField *field in fields) {
        NSView *view = field.view;
        if (!view) continue;
        NSDictionary *said = field.object ? [byObject objectForKey:field.object] : nil;
        NSMutableArray *sentences = [NSMutableArray arrayWithArray:said[field.key] ?: @[]];
        NSString *problem = [self problemAt:field];
        if (problem.length && ![sentences containsObject:problem]) [sentences addObject:problem];
        BOOL required = field.object ? [LBRuleIssues isRequired:field.key of:field.object issues:said]
                                     : [field.values.session.form elementNamed:field.element].required;
        NSTextField *label = [self labelOf:view];
        if (label) {
            NSString *text = LBWasOf(label)[0];
            if (required && ![text containsString:@"*"])
                text = [text hasSuffix:@":"] ? [[text substringToIndex:text.length - 1] stringByAppendingString:@" *:"]
                                             : [text stringByAppendingString:@" *"];
            label.stringValue = text;
            if (sentences.count) label.textColor = LBInvalidColor();
        }
        NSString *hint = field.values ? [field.values.session.form elementNamed:field.element].hint : nil;
        NSView *hintBadge = hint.length ? [self badgeOf:view kind:&LBHintBadge] : nil;
        hintBadge.toolTip = hint;
        NSView *badge = sentences.count ? [self badgeOf:view kind:&LBBadge] : nil;
        badge.toolTip = [sentences componentsJoinedByString:@"\n"];
        [self place:@[ hintBadge ?: [NSNull null], badge ?: [NSNull null] ] beside:view label:label];
    }
}

/* The field's ⚠, or its ⓘ, made once. */
- (NSView *)badgeOf:(NSView *)field kind:(char *)kind {
    LBBadgeView *badge = objc_getAssociatedObject(field, kind);
    if (!badge) {
        badge = [[LBBadgeView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        badge.problem = kind == &LBBadge;
        objc_setAssociatedObject(field, kind, badge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return badge;
}

/* Its ⓘ then its ⚠, as XFormsKit puts a control's, in one place on every
   row: just before its label's text (before the field where it has none, a
   checkbox saying its own). */
- (void)place:(NSArray *)badges beside:(NSView *)field label:(NSTextField *)label {
    NSMutableArray<NSView *> *shown = [NSMutableArray array];
    for (id badge in badges) if (badge != [NSNull null]) [shown addObject:badge];
    if (!shown.count) return;
    NSView *row = field.superview;
    NSRect frame = field.frame;
    CGFloat textLeft = NSMinX(frame) - 2;
    if (label) {
        CGFloat text = ceil(label.attributedStringValue.size.width) + 6;
        textLeft = label.alignment == NSTextAlignmentRight ? NSMaxX(label.frame) - text : NSMinX(label.frame);
    }
    CGFloat x = MAX(0, textLeft - 16 * shown.count);
    for (NSView *badge in shown) {
        badge.frame = NSMakeRect(x, NSMidY(frame) - 8, 16, 16);
        /* Kept on its field's row as the window resizes. */
        badge.autoresizingMask = NSViewMaxXMargin | (field.autoresizingMask & (NSViewMinYMargin | NSViewMaxYMargin));
        if (badge.superview != row) [row addSubview:badge];
        badge.hidden = NO;
        x += 16;
    }
}

@end
