#import "LBPicker.h"

@interface LBPickerRow ()
@property (nonatomic, readwrite, strong) id object;
@property (nonatomic, readwrite, copy) NSArray<NSString *> *columns;
@end

@implementation LBPickerRow

+ (instancetype)rowOf:(id)object columns:(NSArray<NSString *> *)columns {
    LBPickerRow *row = [[LBPickerRow alloc] init];
    row.object = object;
    row.columns = columns ?: @[];
    return row;
}

- (NSString *)column:(NSUInteger)i {
    return i < _columns.count ? _columns[i] : @"";
}

- (NSString *)column0 {
    return [self column:0];
}

- (NSString *)column1 {
    return [self column:1];
}

- (NSString *)column2 {
    return [self column:2];
}

- (NSString *)column3 {
    return [self column:3];
}

- (NSString *)column4 {
    return [self column:4];
}

@end

@interface LBPicker ()
@property (nonatomic, readwrite, copy) NSString *countText;
@end

@implementation LBPicker {
    NSArray<NSString *> *_titles;
    NSArray<NSPredicate *> *_scopes;
    BOOL _several;
    NSWindow *_parent;
    void (^_completion)(NSArray *);
}

- (instancetype)initWithTitle:(NSString *)title columns:(NSArray<NSString *> *)titles rows:(NSArray<LBPickerRow *> *)rows
                       chosen:(NSArray *)chosen several:(BOOL)several {
    if ((self = [super init])) {
        _title = [title copy];
        _titles = [titles copy];
        _rows = [rows copy];
        _several = several;
        for (LBPickerRow *row in _rows) row.chosen = [chosen containsObject:row.object];
        [[NSBundle bundleForClass:[LBPicker class]] loadNibNamed:@"Picker" owner:self topLevelObjects:nil];
        /* The columns given titles; those not wanted hidden. */
        for (NSUInteger i = 0; i < 5; i++) {
            NSTableColumn *column = [_table tableColumnWithIdentifier:[NSString stringWithFormat:@"column%lu", (unsigned long)i]];
            column.hidden = i >= _titles.count;
            if (i < _titles.count) column.headerCell.stringValue = _titles[i];
        }
        [_table tableColumnWithIdentifier:@"chosen"].hidden = !_several;
        _table.allowsMultipleSelection = NO;
        _table.target = self;
        _table.doubleAction = @selector(rowDoubleClicked:);
        _panel.title = _title;
        [self countChosen];
    }
    return self;
}

- (void)countChosen {
    NSUInteger chosen = [self chosenObjects].count;
    self.countText = chosen ? [NSString stringWithFormat:@"%lu selected", (unsigned long)chosen] : _several && !_needsOne ? @"None selected: all" : @"";
}

- (void)setNeedsOne:(BOOL)needsOne {
    _needsOne = needsOne;
    /* It opens on the one it has. */
    if (needsOne && !_several) {
        for (LBPickerRow *row in _rows) if (row.chosen) [_list setSelectedObjects:@[ row ]];
    }
    [self countChosen];
}

- (NSArray *)chosenObjects {
    NSMutableArray *chosen = [NSMutableArray array];
    for (LBPickerRow *row in _rows) {
        if (row.chosen) [chosen addObject:row.object];
    }
    return chosen;
}

- (void)beginSheetForWindow:(NSWindow *)window completion:(void (^)(NSArray *))completion {
    _completion = [completion copy];
    _parent = window;
    [_panel makeFirstResponder:_searchField];
    [window beginSheet:_panel completionHandler:nil];
}

- (void)end:(NSArray *)chosen {
    [_parent endSheet:_panel];
    [_panel orderOut:nil];
    void (^completion)(NSArray *) = _completion;
    _completion = nil;
    if (completion) completion(chosen);
}

- (void)narrowBy:(NSString *)label choices:(NSArray<NSString *> *)titles where:(NSArray<NSPredicate *> *)predicates {
    _scopes = [predicates copy];
    _scopeLabel.stringValue = label;
    [_scopeButton removeAllItems];
    [_scopeButton addItemsWithTitles:titles];
    [_scopeButton selectItemAtIndex:0];
    _scopeLabel.hidden = NO;
    _scopeButton.hidden = NO;
    [self search:nil];
}

- (IBAction)search:(id)sender {
    NSMutableArray<NSPredicate *> *narrowing = [NSMutableArray array];
    NSInteger scope = [_scopeButton isHidden] ? -1 : _scopeButton.indexOfSelectedItem;
    if (scope >= 0 && scope < (NSInteger)_scopes.count) [narrowing addObject:_scopes[(NSUInteger)scope]];
    NSString *text = [_searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (text.length) {
        [narrowing addObject:[NSPredicate predicateWithFormat:@"column0 CONTAINS[cd] %@ OR column1 CONTAINS[cd] %@ OR column2 CONTAINS[cd] %@ "
                                                              @"OR column3 CONTAINS[cd] %@ OR column4 CONTAINS[cd] %@",
                                                              text, text, text, text, text]];
    }
    _list.filterPredicate = narrowing.count ? [NSCompoundPredicate andPredicateWithSubpredicates:narrowing] : nil;
    if (_needsOne && !_list.selectedObjects.count && [_list.arrangedObjects count]) [_list setSelectionIndex:0];
}

- (IBAction)rowTicked:(id)sender {
    [self countChosen];
}

/* A double click: in a picker of several, the row's box ticked or not;
   in a picker of one, the row chosen. */
- (void)rowDoubleClicked:(id)sender {
    NSInteger index = _table.clickedRow;
    NSArray *shown = _list.arrangedObjects;
    if (index < 0 || index >= (NSInteger)shown.count) return;
    LBPickerRow *row = shown[(NSUInteger)index];
    if (_several) {
        row.chosen = !row.chosen;
        [self countChosen];
        return;
    }
    for (LBPickerRow *each in _rows) each.chosen = each == row;
    [self choose:sender];
}

/* A picker of one: the row the list has chosen is the one ticked. */
- (void)tableViewSelectionDidChange:(NSNotification *)note {
    if (_several) return;
    LBPickerRow *row = _list.selectedObjects.firstObject;
    for (LBPickerRow *each in _rows) each.chosen = each == row;
    [self countChosen];
}

- (IBAction)clear:(id)sender {
    for (LBPickerRow *row in _rows) row.chosen = NO;
    [self countChosen];
}

- (IBAction)choose:(id)sender {
    if (![_panel makeFirstResponder:nil]) return;
    NSArray *chosen = [self chosenObjects];
    LBPickerRow *highlighted = _list.selectedObjects.firstObject;
    /* Of one, it is the row highlighted: a search may have put another
       item at the same row, which the table does not say. */
    if (_needsOne && (!_several || !chosen.count)) {
        if (!highlighted) return NSBeep();
        chosen = @[ highlighted.object ];
    }
    [self end:chosen];
}

- (IBAction)cancel:(id)sender {
    [self end:nil];
}

@end
