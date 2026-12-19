//
//  UDWelcomeWindowController.h
//  UDCode
//
//  Xcode's Welcome window: the app's icon, name and version; Create New
//  Project…, Clone Git Repository… and Open Existing Project…; the recent
//  projects; whether it shows when UDCode launches.
//

#import <Cocoa/Cocoa.h>
#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDWelcomeWindowController : NSWindowController <NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, UDSourceControlHost>

/// Whether the window shows when UDCode launches (and when the Dock's icon
/// is clicked with no window open) in place of an untitled document: the
/// user's choice, YES until they turn it off.
@property (class, nonatomic) BOOL showsAtLaunch;

@property (nonatomic, weak) IBOutlet NSTextField *versionField;
@property (nonatomic, weak) IBOutlet NSTableView *recentsTable;
@property (nonatomic, weak) IBOutlet NSTextField *noRecentsField;
@property (nonatomic, weak) IBOutlet NSButton *cloneButton;
@property (nonatomic, weak) IBOutlet NSButton *showsAtLaunchButton;

/// The recent projects listed (UDDocumentController's), as of the window's
/// last showing.
@property (nonatomic, readonly, copy) NSArray<NSURL *> *recentProjectURLs;

- (instancetype)init;

/// Clone Git Repository…: the clone the source control extensions offer a
/// window of no project (Git's), the clone then opened as a project.
- (IBAction)cloneRepository:(nullable id)sender;
/// The recent project double-clicked (or right-clicked and Open chosen), opened.
- (IBAction)openRecentProject:(nullable id)sender;
/// The recent project right-clicked, shown in Finder.
- (IBAction)showInFinder:(nullable id)sender;
/// The checkbox: the user's choice of +showsAtLaunch.
- (IBAction)showsAtLaunchChanged:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
