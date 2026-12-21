/*---------------------------------------------------------------------------------------------
 *  UDDocumentController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDDocumentController.h"
#import "UDDocument.h"
#import <UDCodeKit/UDCodeKit.h>
#import <UDCodeKit/UDPaths.h>

NSNotificationName const UDDocumentControllerDidAddDocumentNotification = @"UDDocumentControllerDidAddDocumentNotification";

@implementation UDDocumentController

+ (UDDocumentController *)sharedController {
    id shared = [self sharedDocumentController];
    NSAssert([shared isKindOfClass:[UDDocumentController class]], @"the app's document controller is %@", [shared class]);
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    [self _registerCommands];
    return self;
}

/// VS Code's commands UDCode has (vscode.open, vscode.openFolder, New
/// File… and its Text File) and its own Empty project, with their entries
/// in File › New's menus.
- (void)_registerCommands {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    __weak UDDocumentController *weakSelf = self;
    [commands registerCommand:@"vscode.open" handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        NSURL *url = [arguments.firstObject isKindOfClass:[NSURL class]] ? arguments.firstObject : nil;
        if (!url) return nil;
        // a file package: the file it stands for; a folder: a project
        NSURL *file = url.isFileURL ? [weakSelf documentURLForURL:url] : url;
        if (file && workbench) [workbench showURL:file];
        else [weakSelf _openURL:url];
        return nil;
    }];
    [commands registerCommand:@"vscode.openFolder" handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        NSURL *url = [arguments.firstObject isKindOfClass:[NSURL class]] ? arguments.firstObject : nil;
        if (url) [weakSelf _openURL:url];
        return nil;
    }];
    // New File…: the template chooser, the entry of the command given (back
    // from its options, Xcode's Previous) selected; with no window, the one
    // chosen runs in an empty one
    [commands registerCommand:UDCommandShowNewFileEntries handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        NSString *selecting = [arguments.firstObject isKindOfClass:[NSString class]] ? arguments.firstObject : nil;
        UDMenuEntry *chosen = [UDTemplateChooserController chooseEntryOfMenu:UDMenuNewFile prompt:@"Choose a template for your new file:"
                                                                   selecting:selecting];
        if (!chosen) return nil;
        id<UDWorkbench> target = workbench ?: [weakSelf openEmptyWindow];
        return [[UDCommandRegistry sharedRegistry] executeCommand:chosen.command workbench:target arguments:@[]];
    }];
    [commands registerCommand:@"workbench.action.files.newUntitledFile" handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        if (workbench) [workbench openUntitledDocumentWithText:@"" languageMode:@"plaintext"];
        else [weakSelf newDocument:nil];
        return nil;
    }];
    [commands registerCommand:@"udcode.newEmptyProject" handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        NSURL *folder = [weakSelf _makeEmptyProjectBeside:workbench.project.folderURL];
        if (folder) [[UDCommandRegistry sharedRegistry] executeCommand:@"vscode.openFolder" workbench:workbench arguments:@[ folder ]];
        return folder;
    }];
    [commands appendMenuItemToMenu:UDMenuNewFile command:@"workbench.action.files.newUntitledFile" title:@"Text File" group:@"file" order:1];
    [commands appendMenuItemToMenu:UDMenuNewProject command:@"udcode.newEmptyProject" title:@"Empty" group:@"project" order:1];
}

- (void)_openURL:(NSURL *)url {
    [self openDocumentWithContentsOfURL:url display:YES completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        if (!document && error) [NSApp presentError:error];
    }];
}

/// An empty folder where the save panel says (beside @a project, else in
/// the user's documents).
- (nullable NSURL *)_makeEmptyProjectBeside:(nullable NSURL *)project {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.title = @"New Project";
    panel.prompt = @"Create";
    panel.nameFieldStringValue = @"Untitled";
    panel.canCreateDirectories = YES;
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSURL *place = project.URLByDeletingLastPathComponent ?: (documents ? [NSURL fileURLWithPath:documents isDirectory:YES] : nil);
    if (place) panel.directoryURL = place;
    if ([panel runModal] != NSModalResponseOK || !panel.URL) return nil;
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtURL:panel.URL withIntermediateDirectories:YES attributes:nil error:&error]) {
        [NSApp presentError:error];
        return nil;
    }
    return panel.URL;
}

- (void)addDocument:(NSDocument *)document {
    [super addDocument:document];
    [[NSNotificationCenter defaultCenter] postNotificationName:UDDocumentControllerDidAddDocumentNotification object:self];
}

- (NSArray<NSURL *> *)recentProjectURLs {
    NSMutableArray<NSURL *> *projects = [NSMutableArray array];
    for (NSURL *url in self.recentDocumentURLs) {
        BOOL folder = NO;
        if (!url.isFileURL || ![[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&folder]) continue;
        if ((folder && ![self documentURLForURL:url]) || [url.pathExtension isEqualToString:@"udworkspace"]) [projects addObject:url];
    }
    return projects;
}

- (nullable NSURL *)documentURLForURL:(NSURL *)url {
    BOOL folder = NO;
    if (!url.isFileURL || ![[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&folder] || !folder) return url;
    return [[UDLanguageModeRegistry sharedRegistry] mainFileOfPackageAtURL:url];
}

- (NSInteger)runModalOpenPanel:(NSOpenPanel *)openPanel forTypes:(nullable NSArray<NSString *> *)types {
    openPanel.canChooseDirectories = YES;
    return [super runModalOpenPanel:openPanel forTypes:types];
}

- (void)openDocumentWithContentsOfURL:(NSURL *)url display:(BOOL)displayDocument
                    completionHandler:(void (^)(NSDocument *_Nullable, BOOL, NSError *_Nullable))completionHandler {
    NSURL *file = [self documentURLForURL:url];
    if (!file) {
        BOOL open = [self workspaceOfFolderURL:url] != nil;
        UDWorkspace *workspace = [self openFolderAtURL:url];
        [self noteNewRecentDocumentURL:workspace.project.folderURL];
        completionHandler(workspace, open, nil);
        return;
    }
    [super openDocumentWithContentsOfURL:file display:displayDocument completionHandler:completionHandler];
}

- (nullable UDWorkspace *)workspaceOfFolderURL:(NSURL *)url {
    NSString *path = UDRealPath(url.URLByStandardizingPath.path);
    for (NSDocument *document in self.documents) {
        if ([document isKindOfClass:[UDWorkspace class]] &&
            [((UDWorkspace *)document).project.folderURL.path isEqualToString:path]) {
            return (UDWorkspace *)document;
        }
    }
    return nil;
}

- (id<UDWorkbench>)openEmptyWindow {
    UDWorkspace *workspace = [[UDWorkspace alloc] init];
    workspace.empty = YES;
    [self addDocument:workspace];
    [workspace makeWindowControllers];
    [workspace showWindows];
    return (id<UDWorkbench>)workspace.windowControllers.firstObject;
}

- (UDWorkspace *)openFolderAtURL:(NSURL *)url {
    UDWorkspace *workspace = [self workspaceOfFolderURL:url];
    if (workspace) {
        [workspace showWindows];
        return workspace;
    }
    // no type: a project is a folder, not a file of any of the app's types
    workspace = [[UDWorkspace alloc] init];
    workspace.project = [[UDProject alloc] initWithFolderURL:url];
    [self addDocument:workspace];
    [workspace makeWindowControllers];
    [workspace showWindows];
    return workspace;
}

@end
