/*---------------------------------------------------------------------------------------------
 *  UDTemplate.m
 *--------------------------------------------------------------------------------------------*/

#import "UDTemplate.h"
#import "UDExtension.h"

/// An empty folder (a project) or an empty file, where the save panel says.
@interface UDEmptyTemplate : UDTemplate
@property (nonatomic) BOOL folder;
@end

@implementation UDTemplate

- (instancetype)initWithName:(NSString *)name section:(NSString *)section summary:(NSString *)summary {
    if (!(self = [super init])) return nil;
    _name = [name copy];
    _section = [section copy];
    _summary = [summary copy];
    return self;
}

- (nullable NSURL *)makeInFolderURL:(nullable NSURL *)folder {
    return nil;
}

+ (NSArray<UDTemplate *> *)projectTemplatesOfExtensions:(NSArray<id<UDExtension>> *)extensions {
    NSMutableArray<UDTemplate *> *templates = [NSMutableArray array];
    for (id<UDExtension> extension in extensions)
        if ([extension respondsToSelector:@selector(projectTemplates)]) [templates addObjectsFromArray:[extension projectTemplates]];
    [templates addObject:[self emptyProjectTemplate]];
    return templates;
}

+ (NSArray<UDTemplate *> *)fileTemplatesOfExtensions:(NSArray<id<UDExtension>> *)extensions
                                           workbench:(nullable id<UDWorkbench>)workbench {
    NSMutableArray<UDTemplate *> *templates = [NSMutableArray array];
    for (id<UDExtension> extension in workbench ? extensions : @[])
        if ([extension respondsToSelector:@selector(fileTemplatesForWorkbench:)])
            [templates addObjectsFromArray:[extension fileTemplatesForWorkbench:(id<UDWorkbench>)workbench]];
    [templates addObject:[self emptyFileTemplate]];
    return templates;
}

+ (NSString *)otherSection {
    return @"Other";
}

+ (UDTemplate *)emptyProjectTemplate {
    UDEmptyTemplate *template = [[UDEmptyTemplate alloc] initWithName:@"Empty" section:self.otherSection
                                                              summary:@"An empty folder, opened as a project."];
    template.folder = YES;
    return template;
}

+ (UDTemplate *)emptyFileTemplate {
    return [[UDEmptyTemplate alloc] initWithName:@"Empty File" section:self.otherSection summary:@"An empty file."];
}

@end

@implementation UDEmptyTemplate

- (nullable NSURL *)makeInFolderURL:(nullable NSURL *)folder {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.title = self.folder ? @"New Project" : @"New File";
    panel.prompt = @"Create";
    panel.nameFieldStringValue = @"Untitled";
    panel.canCreateDirectories = YES;
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSURL *place = folder ?: (documents ? [NSURL fileURLWithPath:documents isDirectory:YES] : nil);
    if (place) panel.directoryURL = place;
    if ([panel runModal] != NSModalResponseOK || !panel.URL) return nil;
    NSURL *url = panel.URL;
    NSError *error = nil;
    BOOL made = self.folder
        ? [[NSFileManager defaultManager] createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:&error]
        : [[NSData data] writeToURL:url options:NSDataWritingAtomic error:&error];
    if (!made) {
        [NSApp presentError:error];
        return nil;
    }
    return url;
}

@end
