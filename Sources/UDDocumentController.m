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
