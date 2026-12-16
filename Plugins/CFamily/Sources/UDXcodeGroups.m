/*---------------------------------------------------------------------------------------------
 *  UDXcodeGroups.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeGroups.h"
#import <XCode/PBXCoder.h>
#import <XCode/PBXContainer.h>
#import <XCode/PBXProject.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXVariantGroup.h>
#import <XCode/XCVersionGroup.h>
#import <XCode/PBXFileSystemSynchronizedRootGroup.h>
#import <XCode/PBXFileReference.h>

@implementation UDXcodeGroups {
    PBXContainer *_container;
    PBXProject *_project;
    NSMapTable *_parents;
}

+ (nullable instancetype)groupsOfProjectAtURL:(NSURL *)projectURL {
    PBXCoder *coder = [[PBXCoder alloc] initForReadingProjectFile:projectURL.path];
    if (![coder.dictionary isKindOfClass:[NSDictionary class]]) return nil;
    PBXContainer *container = [coder unarchive];
    PBXProject *project = [container rootObject];
    if (![project isKindOfClass:[PBXProject class]] || !project.mainGroup) return nil;
    return [[self alloc] _initWithProjectURL:projectURL container:container project:project];
}

- (instancetype)_initWithProjectURL:(NSURL *)projectURL container:(PBXContainer *)container project:(PBXProject *)project {
    if ((self = [super init])) {
        _projectURL = [projectURL copy];
        _container = container;
        _project = project;
        _parents = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory
                                         valueOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory];
    }
    return self;
}

- (NSString *)name {
    return _projectURL.lastPathComponent.stringByDeletingPathExtension;
}

- (id)mainGroup {
    return _project.mainGroup;
}

/// The folder the project's paths start from: the .xcodeproj's, with the
/// project's own directory (projectDirPath) when it names one.
- (NSString *)_projectFolder {
    NSString *folder = _projectURL.path.stringByDeletingLastPathComponent;
    NSString *own = _project.projectDirPath;
    if (own.length == 0) return folder;
    return own.isAbsolutePath ? own : [folder stringByAppendingPathComponent:own];
}

- (BOOL)_isFolderEntry:(id)element {
    return [element isKindOfClass:[NSURL class]];
}

- (BOOL)isGroup:(id)element {
    if ([self _isFolderEntry:element]) {
        NSNumber *directory = nil;
        [(NSURL *)element getResourceValue:&directory forKey:NSURLIsDirectoryKey error:NULL];
        return directory.boolValue && ![self _isFileWrapper:((NSURL *)element).pathExtension];
    }
    if ([element isKindOfClass:[XCVersionGroup class]]) return NO;
    if ([self _isFolderReference:element]) return YES;
    return [element isKindOfClass:[PBXGroup class]] || [element isKindOfClass:[PBXVariantGroup class]];
}

/// A folder the project names as a whole (Xcode's blue folder): its files
/// are the disk's.
- (BOOL)_isFolderReference:(id)element {
    if (![element isKindOfClass:[PBXFileReference class]]) return NO;
    NSString *type = [element explicitFileType] ?: [element lastKnownFileType];
    return [type isEqualToString:@"folder"];
}

/// A folder Xcode shows as one file: a data model, an asset catalog, a
/// bundle, an app.
- (BOOL)_isFileWrapper:(NSString *)extension {
    static NSSet *wrappers;
    if (!wrappers) wrappers = [NSSet setWithObjects:@"xcassets", @"xcdatamodeld", @"xcdatamodel", @"bundle", @"app",
                               @"framework", @"xcframework", @"xctest", @"docc", @"playground", nil];
    return [wrappers containsObject:extension.lowercaseString];
}

- (NSArray *)childrenOfElement:(id)element {
    if (![self isGroup:element]) return @[];
    NSArray *children;
    if ([self _isFolderEntry:element] || [self _isFolderReference:element]
        || [element isKindOfClass:[PBXFileSystemSynchronizedRootGroup class]]) {
        children = [self _filesInFolder:[self pathOfElement:element]];
    } else {
        children = [element children] ?: @[];
    }
    for (id child in children) [_parents setObject:element forKey:child];
    return children;
}

/// A folder's visible files and folders, by name, as file URLs.
- (NSArray<NSURL *> *)_filesInFolder:(nullable NSString *)folder {
    if (!folder) return @[];
    NSArray<NSURL *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:[NSURL fileURLWithPath:folder]
                                                            includingPropertiesForKeys:@[ NSURLIsDirectoryKey ]
                                                                               options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                                 error:NULL];
    NSSortDescriptor *byName = [NSSortDescriptor sortDescriptorWithKey:@"lastPathComponent" ascending:YES
                                                              selector:@selector(localizedStandardCompare:)];
    return [files ?: @[] sortedArrayUsingDescriptors:@[ byName ]];
}

- (nullable id)parentOfElement:(id)element {
    return [_parents objectForKey:element];
}

- (NSString *)nameOfElement:(id)element {
    if ([self _isFolderEntry:element]) return ((NSURL *)element).lastPathComponent;
    if (element == self.mainGroup) return self.name;
    NSString *name = [element respondsToSelector:@selector(name)] ? [element name] : nil;
    if (name.length) return name;
    NSString *path = [element respondsToSelector:@selector(path)] ? [element path] : nil;
    return path.lastPathComponent ?: @"";
}

- (nullable NSString *)pathOfElement:(id)element {
    if ([self _isFolderEntry:element]) return ((NSURL *)element).path;
    return [self _resolvedPathOfElement:element];
}

- (nullable id)elementOfPath:(NSString *)path {
    return [self _elementOfPath:path.stringByResolvingSymlinksInPath in:self.mainGroup];
}

/// Under @a element, depth first; a folder of the disk's only gone into
/// when @a path is in it.
- (nullable id)_elementOfPath:(NSString *)path in:(id)element {
    NSString *own = [self pathOfElement:element].stringByResolvingSymlinksInPath;
    if ([own isEqualToString:path]) return element;
    if (![self isGroup:element]) return nil;
    BOOL disk = [self _isFolderEntry:element] || [self _isFolderReference:element]
                || [element isKindOfClass:[PBXFileSystemSynchronizedRootGroup class]];
    if (disk && ![path hasPrefix:[own stringByAppendingString:@"/"]]) return nil;
    for (id child in [self childrenOfElement:element]) {
        id found = [self _elementOfPath:path in:child];
        if (found) return found;
    }
    return nil;
}

/// Its path from the folder its source tree names: its group's (<group>),
/// the project's (SOURCE_ROOT), the disk's root (<absolute>); none for the
/// build's and the SDK's.
- (nullable NSString *)_resolvedPathOfElement:(id)element {
    NSString *tree = [element respondsToSelector:@selector(sourceTree)] ? [element sourceTree] : nil;
    NSString *own = [element respondsToSelector:@selector(path)] ? [element path] : nil;
    NSString *base;
    if (element == self.mainGroup) {
        base = [self _projectFolder];
    } else if (tree.length == 0 || [tree isEqualToString:@"<group>"]) {
        id parent = [self parentOfElement:element];
        base = parent ? [self pathOfElement:parent] : [self _projectFolder];
    } else if ([tree isEqualToString:@"SOURCE_ROOT"]) {
        base = [self _projectFolder];
    } else if ([tree isEqualToString:@"<absolute>"]) {
        base = @"/";
    } else {
        return nil;
    }
    if (!base) return nil;
    if (own.length == 0) return [self isGroup:element] ? base : nil;
    return [NSURL fileURLWithPath:[base stringByAppendingPathComponent:own]].standardizedURL.path;
}

@end
