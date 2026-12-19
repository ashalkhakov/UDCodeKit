/*---------------------------------------------------------------------------------------------
 *  UDSchemeEditorController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDSchemeEditorController.h"
#import "UDScheme.h"
#import "UDSchemeRunOptions.h"

@interface UDSchemeEditorController ()
@property (nonatomic, weak) IBOutlet NSTextField *titleField;
@property (nonatomic, weak) IBOutlet NSTableView *argumentsTable;
@property (nonatomic, weak) IBOutlet NSTableView *environmentTable;
@property (nonatomic, weak) IBOutlet NSButton *removeArgumentButton;
@property (nonatomic, weak) IBOutlet NSButton *removeVariableButton;
@property (nonatomic, strong, readwrite, nullable) UDScheme *scheme;
@property (nonatomic, strong, readwrite, nullable) UDSchemeRunOptions *options;
@property (nonatomic, readwrite) NSModalResponse returnCode;
@end

@implementation UDSchemeEditorController {
    __weak id _target;
    SEL _action;
}

/// The XIB is the framework's, not the app's: compiled on macOS, as it is on GNUstep.
- (instancetype)init {
    NSBundle *bundle = [NSBundle bundleForClass:[UDSchemeEditorController class]];
    NSString *path = [bundle pathForResource:@"UDSchemeEditor" ofType:@"nib"]
                  ?: [bundle pathForResource:@"UDSchemeEditor" ofType:@"xib"];
    return [super initWithWindowNibPath:path owner:self];
}

- (void)beginSheetForWindow:(NSWindow *)window scheme:(UDScheme *)scheme target:(id)target action:(SEL)action {
    _scheme = scheme;
    _options = [scheme runOptions];
    _target = target;
    _action = action;
    _returnCode = NSModalResponseCancel;
    (void)self.window;
    _titleField.stringValue = [NSString stringWithFormat:@"Run “%@”", scheme.name];
    // where only those on are kept, every one is on: no checkbox
    if (!_options.keepsDisabledOptions) {
        for (NSTableView *table in @[ _argumentsTable, _environmentTable ]) {
            NSTableColumn *enabled = [table tableColumnWithIdentifier:@"enabled"];
            if (enabled) [table removeTableColumn:enabled];
        }
    }
    [_argumentsTable reloadData];
    [_environmentTable reloadData];
    [self _updateButtons];
    [NSApp beginSheet:self.window modalForWindow:window modalDelegate:self
       didEndSelector:@selector(_sheetDidEnd:returnCode:contextInfo:) contextInfo:NULL];
}

- (void)_sheetDidEnd:(NSWindow *)sheet returnCode:(NSInteger)returnCode contextInfo:(void *)contextInfo {
    [sheet orderOut:self];
    id target = _target;
    if (target && _action) [NSApp sendAction:_action to:target from:self];
}

- (NSMutableArray<UDSchemeOption *> *)_optionsOfTable:(NSTableView *)table {
    return table == _environmentTable ? _options.environment : _options.arguments;
}

- (void)_updateButtons {
    _removeArgumentButton.enabled = _argumentsTable.selectedRow >= 0;
    _removeVariableButton.enabled = _environmentTable.selectedRow >= 0;
}

// MARK: - The tables

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)[self _optionsOfTable:tableView].count;
}

- (nullable id)tableView:(NSTableView *)tableView objectValueForTableColumn:(nullable NSTableColumn *)column row:(NSInteger)row {
    NSArray<UDSchemeOption *> *options = [self _optionsOfTable:tableView];
    if (row < 0 || row >= (NSInteger)options.count) return nil;
    UDSchemeOption *option = options[(NSUInteger)row];
    NSString *identifier = column.identifier;
    if ([identifier isEqualToString:@"enabled"]) return @(option.enabled ? NSControlStateValueOn : NSControlStateValueOff);
    if ([identifier isEqualToString:@"name"]) return option.name ?: @"";
    return option.value;
}

- (void)tableView:(NSTableView *)tableView setObjectValue:(nullable id)value forTableColumn:(nullable NSTableColumn *)column row:(NSInteger)row {
    NSArray<UDSchemeOption *> *options = [self _optionsOfTable:tableView];
    if (row < 0 || row >= (NSInteger)options.count) return;
    UDSchemeOption *option = options[(NSUInteger)row];
    NSString *identifier = column.identifier;
    if ([identifier isEqualToString:@"enabled"]) option.enabled = [value integerValue] == NSControlStateValueOn;
    else if ([identifier isEqualToString:@"name"]) option.name = [value description] ?: @"";
    else option.value = [value description] ?: @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    [self _updateButtons];
}

// MARK: - Adding, removing

- (void)_add:(UDSchemeOption *)option to:(NSTableView *)table column:(NSString *)identifier {
    [self.window makeFirstResponder:nil];
    NSMutableArray<UDSchemeOption *> *options = [self _optionsOfTable:table];
    [options addObject:option];
    [table reloadData];
    NSInteger row = (NSInteger)options.count - 1;
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    NSInteger column = [table columnWithIdentifier:identifier];
    if (column >= 0) [table editColumn:column row:row withEvent:nil select:YES];
    [self _updateButtons];
}

- (void)_removeSelectedOf:(NSTableView *)table {
    NSInteger row = table.selectedRow;
    NSMutableArray<UDSchemeOption *> *options = [self _optionsOfTable:table];
    if (row < 0 || row >= (NSInteger)options.count) {
        NSBeep();
        return;
    }
    [self.window makeFirstResponder:nil];
    [options removeObjectAtIndex:(NSUInteger)row];
    [table reloadData];
    [table deselectAll:nil];
    [self _updateButtons];
}

- (IBAction)addArgument:(id)sender {
    [self _add:[UDSchemeOption argument:@"" enabled:YES] to:_argumentsTable column:@"value"];
}

- (IBAction)removeArgument:(id)sender {
    [self _removeSelectedOf:_argumentsTable];
}

- (IBAction)addVariable:(id)sender {
    [self _add:[UDSchemeOption variable:@"" value:@"" enabled:YES] to:_environmentTable column:@"name"];
}

- (IBAction)removeVariable:(id)sender {
    [self _removeSelectedOf:_environmentTable];
}

// MARK: - Closing

/// The sheet ended: GNUstep's modal loop notices only with the next event, so one comes.
- (void)_endSheet:(NSModalResponse)code {
    [NSApp endSheet:self.window returnCode:code];
    NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
                                      timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0];
    [NSApp postEvent:wake atStart:NO];
}

- (IBAction)close:(id)sender {
    [self.window makeFirstResponder:nil];
    // what was added and left empty is no option
    NSMutableArray<UDSchemeOption *> *empty = [NSMutableArray array];
    for (UDSchemeOption *option in _options.arguments) {
        if (![option.value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length) [empty addObject:option];
    }
    for (UDSchemeOption *option in _options.environment) {
        if (!option.name.length) [empty addObject:option];
    }
    for (UDSchemeOption *option in empty) {
        [_options.arguments removeObjectIdenticalTo:option];
        [_options.environment removeObjectIdenticalTo:option];
    }
    NSError *error = nil;
    if (![_scheme saveRunOptions:_options error:&error]) {
        if (error) [NSApp presentError:error];
        else NSBeep();
        return;
    }
    _returnCode = NSModalResponseOK;
    [self _endSheet:NSModalResponseOK];
}

@end
