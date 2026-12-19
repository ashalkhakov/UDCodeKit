//
//  AppDelegate.h
//  UDCode
//

#import <Cocoa/Cocoa.h>

@class UDWorkspace;

NS_ASSUME_NONNULL_BEGIN

@interface AppDelegate : NSObject <NSApplicationDelegate, NSMenuDelegate>

/// UDCode > Settings…: the window of what the user chooses for every project.
- (IBAction)showPreferences:(nullable id)sender;
/// UDCode > Extensions…: those built in and installed (VS Code's Extensions view).
- (IBAction)showExtensions:(nullable id)sender;
/// Window › Welcome to UDCode (⇧⌘1): Xcode's Welcome window, also shown
/// at launch in place of an untitled document unless the user turned it off.
- (IBAction)showWelcomeWindow:(nullable id)sender;
/// File › New › Project… (⇧⌘N): Xcode's chooser of the file/newProject
/// menu's entries (UDCommands.h), the one chosen run for the main project
/// window (or none).
- (IBAction)newProject:(nullable id)sender;
/// File › New › File from Template… (⌘N) with no project window: the
/// file/newFile menu's entries, as VS Code's New File…, the one chosen run
/// in a new empty window, as VS Code's is.
- (IBAction)newFileFromTemplate:(nullable id)sender;
/// The project window of the folder at @a url (opened, or the one it has).
- (nullable UDWorkspace *)openFolderAtURL:(NSURL *)url;

@end

NS_ASSUME_NONNULL_END
