/*---------------------------------------------------------------------------------------------
 *  UDMainMenuTests.m
 *
 *  The main menu is Xcode 26's: its menus in Xcode's order, every item
 *  connected, Xcode's keys on the items UDCode shares with it, and no key on
 *  two items. GNUstep shows the application's menu as Info, and adds a Quit
 *  item of its own after the menus.
 *--------------------------------------------------------------------------------------------*/

#import <AppKit/AppKit.h>
#import "UDCodeTestCase.h"
#import "AppDelegate.h"

@interface UDMainMenuTests : UDCodeTestCase
@end

/// The nib's owner: NSApplication's delegate outlet, without the application.
@interface UDMainMenuOwner : NSObject
@property (strong) id delegate;
@end

@implementation UDMainMenuOwner
@end

@implementation UDMainMenuTests {
    NSArray *_objects;
}

- (NSMenu *)loadMainMenu {
    NSMenu *main = NSApp.mainMenu, *windows = NSApp.windowsMenu, *services = NSApp.servicesMenu;
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"MainMenu" bundle:[NSBundle bundleForClass:[AppDelegate class]]];
    XCTAssertNotNil(nib);
    NSArray *objects = nil;
    XCTAssertTrue([nib instantiateWithOwner:[UDMainMenuOwner new] topLevelObjects:&objects]);
    _objects = objects;
    if (main) NSApp.mainMenu = main;
    if (windows) NSApp.windowsMenu = windows;
    if (services) NSApp.servicesMenu = services;
    for (id each in objects)
        if ([each isKindOfClass:[NSMenu class]] && [each numberOfItems] > 5) return each;
    return nil;
}

/// The application's menu's title as the main menu shows it.
#ifdef GNUSTEP
static NSString *const UDAppMenuTitle = @"Info";
#else
static NSString *const UDAppMenuTitle = @"UDCode";
#endif

/// The main menu's menus, without the items GNUstep adds after them.
static NSArray<NSMenuItem *> *UDMenusOf(NSMenu *menu) {
    NSMutableArray<NSMenuItem *> *menus = [NSMutableArray array];
    for (NSMenuItem *item in menu.itemArray)
        if (item.submenu) [menus addObject:item];
    return menus;
}

/// The item at @a path, its titles from the main menu down; "UDCode" is
/// the application's menu.
static NSMenuItem *UDItemAt(NSMenu *menu, NSArray<NSString *> *path) {
    NSMenuItem *item = nil;
    for (NSString *each in path) {
        NSString *title = item == nil && [each isEqualToString:@"UDCode"] ? UDAppMenuTitle : each;
        item = [menu itemWithTitle:title];
        menu = item.submenu;
    }
    return item;
}

/// Its key as Xcode's menus write it: ⌃⌥⇧⌘ then the key, a letter lower case.
static NSString *UDKeyOf(NSMenuItem *item) {
    NSString *key = item.keyEquivalent;
    if (key.length == 0) return @"";
    NSEventModifierFlags flags = item.keyEquivalentModifierMask;
    unichar c = [key characterAtIndex:0];
    if (c >= 'A' && c <= 'Z') {
        flags |= NSEventModifierFlagShift;
        key = key.lowercaseString;
    }
    if (c >= 0xF704 && c <= 0xF70F) key = [NSString stringWithFormat:@"F%d", c - 0xF703];
    else if (c == '\r') key = @"↩";
    NSMutableString *s = [NSMutableString string];
    if (flags & NSEventModifierFlagControl) [s appendString:@"⌃"];
    if (flags & NSEventModifierFlagOption) [s appendString:@"⌥"];
    if (flags & NSEventModifierFlagShift) [s appendString:@"⇧"];
    if (flags & NSEventModifierFlagCommand) [s appendString:@"⌘"];
    [s appendString:key];
    return s;
}

static void UDEachItem(NSMenu *menu, NSArray *path, void (^block)(NSMenuItem *, NSArray *)) {
    for (NSMenuItem *item in path.count ? menu.itemArray : UDMenusOf(menu)) {
        NSArray *here = [path arrayByAddingObject:item.title];
        block(item, here);
        if (item.submenu) UDEachItem(item.submenu, here, block);
    }
}

- (void)testTheMenusAreXcodesInItsOrder {
    NSMenu *menu = [self loadMainMenu];
    NSMutableArray *titles = [NSMutableArray array];
    for (NSMenuItem *item in UDMenusOf(menu)) [titles addObject:item.title];
    XCTAssertEqualObjects(titles, (@[ UDAppMenuTitle, @"File", @"Edit", @"View", @"Find", @"Navigate", @"Editor",
                                      @"Product", @"Debug", @"Integrate", @"Window", @"Help" ]));
    // a folder is opened by Open…, as Xcode's
    XCTAssertNil([[menu itemWithTitle:@"File"].submenu itemWithTitle:@"Open Folder…"]);
}

- (void)testEveryItemDoesSomething {
    NSMenu *menu = [self loadMainMenu];
    AppDelegate *delegate = nil;
    for (id each in _objects)
        if ([each isKindOfClass:[AppDelegate class]]) delegate = each;
    UDEachItem(menu, @[], ^(NSMenuItem *item, NSArray *path) {
        if (item.isSeparatorItem || ![item isEnabled]) return;
        XCTAssertTrue(item.action != NULL || item.submenu != nil, @"%@ does nothing", path);
    });
    for (NSArray *path in @[ @[ @"Product", @"Scheme", @"Launch Configuration" ],
                             @[ @"Product", @"Perform Action", @"Run Task" ] ])
        XCTAssertEqual(UDItemAt(menu, path).submenu.delegate, (id)delegate, @"%@ is filled when it opens", path);
}

- (void)testTheKeysAreXcodes {
    NSMenu *menu = [self loadMainMenu];
    NSDictionary<NSString *, NSString *> *keys = @{
        @"UDCode/Settings…": @"⌘,",
        @"File/New/Tab": @"⌘t",
        @"File/New/File from Template…": @"⌘n",
        @"File/New/Project…": @"⇧⌘n",
        @"File/Open…": @"⌘o",
        @"File/Open Quickly…": @"⇧⌘o",
        @"File/Close Tab": @"⌘w",
        @"File/Close Other Tabs": @"⌥⌘w",
        @"File/Close Window": @"⇧⌘w",
        @"File/Save": @"⌘s",
        @"File/Save All": @"⌥⌘s",
        @"File/Save As…": @"⌥⇧⌘s",
        @"File/Print…": @"⌘p",
        @"Edit/Format/Show Fonts": @"⌃⇧⌘t",
        @"View/Navigators/Find": @"⌘4",
        @"View/Navigators/Tests": @"⌘6",
        @"View/Debug Area/Show Debug Area": @"⇧⌘y",
        @"View/Show Library": @"⇧⌘l",
        @"View/Show Toolbar": @"⌥⌘t",
        @"Find/Find in Workspace…": @"⇧⌘f",
        @"Find/Find Selected Symbol in Workspace": @"⌃⇧⌘f",
        @"Find/Find…": @"⌘f",
        @"Find/Find and Replace…": @"⌥⌘f",
        @"Find/Find Next": @"⌘g",
        @"Find/Find Previous": @"⇧⌘g",
        @"Find/Use Selection for Find": @"⌘e",
        @"Navigate/Jump to Selection": @"⌥⌘l",
        @"Navigate/Jump to Definition": @"⌃⌘j",
        @"Editor/Structure/Format File": @"⌃⇧i",
        @"Editor/Authors": @"⌃⇧⌘a",
        @"Product/Run": @"⌘r",
        @"Product/Test": @"⌘u",
        @"Product/Perform Action/Run Without Building": @"⌃⌘r",
        @"Product/Perform Action/Test Selected Items": @"⌃⌥⌘u",
        @"Product/Perform Action/Test Again": @"⌃⌥⌘g",
        @"Product/Clear Test Results": @"⌃⌥⌘k",
        @"Product/Scheme/Choose Scheme": @"⌃0",
        @"Product/Scheme/Select Next Scheme": @"⌃⌘]",
        @"Product/Scheme/Select Previous Scheme": @"⌃⌘[",
        @"Product/Build": @"⌘b",
        @"Product/Clean Build Folder": @"⇧⌘k",
        @"Product/Stop": @"⌘.",
        @"Product/Scheme/Edit Scheme…": @"⌘<",
        @"Debug/Continue To Current Line": @"⌃⌘c",
        @"Debug/Step Over": @"F6",
        @"Debug/Step Into": @"F7",
        @"Debug/Step Out": @"F8",
        @"Debug/Breakpoints/Create Breakpoint at Current Line": @"⌘\\",
        @"Integrate/Commit…": @"⌥⌘c",
        @"Window/Minimize": @"⌘m",
        @"Window/Minimize All": @"⌥⌘m",
        @"Window/Welcome to UDCode": @"⇧⌘1",
    };
    [keys enumerateKeysAndObjectsUsingBlock:^(NSString *path, NSString *key, BOOL *stop) {
        NSMenuItem *item = UDItemAt(menu, [path componentsSeparatedByString:@"/"]);
        XCTAssertNotNil(item, @"%@", path);
        XCTAssertEqualObjects(UDKeyOf(item), key, @"%@", path);
    }];
}

- (void)testNoKeyIsOnTwoItems {
    NSMenu *menu = [self loadMainMenu];
    NSMutableDictionary<NSString *, NSArray *> *seen = [NSMutableDictionary dictionary];
    UDEachItem(menu, @[], ^(NSMenuItem *item, NSArray *path) {
        NSString *key = UDKeyOf(item);
        if (key.length == 0) return;
        XCTAssertNil(seen[key], @"%@ is on %@ and %@", key, seen[key], path);
        seen[key] = path;
    });
}

@end
