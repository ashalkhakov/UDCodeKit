/*---------------------------------------------------------------------------------------------
 *  UDCommandsTests.m
 *
 *  VS Code's commands and contributed menus: registered and run, a
 *  manifest's contributes read, New File…'s entries in VS Code's order in
 *  Xcode's chooser, one entry run at once, back to the chooser from an
 *  entry's options, UDCode's own commands.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>
#import "UDCodeTestCase.h"
#import "UDDocument.h"
#import "UDDocumentWindowController.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDCommandsTests : UDCodeTestCase
@end

/// A window that notes the untitled documents and the URLs it is asked to
/// open.
@interface UDNotingWorkbench : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *untitled;
@property (nonatomic, strong) NSMutableArray<NSURL *> *shown;
@end

@implementation UDNotingWorkbench
- (void)showURL:(NSURL *)url {
    if (!_shown) _shown = [NSMutableArray array];
    [_shown addObject:url];
}
- (void)openUntitledDocumentWithText:(NSString *)text languageMode:(NSString *)identifier {
    if (!_untitled) _untitled = [NSMutableArray array];
    [_untitled addObject:identifier];
}
@end

@interface UDDocumentWindowController (CommandsTesting)
@property (nonatomic, strong) UDEditorTabsController *editorTabs;
@end

@implementation UDCommandsTests {
    NSString *_menu;
}

- (void)setUp {
    [super setUp];
    _menu = [@"test/" stringByAppendingString:[NSUUID UUID].UUIDString];
}

- (void)testACommandRunsForItsWindow {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    NSString *command = [_menu stringByAppendingString:@".run"];
    XCTAssertFalse([commands hasCommand:command]);
    XCTAssertNil([commands executeCommand:command workbench:nil arguments:@[]], @"none registered");
    __block id ranFor = nil;
    [commands registerCommand:command handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        ranFor = workbench;
        return arguments.firstObject;
    }];
    id<UDWorkbench> workbench = (id<UDWorkbench>)[[NSObject alloc] init];
    XCTAssertTrue([commands hasCommand:command]);
    XCTAssertEqualObjects([commands executeCommand:command workbench:workbench arguments:@[ @42 ]], @42);
    XCTAssertEqual(ranFor, workbench);
}

/// contributes.commands' titles (shortTitle first) and contributes.menus'
/// entries (group@order); an entry whose command has no title is left out.
- (void)testAManifestsContributions {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    [commands addContributions:@{
        @"commands": @[ @{ @"command": @"t.newClass", @"title": @"New Cappuccino Class…", @"shortTitle": @"Cappuccino Class…" },
                        @{ @"command": @"t.newApp", @"title": @"Cappuccino Application…" } ],
        @"menus": @{ _menu: @[ @{ @"command": @"t.newClass", @"group": @"Cappuccino@2" },
                               @{ @"command": @"t.newApp", @"group": @"Cappuccino@1" },
                               @{ @"command": @"t.untitled", @"group": @"Cappuccino" } ] } }
                        source:@"Objective-J"];
    NSArray<UDMenuEntry *> *entries = [commands entriesOfMenu:_menu];
    XCTAssertEqualObjects([entries valueForKey:@"title"], (@[ @"Cappuccino Class…", @"Cappuccino Application…" ]));
    XCTAssertEqualObjects([entries valueForKey:@"group"], (@[ @"Cappuccino", @"Cappuccino" ]));
    XCTAssertEqualObjects([entries valueForKey:@"order"], (@[ @2, @1 ]));
    XCTAssertEqualObjects([entries valueForKey:@"source"], (@[ @"Objective-J", @"Objective-J" ]));
}

- (UDMenuEntry *)entry:(NSString *)title group:(NSString *)group source:(NSString *)source order:(NSInteger)order {
    return [[UDMenuEntry alloc] initWithCommand:title title:title group:group source:source order:order];
}

/// VS Code's New File… order: File's group, then Notebook's, then the
/// others; the built-in first; then by extension, Z to A; a section per
/// group, File's titled File; the selected one's extension under them.
- (void)testTheChooserListsThemInVSCodesOrder {
    NSArray<UDMenuEntry *> *entries = @[ [self entry:@"Cappuccino Class…" group:@"Cappuccino" source:@"Objective-J" order:0],
                                         [self entry:@"Jupyter Notebook" group:@"notebook" source:@"Jupyter" order:0],
                                         [self entry:@"Python File" group:@"file" source:@"Python" order:0],
                                         [self entry:@"Zig Module" group:@"Zig" source:@"Zig" order:0],
                                         [self entry:@"Text File" group:@"file" source:UDCommandSourceBuiltIn order:1],
                                         [self entry:@"Cappuccino Application…" group:@"Cappuccino" source:@"Objective-J" order:0] ];
    UDTemplateChooserController *chooser = [[UDTemplateChooserController alloc] initWithEntries:entries prompt:@"Choose a template for your new file:"];
    XCTAssertEqualObjects(chooser.sections, (@[ @"File", @"Notebook", @"Zig", @"Cappuccino" ]));
    XCTAssertNotNil(chooser.window, @"its XIB");
    XCTAssertEqualObjects(chooser.promptField.stringValue, @"Choose a template for your new file:");

    NSOutlineView *outline = chooser.outlineView;
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        id item = [outline itemAtRow:row];
        [rows addObject:[item isKindOfClass:[UDMenuEntry class]] ? [@"  " stringByAppendingString:[item title]] : item];
    }
    XCTAssertEqualObjects(rows, (@[ @"File", @"  Text File", @"  Python File", @"Notebook", @"  Jupyter Notebook",
                                    @"Zig", @"  Zig Module", @"Cappuccino", @"  Cappuccino Application…", @"  Cappuccino Class…" ]));

    XCTAssertEqualObjects(chooser.selectedEntry.title, @"Text File");
    XCTAssertEqual(outline.selectedRow, 1);
    XCTAssertEqualObjects(chooser.summaryField.stringValue, UDCommandSourceBuiltIn);
    XCTAssertTrue([chooser.nextButton isEnabled]);
    XCTAssertFalse([outline.delegate outlineView:outline shouldSelectItem:@"Zig"]);
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:2] byExtendingSelection:NO];
    XCTAssertEqualObjects(chooser.selectedEntry.title, @"Python File");
    XCTAssertEqualObjects(chooser.summaryField.stringValue, @"Python");

    [chooser performSelector:@selector(next:) withObject:nil afterDelay:0.2 inModes:@[ NSModalPanelRunLoopMode ]];
    XCTAssertEqualObjects([chooser runModal].title, @"Python File");
    [chooser performSelector:@selector(cancel:) withObject:nil afterDelay:0.2 inModes:@[ NSModalPanelRunLoopMode ]];
    XCTAssertNil([chooser runModal]);
}

/// A menu of one entry: its command run at once, no chooser.
- (void)testOneEntryRunsAtOnce {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    NSString *command = [_menu stringByAppendingString:@".only"];
    __block id ranFor = nil;
    __block NSInteger runs = 0;
    [commands registerCommand:command handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        ranFor = workbench;
        runs++;
        return nil;
    }];
    [UDTemplateChooserController runMenu:_menu prompt:@"" workbench:nil];
    XCTAssertEqual(runs, 0, @"an empty menu");
    [commands appendMenuItemToMenu:_menu command:command title:@"Only" group:@"file" order:1];
    id<UDWorkbench> workbench = (id<UDWorkbench>)[[NSObject alloc] init];
    [UDTemplateChooserController runMenu:_menu prompt:@"" workbench:workbench];
    XCTAssertEqual(runs, 1);
    XCTAssertEqual(ranFor, workbench);
}

/// Back from an entry's options (Xcode's Previous): the chooser, that entry
/// selected, even in a menu of one.
- (void)testBackFromAnEntrysOptions {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    NSString *command = [_menu stringByAppendingString:@".only"];
    __block NSInteger runs = 0;
    [commands registerCommand:command handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        runs++;
        return nil;
    }];
    [commands appendMenuItemToMenu:_menu command:command title:@"Only" group:@"file" order:1];
    __block NSString *selected = nil;
    void (^next)(void) = ^{
        UDTemplateChooserController *chooser = NSApp.modalWindow.windowController;
        selected = chooser.selectedEntry.command;
        [chooser next:nil];
    };
    [self performSelector:@selector(runBlock:) withObject:next afterDelay:0.2 inModes:@[ NSModalPanelRunLoopMode ]];
    [UDTemplateChooserController runMenu:_menu prompt:@"" workbench:nil selecting:command];
    XCTAssertEqualObjects(selected, command, @"the chooser, its entry selected");
    XCTAssertEqual(runs, 1);
    XCTAssertTrue([commands hasCommand:UDCommandShowNewFileEntries], @"New File… itself, for the kits' Previous");
}

- (void)runBlock:(void (^)(void))block {
    block();
}

/// UDCode's own: Text File (File › New's, as VS Code's) an untitled
/// document in the window; Empty, the projects'; vscode.openFolder a
/// project's window.
- (void)testUDCodesOwnCommands {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    UDMenuEntry *text = [commands entriesOfMenu:UDMenuNewFile].firstObject;
    XCTAssertEqualObjects(text.title, @"Text File");
    XCTAssertEqualObjects(text.group, @"file");
    XCTAssertEqualObjects(text.source, UDCommandSourceBuiltIn);
    XCTAssertEqualObjects([commands entriesOfMenu:UDMenuNewProject].firstObject.title, @"Empty");
    XCTAssertTrue([commands hasCommand:@"vscode.open"]);

    UDNotingWorkbench *workbench = [[UDNotingWorkbench alloc] init];
    [commands executeCommand:text.command workbench:(id<UDWorkbench>)workbench arguments:@[]];
    XCTAssertEqualObjects(workbench.untitled, @[ @"plaintext" ]);

    UDRecentsNotingController *documents = [self recentsKeepingController];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL];
    NSURL *folder = [NSURL fileURLWithPath:path];
    NSURL *file = [folder URLByAppendingPathComponent:@"notes.txt"];
    [@"" writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [commands executeCommand:@"vscode.open" workbench:(id<UDWorkbench>)workbench arguments:@[ file ]];
    XCTAssertEqualObjects(workbench.shown, @[ file ], @"vscode.open: a file in the window");
    [commands executeCommand:@"vscode.openFolder" workbench:nil arguments:@[ folder ]];
    UDWorkspace *workspace = [documents workspaceOfFolderURL:folder];
    XCTAssertNotNil(workspace);
    [workspace close];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

/// With no window, File from Template…'s entry runs in VS Code's empty
/// window: no tab of its own, the new file's alone.
- (void)testTheEmptyWindowHasNoTab {
    UDDocumentWindowController *window = (UDDocumentWindowController *)[[UDDocumentController sharedController] openEmptyWindow];
    XCTAssertTrue([window isKindOfClass:[UDDocumentWindowController class]]);
    XCTAssertEqual(window.editorTabs.items.count, 0u);
    [[UDCommandRegistry sharedRegistry] executeCommand:@"workbench.action.files.newUntitledFile" workbench:(id<UDWorkbench>)window arguments:@[]];
    XCTAssertEqual(window.editorTabs.items.count, 1u);
    [(NSDocument *)window.document close];
}

@end
