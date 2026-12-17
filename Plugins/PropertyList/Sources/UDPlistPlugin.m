/*---------------------------------------------------------------------------------------------
 *  UDPlistPlugin.m
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistPlugin.h"
#import "UDPlistBinaryDocument.h"
#import "UDPlistEditorViewController.h"
#import "UDPlistTextDocument.h"
#import <UDCodeKit/UDCodeKit.h>

@implementation UDPlistPlugin

- (void)extensionDidLoad:(NSBundle *)bundle {
}

- (void)extensionWillUnload:(NSBundle *)bundle {
}

- (nullable const void *)languageFuncForIdentifier:(NSString *)identifier {
    return NULL;
}

- (id<UDCustomDocument>)workbench:(id<UDWorkbench>)workbench openCustomDocumentAtURL:(NSURL *)url
               fileSystemProvider:(id<UDFileSystemProvider>)provider error:(NSError *__autoreleasing *)outError {
    if (provider || ![UDPlistBinaryDocument isBinaryPropertyListAtURL:url]) return nil;
    return [[UDPlistBinaryDocument alloc] initWithURL:url error:outError];
}

- (NSViewController *)workbench:(id<UDWorkbench>)workbench editorForDocument:(UDCodeDocument *)document {
    if ([document.customDocument isKindOfClass:[UDPlistBinaryDocument class]])
        return [[UDPlistEditorViewController alloc] initWithSource:(UDPlistBinaryDocument *)document.customDocument];
    if (document.customDocument || ![UDPlistTextDocument editsDocument:document]) return nil;
    return [[UDPlistEditorViewController alloc] initWithSource:[[UDPlistTextDocument alloc] initWithDocument:document]];
}

@end
