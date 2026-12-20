/*---------------------------------------------------------------------------------------------
 *  UDTemplateChooserController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDTemplateChooserController.h"
#import "UDCommands.h"

/// VS Code's quick pick's: the groups first, File's before Notebook's.
static NSInteger UDGroupPriority(NSString *group) {
    if ([group isEqualToString:@"file"] || [group isEqualToString:@"project"]) return 1;
    if ([group isEqualToString:@"notebook"]) return 2;
    return 0;
}

/// Its sortCategories.
static NSComparisonResult UDSortCategories(UDMenuEntry *a, UDMenuEntry *b) {
    NSInteger pa = UDGroupPriority(a.group), pb = UDGroupPriority(b.group);
    if (pa && pb) {
        if (pa != pb) return pb - pa > 0 ? NSOrderedDescending : NSOrderedAscending;
    } else if (pa) {
        return NSOrderedDescending;
    } else if (pb) {
        return NSOrderedAscending;
    }
    if ([a.source isEqualToString:UDCommandSourceBuiltIn]) return NSOrderedDescending;
    if ([b.source isEqualToString:UDCommandSourceBuiltIn]) return NSOrderedAscending;
    return [a.source localizedCompare:b.source];
}

/// A group's section's title, as the quick pick's separator shows it.
static NSString *UDGroupTitle(NSString *group) {
    NSDictionary *titles = @{ @"file": @"File", @"notebook": @"Notebook", @"project": @"Project" };
    return titles[group] ?: group;
}

@implementation UDTemplateChooserController {
    NSString *_prompt;
    BOOL _modal;
    UDMenuEntry *_chosen;
    NSArray<NSArray<UDMenuEntry *> *> *_sectionEntries;
}

+ (nullable UDMenuEntry *)chooseEntryOfMenu:(NSString *)menu prompt:(NSString *)prompt {
    return [self chooseEntryOfMenu:menu prompt:prompt selecting:nil];
}

+ (nullable UDMenuEntry *)chooseEntryOfMenu:(NSString *)menu prompt:(NSString *)prompt
                                 selecting:(nullable NSString *)command {
    NSArray<UDMenuEntry *> *entries = [[UDCommandRegistry sharedRegistry] entriesOfMenu:menu];
    if (entries.count == 0 || (entries.count == 1 && !command)) return entries.firstObject;
    UDTemplateChooserController *chooser = [[UDTemplateChooserController alloc] initWithEntries:entries prompt:prompt];
    if (command) [chooser selectEntryWithCommand:command];
    return [chooser runModal];
}

+ (void)runMenu:(NSString *)menu prompt:(NSString *)prompt workbench:(nullable id<UDWorkbench>)workbench {
    [self runMenu:menu prompt:prompt workbench:workbench selecting:nil];
}

+ (void)runMenu:(NSString *)menu prompt:(NSString *)prompt workbench:(nullable id<UDWorkbench>)workbench
      selecting:(nullable NSString *)command {
    UDMenuEntry *chosen = [self chooseEntryOfMenu:menu prompt:prompt selecting:command];
    if (chosen) [[UDCommandRegistry sharedRegistry] executeCommand:chosen.command workbench:workbench arguments:@[]];
}

- (instancetype)initWithEntries:(NSArray<UDMenuEntry *> *)entries prompt:(NSString *)prompt {
    // its XIB from UDCodeKit's bundle, not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[UDTemplateChooserController class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"UDTemplateChooser" ofType:@"nib"]
                                            ?: [bundle pathForResource:@"UDTemplateChooser" ofType:@"xib"]
                                  owner:self];
    if (!self) return nil;
    _prompt = [prompt copy];
    NSArray<UDMenuEntry *> *menuOrder = [entries sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(UDMenuEntry *a, UDMenuEntry *b) {
        NSComparisonResult result = [a.group compare:b.group];
        if (result == NSOrderedSame && a.order != b.order) result = a.order < b.order ? NSOrderedAscending : NSOrderedDescending;
        return result == NSOrderedSame ? [a.title localizedCompare:b.title] : result;
    }];
    _entries = [menuOrder sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(UDMenuEntry *a, UDMenuEntry *b) {
        return (NSComparisonResult)-UDSortCategories(a, b);
    }];
    NSMutableArray<NSString *> *sections = [NSMutableArray array];
    NSMutableArray<NSMutableArray<UDMenuEntry *> *> *sectionEntries = [NSMutableArray array];
    NSString *group = nil;
    for (UDMenuEntry *entry in _entries) {
        if (!group || ![entry.group isEqualToString:group]) {
            group = entry.group;
            [sections addObject:UDGroupTitle(group)];
            [sectionEntries addObject:[NSMutableArray array]];
        }
        [sectionEntries.lastObject addObject:entry];
    }
    _sections = [sections copy];
    _sectionEntries = [sectionEntries copy];
    _selectedEntry = _entries.firstObject;
    return self;
}

- (NSArray<UDMenuEntry *> *)entriesInSection:(NSString *)section {
    NSUInteger index = [_sections indexOfObject:section];
    return index == NSNotFound ? @[] : _sectionEntries[index];
}

- (void)windowDidLoad {
    [super windowDidLoad];
    self.promptField.stringValue = _prompt;
    self.outlineView.target = self;
    self.outlineView.doubleAction = @selector(next:);
    [self.outlineView reloadData];
    for (NSString *section in _sections) [self.outlineView expandItem:section];
    [self _showSelection];
}

- (void)setSelectedEntry:(nullable UDMenuEntry *)entry {
    _selectedEntry = entry;
    if (self.isWindowLoaded) [self _showSelection];
}

- (BOOL)selectEntryWithCommand:(NSString *)command {
    for (UDMenuEntry *entry in _entries)
        if ([entry.command isEqualToString:command]) {
            self.selectedEntry = entry;
            return YES;
        }
    return NO;
}

- (void)_showSelection {
    NSInteger row = _selectedEntry ? [self.outlineView rowForItem:_selectedEntry] : -1;
    if (row >= 0) {
        [self.outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
        [self.outlineView scrollRowToVisible:row];
    }
    else [self.outlineView deselectAll:nil];
    self.summaryField.stringValue = _selectedEntry.source ?: @"";
    self.nextButton.enabled = _selectedEntry != nil;
}

// MARK: - The outline: sections, their entries

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(nullable id)item {
    if (!item) return (NSInteger)_sections.count;
    return [item isKindOfClass:[NSString class]] ? (NSInteger)[self entriesInSection:item].count : 0;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(nullable id)item {
    if (!item) return _sections[(NSUInteger)index];
    return [self entriesInSection:item][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    return [item isKindOfClass:[NSString class]];
}

- (nullable id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(nullable NSTableColumn *)tableColumn byItem:(nullable id)item {
    return [item isKindOfClass:[UDMenuEntry class]] ? [(UDMenuEntry *)item title] : item;
}

- (void)outlineView:(NSOutlineView *)outlineView willDisplayCell:(id)cell forTableColumn:(nullable NSTableColumn *)tableColumn item:(id)item {
    BOOL section = [item isKindOfClass:[NSString class]];
    [cell setFont:section ? [NSFont boldSystemFontOfSize:[NSFont smallSystemFontSize]] : [NSFont systemFontOfSize:[NSFont systemFontSize]]];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldSelectItem:(id)item {
    return [item isKindOfClass:[UDMenuEntry class]];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldCollapseItem:(id)item {
    return NO;
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    id item = [self.outlineView itemAtRow:self.outlineView.selectedRow];
    _selectedEntry = [item isKindOfClass:[UDMenuEntry class]] ? item : nil;
    self.summaryField.stringValue = _selectedEntry.source ?: @"";
    self.nextButton.enabled = _selectedEntry != nil;
}

// MARK: - Choosing

- (nullable UDMenuEntry *)runModal {
    [self.window center];
    _chosen = nil;
    _modal = YES;
    [NSApp runModalForWindow:self.window];
    _modal = NO;
    return _chosen;
}

- (void)_endChoosing:(nullable UDMenuEntry *)entry {
    _chosen = entry;
    if (_modal) [NSApp stopModal];
    [self.window orderOut:nil];
}

- (IBAction)next:(id)sender {
    if (!_selectedEntry) return;
    [self _endChoosing:_selectedEntry];
}

- (IBAction)cancel:(id)sender {
    [self _endChoosing:nil];
}

- (void)windowWillClose:(NSNotification *)notification {
    _chosen = nil;
    if (_modal) [NSApp stopModal];
}

@end
