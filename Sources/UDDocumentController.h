/*---------------------------------------------------------------------------------------------
 *  UDDocumentController.h
 *
 *  UDCode's documents, and what a URL opens as: a folder as a project (its
 *  window), a file package as the file it stands for, any other file as a
 *  document. File › Open… chooses folders as well as files, as Xcode's
 *  does, and a folder opened from it, Open Recent or the Finder is noted
 *  among the recent documents as a file is.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>

@class UDWorkspace;
@protocol UDWorkbench;

NS_ASSUME_NONNULL_BEGIN

/// Posted (object: the controller) when a document, a project's window or a
/// file's, is added: opened or made.
extern NSNotificationName const UDDocumentControllerDidAddDocumentNotification;

@interface UDDocumentController : NSDocumentController

/// The shared controller, made by the app as it starts.
+ (UDDocumentController *)sharedController;

/// The project window of the folder at @a url: the one it has, else a new one.
- (UDWorkspace *)openFolderAtURL:(NSURL *)url;

/// VS Code's empty window: a window of no project and no tab, shown.
- (id<UDWorkbench>)openEmptyWindow;

/// The open project window of the folder at @a url, nil when there is none.
- (nullable UDWorkspace *)workspaceOfFolderURL:(NSURL *)url;

/// The recent documents that are projects, as the Welcome window lists
/// them: folders, and workspace files (.udworkspace), those still there;
/// the latest first.
@property (nonatomic, readonly, copy) NSArray<NSURL *> *recentProjectURLs;

/// The file a document opens for @a url: the file itself, the file a package
/// stands for; nil for a folder, which opens as a project.
- (nullable NSURL *)documentURLForURL:(NSURL *)url;

@end

NS_ASSUME_NONNULL_END
