/*---------------------------------------------------------------------------------------------
 *  UDPlistEditorViewController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistEditorViewController.h"
#import "UDPlistKeyInfo.h"
#import <objc/runtime.h>

@interface UDPlistEditorViewController ()
@property (nonatomic, weak, readwrite) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, weak, readwrite) IBOutlet NSTableColumn *keyColumn;
@property (nonatomic, weak, readwrite) IBOutlet NSTableColumn *typeColumn;
@property (nonatomic, weak, readwrite) IBOutlet NSTableColumn *valueColumn;
@property (nonatomic, weak, readwrite) IBOutlet NSSearchField *filterField;
@property (nonatomic, weak, readwrite) IBOutlet NSTextField *pathLabel;
@property (nonatomic, weak, readwrite) IBOutlet NSTextField *detailLabel;
@property (nonatomic, weak, readwrite) IBOutlet NSButton *fixButton;
@property (nonatomic, strong, readwrite) IBOutlet NSMenu *itemMenu;
@end

@implementation UDPlistEditorViewController {
    UDPlistItem *_shown;                          // the source's root, or the last it had
    NSMutableSet<NSArray<NSNumber *> *> *_expanded;
    NSString *_filter;
    UDPlistIssue *_fixable;
}

- (instancetype)initWithSource:(id<UDPlistSource>)source {
    self = [super initWithNibName:@"UDPlistEditor" bundle:[NSBundle bundleForClass:[UDPlistEditorViewController class]]];
    if (!self) return nil;
    _source = source;
    _expanded = [NSMutableSet setWithObject:@[]];
    _shown = source.root;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_sourceDidChange:)
                                                 name:UDPlistSourceDidChangeNotification object:source];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _outlineView.target = self;
    _outlineView.doubleAction = @selector(_editClicked:);
    [self _reload];
}

- (BOOL)_editable {
    return _source.root != nil;
}

// MARK: - Showing

- (void)_sourceDidChange:(NSNotification *)note {
    NSArray<NSNumber *> *selected = [self.selectedItem path];
    if (_source.root) _shown = _source.root;
    [self _reload];
    if (selected) [self selectItemAtPath:selected];
}

- (void)_reload {
    [_outlineView reloadData];
    for (NSArray<NSNumber *> *path in [[_expanded allObjects] sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
             return a.count < b.count ? NSOrderedAscending : a.count > b.count ? NSOrderedDescending : NSOrderedSame;
         }]) {
        UDPlistItem *item = [_shown itemAtPath:path];
        if (item.isContainer) [_outlineView expandItem:item];
    }
    [self _showSelection];
}

- (NSArray<UDPlistItem *> *)_visibleItemsOf:(UDPlistItem *)item {
    if (!_filter.length) return item.items;
    NSMutableArray *visible = [NSMutableArray array];
    for (UDPlistItem *child in item.items)
        if ([self _matches:child]) [visible addObject:child];
    return visible;
}

- (BOOL)_matches:(UDPlistItem *)item {
    NSStringCompareOptions options = NSCaseInsensitiveSearch;
    if ([item.key rangeOfString:_filter options:options].location != NSNotFound) return YES;
    if (!item.isContainer && [[item displayValue] rangeOfString:_filter options:options].location != NSNotFound) return YES;
    for (UDPlistItem *child in item.items)
        if ([self _matches:child]) return YES;
    return NO;
}

- (UDPlistItem *)selectedItem {
    NSInteger row = _outlineView.selectedRow;
    return row >= 0 ? [_outlineView itemAtRow:row] : nil;
}

- (void)selectItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_shown itemAtPath:path];
    if (!item) return;
    for (UDPlistItem *above = item.parent; above; above = above.parent) [_expanded addObject:[above path]];
    NSMutableArray *chain = [NSMutableArray array];
    for (UDPlistItem *above = item.parent; above; above = above.parent) [chain insertObject:above atIndex:0];
    for (UDPlistItem *above in chain) [_outlineView expandItem:above];
    NSInteger row = [_outlineView rowForItem:item];
    if (row < 0) return;
    [_outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [_outlineView scrollRowToVisible:row];
    [self _showSelection];
}

/// Below the outline: what is wrong with the text, else the selected item's
/// path, what its key is and its hints.
- (void)_showSelection {
    UDPlistItem *item = self.selectedItem;
    _fixable = nil;
    if (!self._editable) {
        _pathLabel.stringValue = [NSString stringWithFormat:@"Line %ld: %@", (long)_source.problemLine, _source.problem ?: @""];
        _pathLabel.textColor = [NSColor systemRedColor];
        _detailLabel.stringValue = _shown ? @"The list as it last read; change the text to go on." : @"";
        _fixButton.hidden = YES;
        return;
    }
    _pathLabel.textColor = [NSColor controlTextColor];
    if (!item) {
        _pathLabel.stringValue = @"";
        _detailLabel.stringValue = @"";
        _fixButton.hidden = YES;
        return;
    }
    _pathLabel.stringValue = item.parent ? [item keyPath] : @"Root";
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSString *description = [UDPlistKeyInfo descriptionOfItem:item];
    if (description) [lines addObject:description];
    for (UDPlistIssue *issue in [UDPlistKeyInfo issuesOfItem:item]) {
        [lines addObject:issue.text];
        if (!_fixable && issue.fixTitle) _fixable = issue;
    }
    _detailLabel.stringValue = [lines componentsJoinedByString:@"\n"];
    _fixButton.title = _fixable.fixTitle ?: @"";
    _fixButton.hidden = _fixable == nil;
}

// MARK: - NSOutlineViewDataSource

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    if (!item) return _shown ? 1 : 0;
    return (NSInteger)[self _visibleItemsOf:item].count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    if (!item) return _shown;
    return [self _visibleItemsOf:item][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    return [(UDPlistItem *)item isContainer] && [(UDPlistItem *)item items].count > 0;
}

- (id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    UDPlistItem *plistItem = item;
    if (column == _keyColumn) {
        if (!plistItem.parent) return @"Root";
        if (plistItem.parent.type == UDPlistTypeArray)
            return [NSString stringWithFormat:@"Item %lu", (unsigned long)[plistItem.parent.items indexOfObjectIdenticalTo:plistItem]];
        return plistItem.key ?: @"";
    }
    if (column == _typeColumn) return @(plistItem.type);
    return [plistItem displayValue];
}

- (void)outlineView:(NSOutlineView *)outlineView setObjectValue:(id)object forTableColumn:(NSTableColumn *)column byItem:(id)item {
    UDPlistItem *plistItem = item;
    NSArray<NSNumber *> *path = [plistItem path];
    if (column == _keyColumn) {
        NSString *key = [object description];
        if ([key isEqualToString:plistItem.key]) return;
        if (![plistItem canHaveKey:key]) {
            _detailLabel.stringValue = [NSString stringWithFormat:@"This dictionary already has the key “%@”.", key];
            return;
        }
        [_source setKey:key ofItemAtPath:path];
    } else if (column == _typeColumn) {
        UDPlistType type = (UDPlistType)[object integerValue];
        if (type == plistItem.type) return;
        [_source setValue:[plistItem itemConvertedToType:type] ofItemAtPath:path];
        if (type == UDPlistTypeDictionary || type == UDPlistTypeArray) [_expanded addObject:path];
    } else {
        NSString *problem = nil;
        id value = [UDPlistItem valueOfText:[object description] type:plistItem.type error:&problem];
        if (!value) {
            _detailLabel.stringValue = problem ?: @"";
            return;
        }
        [_source setValue:[UDPlistItem itemOfType:plistItem.type value:value key:plistItem.key] ofItemAtPath:path];
    }
    [self selectItemAtPath:path];
}

// MARK: - NSOutlineViewDelegate

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldEditTableColumn:(NSTableColumn *)column item:(id)item {
    UDPlistItem *plistItem = item;
    if (!self._editable) return NO;
    if (column == _keyColumn) return plistItem.parent.type == UDPlistTypeDictionary;
    if (column == _typeColumn) return !plistItem.isBraceless;
    return !plistItem.isContainer;
}

- (void)outlineView:(NSOutlineView *)outlineView willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column item:(id)item {
    UDPlistItem *plistItem = item;
    if (column == _keyColumn && [cell respondsToSelector:@selector(setTextColor:)]) {
        BOOL warning = [UDPlistKeyInfo itemHasWarning:plistItem];
        [cell setTextColor:warning ? [NSColor systemOrangeColor] : [NSColor controlTextColor]];
    }
    if (column == _valueColumn && [cell respondsToSelector:@selector(setTextColor:)])
        [cell setTextColor:plistItem.isContainer ? [NSColor disabledControlTextColor] : [NSColor controlTextColor]];
    if (column == _typeColumn && [cell respondsToSelector:@selector(setEnabled:)])
        [cell setEnabled:self._editable && !plistItem.isBraceless];
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    [self _showSelection];
}

- (void)outlineViewItemDidExpand:(NSNotification *)notification {
    UDPlistItem *item = notification.userInfo[@"NSObject"];
    if (item) [_expanded addObject:[item path]];
}

- (void)outlineViewItemDidCollapse:(NSNotification *)notification {
    UDPlistItem *item = notification.userInfo[@"NSObject"];
    if (item) [_expanded removeObject:[item path]];
}

// MARK: - Actions

- (void)_editClicked:(id)sender {
    NSInteger row = _outlineView.clickedRow, column = _outlineView.clickedColumn;
    if (row < 0 || column < 0) return;
    NSTableColumn *tableColumn = _outlineView.tableColumns[(NSUInteger)column];
    UDPlistItem *item = [_outlineView itemAtRow:row];
    if ([self outlineView:_outlineView shouldEditTableColumn:tableColumn item:item])
        [_outlineView editColumn:column row:row withEvent:nil select:YES];
}

- (void)_editColumn:(NSTableColumn *)column ofItemAtPath:(NSArray<NSNumber *> *)path {
    [self selectItemAtPath:path];
    NSInteger row = [_outlineView rowForItem:[_shown itemAtPath:path]], index = [_outlineView.tableColumns indexOfObject:column];
    if (row >= 0 && [self outlineView:_outlineView shouldEditTableColumn:column item:[_outlineView itemAtRow:row]])
        [_outlineView editColumn:index row:row withEvent:nil select:YES];
}

/// A new string item in @a container at @a index, its key (in a dictionary)
/// then typed.
- (void)_insertInto:(UDPlistItem *)container atIndex:(NSUInteger)index {
    NSString *key = container.type == UDPlistTypeDictionary ? [container unusedKeyLike:@"New item"] : nil;
    NSArray<NSNumber *> *path = [container path];
    [_expanded addObject:path];
    [_source insertItem:[UDPlistItem itemOfType:UDPlistTypeString key:key] atIndex:index inItemAtPath:path];
    NSArray<NSNumber *> *added = [path arrayByAddingObject:@(index)];
    [self _editColumn:container.type == UDPlistTypeDictionary ? _keyColumn : _valueColumn ofItemAtPath:added];
}

- (IBAction)addItem:(id)sender {
    UDPlistItem *item = self.selectedItem ?: _shown;
    if (!item.parent) {
        if (item.isContainer) [self _insertInto:item atIndex:item.items.count];
        return;
    }
    [self _insertInto:item.parent atIndex:[item.parent.items indexOfObjectIdenticalTo:item] + 1];
}

- (IBAction)addChild:(id)sender {
    UDPlistItem *item = self.selectedItem ?: _shown;
    if (item.isContainer) [self _insertInto:item atIndex:item.items.count];
}

- (IBAction)delete:(id)sender {
    UDPlistItem *item = self.selectedItem;
    if (!item.parent) return;
    UDPlistItem *container = item.parent;
    NSUInteger index = [container.items indexOfObjectIdenticalTo:item];
    NSArray<NSNumber *> *containerPath = [container path];
    [_source removeItemAtPath:[item path]];
    UDPlistItem *after = [_shown itemAtPath:containerPath];
    if (after.items.count) [self selectItemAtPath:[containerPath arrayByAddingObject:@(MIN(index, after.items.count - 1))]];
    else [self selectItemAtPath:containerPath];
}

- (IBAction)duplicate:(id)sender {
    UDPlistItem *item = self.selectedItem;
    if (!item.parent) return;
    NSArray<NSNumber *> *path = [item path];
    [_source duplicateItemAtPath:path];
    NSMutableArray *copy = [path mutableCopy];
    copy[copy.count - 1] = @(path.lastObject.unsignedIntegerValue + 1);
    [self selectItemAtPath:copy];
}

- (IBAction)sortKeys:(id)sender {
    UDPlistItem *item = self.selectedItem ?: _shown;
    if (item.type != UDPlistTypeDictionary) item = item.parent;
    if (item.type == UDPlistTypeDictionary) [_source sortKeysOfItemAtPath:[item path]];
}

- (IBAction)filter:(id)sender {
    _filter = _filterField.stringValue;
    [self _reload];
    if (_filter.length) [_outlineView expandItem:nil expandChildren:YES];
}

- (IBAction)fixIssue:(id)sender {
    NSArray<NSNumber *> *path = [self.selectedItem path];
    [_fixable fixInSource:_source];
    if (path) [self selectItemAtPath:path];
}

- (IBAction)undo:(id)sender {
    [_source.undoManager undo];
}

- (IBAction)redo:(id)sender {
    [_source.undoManager redo];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = menuItem.action;
    UDPlistItem *item = self.selectedItem;
    if (sel_isEqual(action, @selector(undo:))) return _source.undoManager.canUndo;
    if (sel_isEqual(action, @selector(redo:))) return _source.undoManager.canRedo;
    if (!self._editable) return NO;
    if (sel_isEqual(action, @selector(delete:)) || sel_isEqual(action, @selector(duplicate:))) return item.parent != nil;
    if (sel_isEqual(action, @selector(addChild:))) return (item ?: _shown).isContainer;
    if (sel_isEqual(action, @selector(sortKeys:)))
        return (item ?: _shown).type == UDPlistTypeDictionary || item.parent.type == UDPlistTypeDictionary;
    return YES;
}

@end

@implementation UDPlistOutlineView

- (void)keyDown:(NSEvent *)event {
    NSString *characters = event.charactersIgnoringModifiers;
    unichar c = characters.length ? [characters characterAtIndex:0] : 0;
    id controller = self.delegate;
    if ((c == NSDeleteCharacter || c == NSBackspaceCharacter || c == NSDeleteFunctionKey) && self.selectedRow >= 0) {
        [NSApp sendAction:@selector(delete:) to:controller from:self];
        return;
    }
    if ((c == '\r' || c == NSEnterCharacter) && self.selectedRow >= 0) {
        BOOL key = (event.modifierFlags & NSEventModifierFlagOption) != 0;
        NSTableColumn *column = key ? [controller keyColumn] : [controller valueColumn];
        NSInteger index = [self.tableColumns indexOfObject:column];
        if ([controller outlineView:self shouldEditTableColumn:column item:[self itemAtRow:self.selectedRow]])
            [self editColumn:index row:self.selectedRow withEvent:nil select:YES];
        return;
    }
    [super keyDown:event];
}

@end
