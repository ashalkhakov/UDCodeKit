//
//  UDChangeLanguageModeTests.m
//
//  Change Language Mode, as VS Code's: its quick pick for the front text
//  tab, a mode picked making the tab's editor again, Auto Detect, and
//  Configure File Association writing files.associations; a document whose
//  mode its file gives following them; ⌘K M.
//

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>
#import "AppDelegate.h"
#import "UDApplication.h"
#import "UDDocument.h"
#import "UDDocumentWindowController.h"

@interface UDDocumentWindowController (ChangeLanguageModeTesting)
@property (nonatomic, strong) UDEditorTabsController *editorTabs;
@property (nonatomic, weak) NSButton *inspectorLanguage;
@end

@interface UDChangeLanguageModeTests : UDCodeTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) UDWorkspace *workspace;
@property (nonatomic, strong) UDDocumentWindowController *controller;
@end

@implementation UDChangeLanguageModeTests

- (void)setUp {
    [super setUp];
    _folder = UDRealPath([NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString]);
    [[NSFileManager defaultManager] createDirectoryAtPath:[_folder stringByAppendingPathComponent:@".vscode"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [@"{\n    // this folder's\n    \"files.associations\": { \"*.json\": \"json\" }\n}\n"
        writeToFile:[_folder stringByAppendingPathComponent:@".vscode/settings.json"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [@"{ \"a\": 1 }\n" writeToFile:[_folder stringByAppendingPathComponent:@"data.json"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    _workspace = [[[AppDelegate alloc] init] openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    _controller = _workspace.windowControllers.firstObject;
    [_controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"data.json"]]];
}

- (void)tearDown {
    [_controller close];
    [_workspace close];
    [[NSFileManager defaultManager] removeItemAtPath:_folder error:NULL];
    [super tearDown];
}

- (UDCodeDocument *)frontDocument {
    return _controller.editorTabs.selectedItem.representedObject;
}

- (UDCodeEditorViewController *)frontEditor {
    return (UDCodeEditorViewController *)[_controller.editorTabs viewControllerForItem:_controller.editorTabs.selectedItem];
}

/// The quick pick's item labelled @a label picked.
- (void)pick:(NSString *)label {
    UDQuickPickController *picker = _controller.quickPick;
    NSUInteger row = [[picker.shownItems valueForKey:@"label"] indexOfObject:label];
    XCTAssertNotEqual(row, NSNotFound, @"%@", label);
    if (row == NSNotFound) return;
    [picker.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [picker pick:nil];
}

/// Change Language Mode, and @a then done while its pick shows.
- (void)changeLanguageModeThen:(void (^)(UDQuickPickController *picker))then {
    __block BOOL done = NO;
    [self whenASheetShows:^{
        then(self->_controller.quickPick);
        done = YES;
    }];
    [_controller changeLanguageMode:nil];
    UDRunUntil(done, 5);
    XCTAssertTrue(done, @"the pick shown");
}

- (void)testThePickListsAsVSCodesAndAModePickedMakesTheTabAgain {
    UDCodeDocument *document = [self frontDocument];
    UDCodeEditorViewController *before = [self frontEditor];
    XCTAssertEqualObjects(document.languageMode.identifier, @"json");
    XCTAssertEqualObjects(_controller.inspectorLanguage.title, @"JSON");

    [self changeLanguageModeThen:^(UDQuickPickController *picker) {
        XCTAssertEqualObjects(picker.placeholder, @"Select Language Mode");
        NSArray<UDQuickPickItem *> *items = picker.items;
        XCTAssertEqualObjects(items[0].label, @"Auto Detect");
        XCTAssertEqualObjects(items[1].label, @"Configure File Association for '.json'...");
        XCTAssertTrue(items[2].separator);
        XCTAssertEqualObjects(items[2].label, @"languages (identifier)");
        NSArray *languages = [[items subarrayWithRange:NSMakeRange(3, items.count - 3)] valueForKey:@"label"];
        XCTAssertEqualObjects(languages, [languages sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]);
        NSUInteger json = [languages indexOfObject:@"JSON"], xml = [languages indexOfObject:@"XML"];
        XCTAssertEqualObjects(items[3 + json].descriptionText, @"(json) - Configured Language");
        XCTAssertEqualObjects(items[3 + xml].descriptionText, @"(xml)");
        [self pick:@"YAML"];
    }];
    XCTAssertEqualObjects(document.languageMode.identifier, @"yaml");
    UDCodeEditorViewController *after = [self frontEditor];
    XCTAssertTrue([after isKindOfClass:[UDCodeEditorViewController class]]);
    XCTAssertNotEqual(after, before, @"the tab's editor made again");
    XCTAssertEqualObjects(after.textView.string, @"{ \"a\": 1 }\n");
    XCTAssertEqualObjects(_controller.inspectorLanguage.title, @"YAML");

    [self changeLanguageModeThen:^(UDQuickPickController *picker) { [self pick:@"Auto Detect"]; }];
    XCTAssertEqualObjects(document.languageMode.identifier, @"json", @"its file's");

    [self changeLanguageModeThen:^(UDQuickPickController *picker) { [self pick:@"Plain Text"]; }];
    [[UDLanguageModeRegistry sharedRegistry] setFileAssociations:@{ @"*.json": @"yaml" } ofFolderURL:[NSURL fileURLWithPath:_folder]];
    XCTAssertEqualObjects(document.languageMode.identifier, @"plaintext", @"a mode picked stays");
}

- (void)testConfigureFileAssociationWritesTheFoldersSettingAndTheFileFollows {
    UDCodeDocument *document = [self frontDocument];
    __block BOOL associated = NO;
    [self changeLanguageModeThen:^(UDQuickPickController *first) {
        [self pick:@"Configure File Association for '.json'..."];
        // the second pick, which shows 50 ms after the first ends
        [self whenASheetShows:^{
            UDQuickPickController *picker = self->_controller.quickPick;
            XCTAssertEqualObjects(picker.placeholder, @"Select Language Mode to Associate with '.json'");
            NSUInteger json = [[picker.items valueForKey:@"label"] indexOfObject:@"JSON"];
            XCTAssertEqualObjects(picker.items[json].descriptionText, @"Current Association");
            [self pick:@"YAML"];
            associated = YES;
        }];
    }];
    UDRunUntil(associated, 5);
    XCTAssertTrue(associated, @"the second pick shown");

    NSString *settings = [NSString stringWithContentsOfFile:[_folder stringByAppendingPathComponent:@".vscode/settings.json"]
                                                   encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertEqualObjects(settings, @"{\n    // this folder's\n    \"files.associations\": { \"*.json\": \"yaml\" }\n}\n",
                          @"the folder's, as it has *.json; its comment kept");
    XCTAssertEqualObjects(document.languageMode.identifier, @"yaml", @"its file's mode follows");
    XCTAssertEqualObjects(_controller.inspectorLanguage.title, @"YAML");
}

- (void)testCommandKThenMChangesTheLanguageMode {
    if (![NSApp isKindOfClass:[UDApplication class]]) return;
    UDApplication *application = (UDApplication *)NSApp;
    NSEvent *(^key)(NSString *, NSEventModifierFlags) = ^(NSString *characters, NSEventModifierFlags flags) {
        return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags timestamp:0
                            windowNumber:self->_controller.window.windowNumber context:nil characters:characters
             charactersIgnoringModifiers:characters isARepeat:NO keyCode:0];
    };
    [_controller.window makeKeyAndOrderFront:nil];
    [application sendEvent:key(@"k", NSEventModifierFlagCommand)];
    XCTAssertTrue(application.awaitingChord);
    [application sendEvent:key(@"x", 0)];
    XCTAssertFalse(application.awaitingChord, @"another key: no chord");
    UDQuickPickController *before = _controller.quickPick;
    [application sendEvent:key(@"k", NSEventModifierFlagCommand)];
    [application sendEvent:key(@"m", 0)];
    UDRunUntil(_controller.quickPick != before, 1);
    XCTAssertFalse(application.awaitingChord);
    XCTAssertNotEqual(_controller.quickPick, before, @"Change Language Mode's pick shown");
    XCTAssertEqualObjects(_controller.quickPick.placeholder, @"Select Language Mode");
    [_controller.quickPick cancel:nil];
}

@end
