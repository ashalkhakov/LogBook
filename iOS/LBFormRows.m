#import "LBFormRows.h"
#import "LBRuleIssues.h"
#import "LBLocalStore.h"
#import <ORMRuntime/ORMForm.h>

/* The form named, read once. */
static ORMForm *LBFormNamed(NSString *name) {
    static NSMutableDictionary<NSString *, ORMForm *> *forms;
    if (!name.length) return nil;
    if (!forms) forms = [NSMutableDictionary dictionary];
    ORMForm *form = forms[name] ?: [ORMForm formNamed:name error:NULL];
    if (form) forms[name] = form;
    return form;
}

/* The element of the form, a repeat's by "repeat.element". */
static ORMFormElement *LBElementOf(ORMForm *form, NSString *element) {
    NSRange dot = [element rangeOfString:@"."];
    if (dot.location != NSNotFound) {
        form = [form repeatNamed:[element substringToIndex:dot.location]];
        element = [element substringFromIndex:NSMaxRange(dot)];
    }
    return [form elementNamed:element];
}

@implementation LBFormRows {
    ORMForm *_form;
    NSMutableArray<NSString *> *_elements, *_titles;
    NSDictionary<NSString *, NSArray<NSString *> *> *_issues;
    /* Each row: a field's index, or (-1 - index) the note under it. */
    NSArray<NSNumber *> *_rows;
}

- (instancetype)initWithForm:(NSString *)formName {
    if ((self = [super init])) {
        _form = LBFormNamed(formName);
        _elements = [NSMutableArray array];
        _titles = [NSMutableArray array];
        _issues = @{};
        _rows = @[];
    }
    return self;
}

- (void)addField:(NSString *)element title:(NSString *)title {
    [_elements addObject:element];
    [_titles addObject:title ?: @""];
    _rows = [self rowsFor:_issues];
}

- (NSArray<NSString *> *)elements {
    return [_elements copy];
}

- (NSInteger)count {
    return (NSInteger)_rows.count;
}

- (NSUInteger)fieldAt:(NSInteger)row note:(BOOL *)note {
    NSInteger entry = _rows[(NSUInteger)row].integerValue;
    if (note) *note = entry < 0;
    return (NSUInteger)(entry < 0 ? -1 - entry : entry);
}

- (NSInteger)rowOfField:(NSUInteger)index {
    NSUInteger row = [_rows indexOfObject:@(index)];
    return row == NSNotFound ? -1 : (NSInteger)row;
}

- (NSString *)hintOf:(NSUInteger)index {
    NSString *hint = LBElementOf(_form, _elements[index]).hint;
    return hint.length ? hint : nil;
}

- (NSArray<NSString *> *)issuesOf:(NSUInteger)index in:(NSDictionary *)issues {
    return issues[_elements[index]] ?: @[];
}

- (NSArray<NSString *> *)issuesOf:(NSUInteger)index {
    return [self issuesOf:index in:_issues];
}

- (NSString *)noteOf:(NSUInteger)index in:(NSDictionary *)issues {
    NSArray *said = [self issuesOf:index in:issues];
    return said.count ? [said componentsJoinedByString:@"\n"] : [self hintOf:index];
}

- (NSString *)noteOf:(NSUInteger)index {
    return [self noteOf:index in:_issues];
}

- (NSArray<NSNumber *> *)rowsFor:(NSDictionary *)issues {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < _elements.count; i++) {
        [rows addObject:@(i)];
        if ([self noteOf:i in:issues].length) [rows addObject:@(-1 - (NSInteger)i)];
    }
    return rows;
}

- (BOOL)isRequired:(NSUInteger)index {
    if (_object) return [LBRuleIssues isRequired:_elements[index] of:_object issues:_issues];
    return LBElementOf(_form, _elements[index]).required;
}

- (void)showIssues:(NSDictionary<NSString *, NSArray<NSString *> *> *)issues in:(UITableView *)table section:(NSInteger)section {
    NSDictionary *was = _issues;
    _issues = [issues copy] ?: @{};
    _rows = [self rowsFor:_issues];
    if (!table) return;
    if (!table.window) {
        [table reloadData];
        return;
    }
    NSMutableArray *gone = [NSMutableArray array], *added = [NSMutableArray array], *changed = [NSMutableArray array];
    NSInteger oldRow = 0, newRow = 0;
    for (NSUInteger i = 0; i < _elements.count; i++) {
        oldRow++;
        newRow++;
        NSString *before = [self noteOf:i in:was], *now = [self noteOf:i in:_issues];
        BOOL problemBefore = [self issuesOf:i in:was].count > 0, problemNow = [self issuesOf:i in:_issues].count > 0;
        if (before.length && now.length) {
            if (![before isEqualToString:now] || problemBefore != problemNow)
                [changed addObject:[NSIndexPath indexPathForRow:newRow inSection:section]];
            oldRow++;
            newRow++;
        } else if (before.length) {
            [gone addObject:[NSIndexPath indexPathForRow:oldRow++ inSection:section]];
        } else if (now.length) {
            [added addObject:[NSIndexPath indexPathForRow:newRow++ inSection:section]];
        }
    }
    if (gone.count || added.count) {
        [table beginUpdates];
        [table deleteRowsAtIndexPaths:gone withRowAnimation:UITableViewRowAnimationFade];
        [table insertRowsAtIndexPaths:added withRowAnimation:UITableViewRowAnimationFade];
        [table endUpdates];
    }
    if (changed.count) [table reloadRowsAtIndexPaths:changed withRowAnimation:UITableViewRowAnimationNone];
    for (UITableViewCell *cell in table.visibleCells) {
        NSIndexPath *at = [table indexPathForCell:cell];
        if (at.section != section || at.row >= self.count) continue;
        BOOL note = NO;
        NSUInteger field = [self fieldAt:at.row note:&note];
        if (!note) [self styleTitleOf:cell field:field];
    }
}

- (NSArray<NSString *> *)showRefusal:(NSError *)error in:(UITableView *)table section:(NSInteger)section {
    NSMutableDictionary<NSString *, NSMutableArray *> *issues = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *rest = [NSMutableArray array];
    for (NSError *each in [LBRuleIssues errorsIn:error]) {
        NSArray<NSString *> *sentences = [LBLocalStore sentencesOfError:each];
        id object = each.userInfo[NSValidationObjectErrorKey];
        NSManagedObject *saved = _saving ?: _object;
        BOOL ours = !object || !saved || object == saved;
        BOOL shown = NO;
        for (NSString *key in [LBRuleIssues keysOfError:each]) {
            if (!ours || ![_elements containsObject:key]) continue;
            if (!issues[key]) issues[key] = [NSMutableArray array];
            for (NSString *sentence in sentences)
                if (![issues[key] containsObject:sentence]) [issues[key] addObject:sentence];
            shown = YES;
        }
        if (shown) continue;
        for (NSString *sentence in sentences)
            if (![rest containsObject:sentence]) [rest addObject:sentence];
    }
    if (error && !issues.count && !rest.count) [rest addObject:error.localizedDescription ?: @"Not saved."];
    [self showIssues:issues in:table section:section];
    return rest;
}

- (UITableViewCell *)noteCellAt:(NSInteger)row {
    NSUInteger field = [self fieldAt:row note:NULL];
    BOOL problem = [self issuesOf:field].count > 0;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = [self noteOf:field];
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.textLabel.textColor = problem ? [UIColor systemRedColor] : [UIColor secondaryLabelColor];
    cell.accessibilityLabel = problem ? [@"Error: " stringByAppendingString:cell.textLabel.text] : cell.textLabel.text;
    return cell;
}

- (void)styleTitleOf:(UITableViewCell *)cell field:(NSUInteger)index {
    NSString *title = _titles[index];
    UIColor *color = [self issuesOf:index].count ? [UIColor systemRedColor] : [UIColor labelColor];
    if (!title.length || ![self isRequired:index]) {
        cell.textLabel.attributedText = nil;
        cell.textLabel.text = title;
        cell.textLabel.textColor = color;
        cell.accessibilityHint = nil;
        return;
    }
    /* Required: a grey ✱ before the title, as the desktop's badge. */
    NSTextAttachment *mark = [[NSTextAttachment alloc] init];
    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
    mark.image = [[UIImage systemImageNamed:@"asterisk.circle.fill" withConfiguration:size] imageWithTintColor:[UIColor secondaryLabelColor]
                                                                                                    renderingMode:UIImageRenderingModeAlwaysOriginal];
    NSMutableAttributedString *text = [[NSAttributedString attributedStringWithAttachment:mark] mutableCopy];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:title]
                                                                 attributes:@{ NSForegroundColorAttributeName: color }]];
    cell.textLabel.attributedText = text;
    cell.accessibilityHint = @"Required.";
}

@end

UITableViewCell *LBValueCell(NSString *title, NSString *value) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = value;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

UITableViewCell *LBOpeningCell(UITableViewCell *cell) {
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

UITableViewCell *LBActionCell(NSString *title, BOOL enabled) {
    UITableViewCell *cell = LBValueCell(title, nil);
    cell.textLabel.textColor = enabled ? [UIColor tintColor] : [UIColor tertiaryLabelColor];
    cell.selectionStyle = enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}

UITableViewCell *LBDateCell(NSString *title, NSDate *date, UIDatePickerMode mode, id target, SEL action) {
    UITableViewCell *cell = LBValueCell(title, nil);
    UIDatePicker *picker = [[UIDatePicker alloc] init];
    picker.datePickerMode = mode;
    picker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    picker.date = date ?: [NSDate date];
    [picker addTarget:target action:action forControlEvents:UIControlEventValueChanged];
    [picker sizeToFit];
    cell.accessoryView = picker;
    return cell;
}

UITableViewCell *LBFieldCell(NSString *title, NSString *text, NSString *placeholder, UIKeyboardType keyboard, NSInteger tag,
                             id<UITextFieldDelegate> delegate) {
    UITableViewCell *cell = LBValueCell(title, nil);
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 190, 30)];
    field.text = text;
    field.placeholder = placeholder;
    field.textAlignment = title.length ? NSTextAlignmentRight : NSTextAlignmentLeft;
    field.keyboardType = keyboard;
    field.tag = tag;
    field.delegate = delegate;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    [field addTarget:delegate action:NSSelectorFromString(@"fieldChanged:") forControlEvents:UIControlEventEditingChanged];
    cell.accessoryView = field;
    return cell;
}

NSDecimalNumber *LBNumberOf(NSString *text) {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!trimmed.length) return nil;
    NSDecimalNumber *number = [NSDecimalNumber decimalNumberWithString:trimmed locale:[NSLocale currentLocale]];
    if ([number isEqualToNumber:[NSDecimalNumber notANumber]])
        number = [NSDecimalNumber decimalNumberWithString:[trimmed stringByReplacingOccurrencesOfString:@"," withString:@"."]];
    return [number isEqualToNumber:[NSDecimalNumber notANumber]] ? nil : number;
}
