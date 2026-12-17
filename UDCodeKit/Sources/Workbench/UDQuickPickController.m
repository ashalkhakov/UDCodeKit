/*---------------------------------------------------------------------------------------------
 *  UDQuickPickController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDQuickPickController.h"
#import <objc/runtime.h>

@implementation UDQuickPickItem

+ (instancetype)itemWithLabel:(NSString *)label descriptionText:(NSString *)descriptionText {
    UDQuickPickItem *item = [[self alloc] init];
    item->_label = [label copy] ?: @"";
    item->_descriptionText = [descriptionText copy];
    return item;
}

+ (instancetype)separatorWithLabel:(NSString *)label {
    UDQuickPickItem *item = [self itemWithLabel:label descriptionText:nil];
    item->_separator = YES;
    return item;
}

@end

@interface UDQuickPickController ()
@property (nonatomic, weak) IBOutlet NSSearchField *searchField;
@property (nonatomic, weak) IBOutlet NSTableView *tableView;
@end

@implementation UDQuickPickController {
    NSArray<UDQuickPickItem *> *_items;
    NSArray<UDQuickPickItem *> *_shownItems;
    NSString *_query;
    NSString *_placeholder;
    void (^_handler)(UDQuickPickItem *);
}

- (instancetype)init {
    NSBundle *bundle = [NSBundle bundleForClass:[UDQuickPickController class]];
    NSString *path = [bundle pathForResource:@"UDQuickPick" ofType:@"nib"] ?: [bundle pathForResource:@"UDQuickPick" ofType:@"xib"];
    self = [super initWithWindowNibPath:path owner:self];
    if (self) {
        _items = @[];
        _shownItems = @[];
        _query = @"";
        _placeholder = @"";
    }
    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    _searchField.placeholderString = _placeholder;
    [self _filter];
}

- (NSString *)placeholder { return _placeholder; }

- (void)setPlaceholder:(NSString *)placeholder {
    _placeholder = [placeholder copy] ?: @"";
    if (self.isWindowLoaded) _searchField.placeholderString = _placeholder;
}

- (NSArray<UDQuickPickItem *> *)items { return _items; }

- (void)setItems:(NSArray<UDQuickPickItem *> *)items {
    _items = [items copy] ?: @[];
    [self _filter];
}

- (NSString *)query { return _query; }

- (void)setQuery:(NSString *)query {
    _query = [query copy] ?: @"";
    if (self.isWindowLoaded) _searchField.stringValue = _query;
    [self _filter];
}

- (NSArray<UDQuickPickItem *> *)shownItems { return _shownItems; }

- (UDQuickPickItem *)selectedItem {
    NSInteger row = self.isWindowLoaded ? _tableView.selectedRow : -1;
    UDQuickPickItem *item = row >= 0 && (NSUInteger)row < _shownItems.count ? _shownItems[(NSUInteger)row] : nil;
    return item.separator ? nil : item;
}

- (void)beginSheetForWindow:(NSWindow *)window completionHandler:(void (^)(UDQuickPickItem *))handler {
    (void)self.window;
    _handler = [handler copy];
    self.query = @"";
    [self.window makeFirstResponder:_searchField];
    [NSApp beginSheet:self.window modalForWindow:window modalDelegate:self
       didEndSelector:@selector(_sheetDidEnd:returnCode:contextInfo:) contextInfo:NULL];
}

- (void)_sheetDidEnd:(NSWindow *)sheet returnCode:(NSInteger)returnCode contextInfo:(void *)contextInfo {
    [sheet orderOut:self];
}

/// Ended with @a item picked (nil: none); GNUstep's modal loop notices only
/// with the next event, so one comes.
- (void)_endPicking:(UDQuickPickItem *)item {
    void (^handler)(UDQuickPickItem *) = _handler;
    _handler = nil;
    [NSApp endSheet:self.window returnCode:item ? NSModalResponseOK : NSModalResponseCancel];
    NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                      timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0];
    [NSApp postEvent:wake atStart:NO];
    if (handler) handler(item);
}

// ---------------------------------------------------------------------------
// MARK: - Filtering
// ---------------------------------------------------------------------------

static BOOL UDIsUpper(unichar c) { return c >= 'A' && c <= 'Z'; }
static BOOL UDIsLower(unichar c) { return c >= 'a' && c <= 'z'; }
static BOOL UDIsDigit(unichar c) { return c >= '0' && c <= '9'; }
static BOOL UDIsAlphanumeric(unichar c) { return UDIsUpper(c) || UDIsLower(c) || UDIsDigit(c); }
static BOOL UDIsWhitespace(unichar c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r'; }

/// VS Code's nextAnchor: where the next camel-case part of @a word starts.
static NSUInteger UDNextAnchor(NSString *word, NSUInteger start) {
    for (NSUInteger i = start; i < word.length; i++) {
        unichar c = [word characterAtIndex:i];
        if (UDIsUpper(c) || UDIsDigit(c) || (i > 0 && !UDIsAlphanumeric([word characterAtIndex:i - 1]))) return i;
    }
    return word.length;
}

static BOOL UDMatchesCamelCaseFrom(NSString *query, NSString *word, NSUInteger i, NSUInteger j) {
    if (i == query.length) return YES;
    if (j == word.length) return NO;
    if ([query characterAtIndex:i] != [[word substringWithRange:NSMakeRange(j, 1)].lowercaseString characterAtIndex:0]) return NO;
    if (UDMatchesCamelCaseFrom(query, word, i + 1, j + 1)) return YES;
    for (NSUInteger next = j + 1; (next = UDNextAnchor(word, next)) < word.length; next++) {
        if (UDMatchesCamelCaseFrom(query, word, i + 1, next)) return YES;
    }
    return NO;
}

/// VS Code's matchesCamelCase: @a query's letters starting @a word's
/// camel-case parts, with its heuristics on what looks like camel case.
static BOOL UDMatchesCamelCase(NSString *query, NSString *word) {
    word = [word stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!word.length) return NO;
    NSUInteger upper = 0, lower = 0, whitespace = 0;
    for (NSUInteger i = 0; i < query.length; i++) {
        unichar c = [query characterAtIndex:i];
        if (UDIsUpper(c)) upper++;
        if (UDIsLower(c)) lower++;
        if (UDIsWhitespace(c)) whitespace++;
    }
    if ((upper == 0 || lower == 0) && whitespace == 0 ? query.length > 30 : upper > 5) return NO;
    if (word.length > 60) word = [word substringToIndex:60];
    double wordUpper = 0, wordLower = 0, alpha = 0, numeric = 0;
    for (NSUInteger i = 0; i < word.length; i++) {
        unichar c = [word characterAtIndex:i];
        if (UDIsUpper(c)) wordUpper++;
        if (UDIsLower(c)) wordLower++;
        if (UDIsAlphanumeric(c)) alpha++;
        if (UDIsDigit(c)) numeric++;
    }
    double n = word.length;
    BOOL camelCase = wordLower / n > 0.2 && wordUpper / n < 0.8 && alpha / n > 0.6 && numeric / n < 0.2;
    if (!camelCase) {
        if (!(wordLower == 0 && wordUpper / n > 0.6)) return NO;
        word = word.lowercaseString;
    }
    query = query.lowercaseString;
    for (NSUInteger i = 0; i < word.length; i = UDNextAnchor(word, i + 1)) {
        if (UDMatchesCamelCaseFrom(query, word, 0, i)) return YES;
    }
    return NO;
}

/// VS Code's matchesFuzzy as the quick pick uses it: @a query as a
/// pattern whose * is any text, case aside; else its camel case.
static BOOL UDMatchesFuzzy(NSString *query, NSString *text) {
    if (!text) return NO;
    NSString *pattern = [[NSRegularExpression escapedPatternForString:query] stringByReplacingOccurrencesOfString:@"\\*" withString:@".*"];
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:NULL];
    if (regex && [regex firstMatchInString:text options:0 range:NSMakeRange(0, text.length)]) return YES;
    return UDMatchesCamelCase(query, text);
}

/// VS Code's compareFileNames: numbers by value, case and accents aside.
static NSComparisonResult UDCompareFileNames(NSString *a, NSString *b) {
    NSComparisonResult result = [a compare:b options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSNumericSearch
                                     range:NSMakeRange(0, a.length) locale:[NSLocale currentLocale]];
    if (result == NSOrderedSame && ![a isEqualToString:b]) return [a compare:b];
    return result;
}

/// VS Code's compareAnything: prefix matches first, the shorter first;
/// then suffix matches; then by name.
static NSComparisonResult UDCompareAnything(NSString *one, NSString *other, NSString *lookFor) {
    NSString *a = one.lowercaseString, *b = other.lowercaseString;
    BOOL aPrefix = [a hasPrefix:lookFor], bPrefix = [b hasPrefix:lookFor];
    if (aPrefix != bPrefix) return aPrefix ? NSOrderedAscending : NSOrderedDescending;
    if (aPrefix && a.length != b.length) return a.length < b.length ? NSOrderedAscending : NSOrderedDescending;
    BOOL aSuffix = [a hasSuffix:lookFor], bSuffix = [b hasSuffix:lookFor];
    if (aSuffix != bSuffix) return aSuffix ? NSOrderedAscending : NSOrderedDescending;
    NSComparisonResult result = UDCompareFileNames(a, b);
    return result != NSOrderedSame ? result : [a localizedCompare:b];
}

/// What VS Code's quick pick shows for @a query: separators hidden, items
/// whose label or description match, those matching by label first.
- (void)_filter {
    NSString *query = [_query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!query.length) {
        _shownItems = _items;
    } else {
        NSMutableArray *shown = [NSMutableArray array];
        NSMutableSet *byLabel = [NSMutableSet set];
        for (UDQuickPickItem *item in _items) {
            if (item.separator) continue;
            BOOL label = UDMatchesFuzzy(query, item.label);
            if (label) [byLabel addObject:[NSValue valueWithNonretainedObject:item]];
            if (label || UDMatchesFuzzy(query, item.descriptionText)) [shown addObject:item];
        }
        NSString *lookFor = _query.lowercaseString;
        [shown sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(UDQuickPickItem *a, UDQuickPickItem *b) {
            BOOL aLabel = [byLabel containsObject:[NSValue valueWithNonretainedObject:a]];
            BOOL bLabel = [byLabel containsObject:[NSValue valueWithNonretainedObject:b]];
            if (aLabel != bLabel) return aLabel ? NSOrderedAscending : NSOrderedDescending;
            if (!aLabel) return NSOrderedSame;
            return UDCompareAnything(a.label, b.label, lookFor);
        }];
        _shownItems = shown;
    }
    if (!self.isWindowLoaded) return;
    [_tableView reloadData];
    [self _selectFrom:0 step:1];
}

/// The first pickable row from @a row on, @a step at a time, selected.
- (void)_selectFrom:(NSInteger)row step:(NSInteger)step {
    for (NSInteger at = row; at >= 0 && (NSUInteger)at < _shownItems.count; at += step) {
        if (_shownItems[(NSUInteger)at].separator) continue;
        [_tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)at] byExtendingSelection:NO];
        [_tableView scrollRowToVisible:at];
        return;
    }
}

- (void)controlTextDidChange:(NSNotification *)note {
    _query = [_searchField.stringValue copy] ?: @"";
    [self _filter];
}

// ---------------------------------------------------------------------------
// MARK: - The list, and the keys that move in it from the field
// ---------------------------------------------------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)_shownItems.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    UDQuickPickItem *item = _shownItems[(NSUInteger)row];
    if ([column.identifier isEqualToString:@"description"]) return item.separator ? @"" : item.descriptionText ?: @"";
    return item.label;
}

- (void)tableView:(NSTableView *)tableView willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (![cell isKindOfClass:[NSTextFieldCell class]]) return;
    UDQuickPickItem *item = _shownItems[(NSUInteger)row];
    BOOL dimmed = item.separator || [column.identifier isEqualToString:@"description"];
    BOOL selected = [tableView isRowSelected:row];
    [(NSTextFieldCell *)cell setTextColor:dimmed && !selected ? [NSColor secondaryLabelColor] : [NSColor controlTextColor]];
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row {
    return !_shownItems[(NSUInteger)row].separator;
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)command {
    if (sel_isEqual(command, @selector(moveDown:)) || sel_isEqual(command, @selector(moveUp:))) {
        NSInteger step = sel_isEqual(command, @selector(moveDown:)) ? 1 : -1;
        NSInteger row = _tableView.selectedRow;
        [self _selectFrom:row < 0 ? 0 : row + step step:step];
        return YES;
    }
    if (sel_isEqual(command, @selector(insertNewline:))) {
        [self pick:nil];
        return YES;
    }
    // Escape: cancelOperation: on macOS, complete: on GNUstep
    if (sel_isEqual(command, @selector(cancelOperation:)) || sel_isEqual(command, @selector(complete:))) {
        [self cancel:nil];
        return YES;
    }
    return NO;
}

- (IBAction)pick:(id)sender {
    NSInteger row = _tableView.clickedRow;
    UDQuickPickItem *item = row >= 0 && (NSUInteger)row < _shownItems.count ? _shownItems[(NSUInteger)row] : self.selectedItem;
    if (!item || item.separator) {
        NSBeep();
        return;
    }
    [self _endPicking:item];
}

- (IBAction)cancel:(id)sender {
    [self _endPicking:nil];
}

@end
