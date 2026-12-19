/*---------------------------------------------------------------------------------------------
 *  UDTemplateChooserController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDTemplateChooserController.h"
#import "UDTemplate.h"

@implementation UDTemplateChooserController {
    NSArray<UDTemplate *> *_templates;
    NSString *_prompt;
    BOOL _modal;
    UDTemplate *_chosen;
}

- (instancetype)initWithTemplates:(NSArray<UDTemplate *> *)templates prompt:(NSString *)prompt {
    // its XIB from UDCodeKit's bundle, not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[UDTemplateChooserController class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"UDTemplateChooser" ofType:@"nib"]
                                            ?: [bundle pathForResource:@"UDTemplateChooser" ofType:@"xib"]
                                  owner:self];
    if (!self) return nil;
    _templates = [templates copy];
    _prompt = [prompt copy];
    NSMutableArray<NSString *> *sections = [NSMutableArray array];
    for (UDTemplate *template in _templates)
        if (![sections containsObject:template.section]) [sections addObject:template.section];
    NSString *other = UDTemplate.otherSection;
    if ([sections containsObject:other]) {
        [sections removeObject:other];
        [sections addObject:other];
    }
    _sections = [sections copy];
    _selectedTemplate = [self templatesInSection:_sections.firstObject ?: @""].firstObject;
    return self;
}

- (NSArray<UDTemplate *> *)templatesInSection:(NSString *)section {
    NSMutableArray<UDTemplate *> *templates = [NSMutableArray array];
    for (UDTemplate *template in _templates)
        if ([template.section isEqualToString:section]) [templates addObject:template];
    return templates;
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

- (void)setSelectedTemplate:(nullable UDTemplate *)template {
    _selectedTemplate = template;
    if (self.isWindowLoaded) [self _showSelection];
}

- (void)_showSelection {
    NSInteger row = _selectedTemplate ? [self.outlineView rowForItem:_selectedTemplate] : -1;
    if (row >= 0) [self.outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    else [self.outlineView deselectAll:nil];
    self.summaryField.stringValue = _selectedTemplate.summary ?: @"";
    self.nextButton.enabled = _selectedTemplate != nil;
}

// MARK: - The outline: sections, their templates

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(nullable id)item {
    if (!item) return (NSInteger)_sections.count;
    return [item isKindOfClass:[NSString class]] ? (NSInteger)[self templatesInSection:item].count : 0;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(nullable id)item {
    if (!item) return _sections[(NSUInteger)index];
    return [self templatesInSection:item][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    return [item isKindOfClass:[NSString class]];
}

- (nullable id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(nullable NSTableColumn *)tableColumn byItem:(nullable id)item {
    return [item isKindOfClass:[UDTemplate class]] ? [(UDTemplate *)item name] : item;
}

- (void)outlineView:(NSOutlineView *)outlineView willDisplayCell:(id)cell forTableColumn:(nullable NSTableColumn *)tableColumn item:(id)item {
    BOOL section = [item isKindOfClass:[NSString class]];
    [cell setFont:section ? [NSFont boldSystemFontOfSize:[NSFont smallSystemFontSize]] : [NSFont systemFontOfSize:[NSFont systemFontSize]]];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldSelectItem:(id)item {
    return [item isKindOfClass:[UDTemplate class]];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldCollapseItem:(id)item {
    return NO;
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    id item = [self.outlineView itemAtRow:self.outlineView.selectedRow];
    _selectedTemplate = [item isKindOfClass:[UDTemplate class]] ? item : nil;
    self.summaryField.stringValue = _selectedTemplate.summary ?: @"";
    self.nextButton.enabled = _selectedTemplate != nil;
}

// MARK: - Choosing

- (nullable UDTemplate *)runModal {
    [self.window center];
    _chosen = nil;
    _modal = YES;
    [NSApp runModalForWindow:self.window];
    _modal = NO;
    return _chosen;
}

- (void)_endChoosing:(nullable UDTemplate *)template {
    _chosen = template;
    if (_modal) [NSApp stopModal];
    [self.window orderOut:nil];
}

- (IBAction)next:(id)sender {
    if (!_selectedTemplate) return;
    [self _endChoosing:_selectedTemplate];
}

- (IBAction)cancel:(id)sender {
    [self _endChoosing:nil];
}

- (void)windowWillClose:(NSNotification *)notification {
    _chosen = nil;
    if (_modal) [NSApp stopModal];
}

@end
