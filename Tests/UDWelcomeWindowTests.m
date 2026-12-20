/*---------------------------------------------------------------------------------------------
 *  UDWelcomeWindowTests.m
 *
 *  The Welcome window: loaded and connected, its recent projects (the test's,
 *  never the user's), opening one, and the user's choice of showing it at
 *  launch.
 *--------------------------------------------------------------------------------------------*/

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import "UDWelcomeWindowController.h"
#import "AppDelegate.h"
#import "UDDocument.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDWelcomeWindowTests : UDCodeTestCase
@end

@implementation UDWelcomeWindowTests {
    UDWelcomeWindowController *_welcome;
    NSString *_folder;
    id _showsAtLaunch;
}

- (void)setUp {
    [super setUp];
    _showsAtLaunch = [[NSUserDefaults standardUserDefaults] objectForKey:@"UDWelcomeWindowShowsAtLaunch"];
    _folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:_folder withIntermediateDirectories:YES attributes:nil error:NULL];
    _welcome = [[UDWelcomeWindowController alloc] init];
}

- (void)tearDown {
    [_welcome close];
    _welcome = nil;
    if (_showsAtLaunch) [[NSUserDefaults standardUserDefaults] setObject:_showsAtLaunch forKey:@"UDWelcomeWindowShowsAtLaunch"];
    else [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"UDWelcomeWindowShowsAtLaunch"];
    [[NSFileManager defaultManager] removeItemAtPath:_folder error:NULL];
    [super tearDown];
}

- (NSURL *)folderNamed:(NSString *)name {
    NSString *path = [_folder stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL];
    return [NSURL fileURLWithPath:path];
}

- (nullable NSButton *)buttonTitled:(NSString *)title {
    for (NSView *view in [(NSView *)_welcome.window.contentView subviews])
        if ([view isKindOfClass:[NSButton class]] && [((NSButton *)view).title isEqualToString:title]) return (NSButton *)view;
    return nil;
}

- (void)testItLoadsConnected {
    XCTAssertNotNil(_welcome.window);
    XCTAssertNotNil(_welcome.versionField);
    XCTAssertNotNil(_welcome.recentsTable);
    XCTAssertNotNil(_welcome.noRecentsField);
    XCTAssertNotNil(_welcome.cloneButton);
    XCTAssertNotNil(_welcome.showsAtLaunchButton);
    XCTAssertEqual(_welcome.recentsTable.dataSource, (id)_welcome);
    XCTAssertEqualObjects(NSStringFromSelector(_welcome.recentsTable.doubleAction), @"openRecentProject:");

    NSDictionary<NSString *, Class> *responders = @{
        @"Create New Project…": [AppDelegate class],
        @"Clone Git Repository…": [UDWelcomeWindowController class],
        @"Open Existing Project…": [UDDocumentController class] };
    [responders enumerateKeysAndObjectsUsingBlock:^(NSString *title, Class responder, BOOL *stop) {
        NSButton *button = [self buttonTitled:title];
        XCTAssertNotNil(button, @"%@", title);
        XCTAssertTrue(button.action && [responder instancesRespondToSelector:button.action], @"%@: %@", title, NSStringFromSelector(button.action));
    }];

    NSMenu *menu = _welcome.recentsTable.menu;
    XCTAssertEqualObjects([menu.itemArray valueForKey:@"title"], (@[ @"Open", @"Show in Finder" ]));
    for (NSMenuItem *item in menu.itemArray) XCTAssertEqual(item.target, (id)_welcome, @"%@", item.title);
}

/// The recent folders and workspace files, the latest first; not files,
/// nor what is gone. None: "No Recent Projects".
- (void)testItListsTheRecentProjects {
    UDRecentsNotingController *documents = [self recentsKeepingController];
    NSURL *older = [self folderNamed:@"Older"], *latest = [self folderNamed:@"Latest"];
    NSURL *file = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"main.c"]];
    [@"int main(void) { return 0; }\n" writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSURL *gone = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Gone"]];
    for (NSURL *url in @[ gone, older, file, latest ]) [documents noteNewRecentDocumentURL:url];

    [_welcome showWindow:nil];
    XCTAssertEqualObjects(_welcome.recentProjectURLs, (@[ latest, older ]));
    XCTAssertEqual(_welcome.recentsTable.numberOfRows, 2);
    NSAttributedString *row = [_welcome.recentsTable.dataSource tableView:_welcome.recentsTable
                                                objectValueForTableColumn:[_welcome.recentsTable tableColumnWithIdentifier:@"project"] row:0];
    XCTAssertEqualObjects(row.string, ([NSString stringWithFormat:@"Latest\n%@", _folder.stringByAbbreviatingWithTildeInPath]));
    XCTAssertTrue([_welcome.noRecentsField isHidden]);

    [documents.noted removeAllObjects];
    [_welcome showWindow:nil];
    XCTAssertEqual(_welcome.recentsTable.numberOfRows, 0);
    XCTAssertFalse([_welcome.noRecentsField isHidden]);
    XCTAssertEqualObjects(_welcome.noRecentsField.stringValue, @"No Recent Projects");
}

/// A recent project double-clicked opens as a project, and the Welcome
/// window closes; so it does when a project opens from anywhere else.
- (void)testARecentProjectOpens {
    UDRecentsNotingController *documents = [self recentsKeepingController];
    NSURL *project = [self folderNamed:@"Project"];
    [documents noteNewRecentDocumentURL:project];
    [_welcome showWindow:nil];
    [_welcome.recentsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    [_welcome openRecentProject:nil];

    UDWorkspace *workspace = [documents workspaceOfFolderURL:project];
    XCTAssertNotNil(workspace);
    XCTAssertFalse(_welcome.window.isVisible);

    [_welcome showWindow:nil];
    [_welcome openRecentProject:nil];
    XCTAssertFalse(_welcome.window.isVisible, @"open already: brought to the front");
    [workspace close];

    [_welcome showWindow:nil];
    UDWorkspace *other = [documents openFolderAtURL:[self folderNamed:@"Other"]];
    XCTAssertFalse(_welcome.window.isVisible, @"opened from elsewhere");
    [other close];
}

/// The checkbox is the user's choice; with it on, launching shows the
/// Welcome window in place of an untitled document.
- (void)testShowingItAtLaunchIsTheUsersChoice {
    AppDelegate *app = [[AppDelegate alloc] init];
    [_welcome showWindow:nil];
    XCTAssertEqual(_welcome.showsAtLaunchButton.state, [UDWelcomeWindowController showsAtLaunch] ? NSControlStateValueOn : NSControlStateValueOff);

    UDWelcomeWindowController.showsAtLaunch = YES;
    [_welcome showWindow:nil];
    [_welcome.showsAtLaunchButton performClick:nil];
    XCTAssertFalse(UDWelcomeWindowController.showsAtLaunch);
    XCTAssertTrue([app applicationShouldOpenUntitledFile:NSApp], @"an untitled document");

    [_welcome.showsAtLaunchButton performClick:nil];
    XCTAssertTrue(UDWelcomeWindowController.showsAtLaunch);
    XCTAssertFalse([app applicationShouldOpenUntitledFile:NSApp], @"the Welcome window instead");
    BOOL shown = NO;
    for (NSWindow *window in NSApp.windows) {
        if (window == _welcome.window || ![window.windowController isKindOfClass:[UDWelcomeWindowController class]] || !window.isVisible) continue;
        shown = YES;
        [window close];
    }
    XCTAssertTrue(shown);
}

@end
