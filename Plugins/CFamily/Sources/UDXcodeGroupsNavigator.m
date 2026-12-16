/*---------------------------------------------------------------------------------------------
 *  UDXcodeGroupsNavigator.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeGroupsNavigator.h"
#import "UDXcodeGroups.h"
#import "UDXcodeBuildSystem.h"

@implementation UDXcodeGroupsNavigator {
    NSDate *_readDate;
    /// The files' icons by path: made once, as NSWorkspace draws a new one
    /// blank until it has it.
    NSMutableDictionary<NSString *, NSImage *> *_icons;
}

+ (nullable instancetype)navigatorOfWorkbench:(id<UDWorkbench>)workbench {
    NSURL *projectURL = workbench.project ? [UDXcodeBuildSystem projectURLOfProject:workbench.project] : nil;
    UDXcodeGroups *groups = projectURL ? [UDXcodeGroups groupsOfProjectAtURL:projectURL] : nil;
    if (!groups) return nil;
    return [[self alloc] _initWithGroups:groups workbench:workbench];
}

- (instancetype)_initWithGroups:(UDXcodeGroups *)groups workbench:(id<UDWorkbench>)workbench {
    if ((self = [super init])) {
        _groups = groups;
        _readDate = [self _projectFileDate];
        _treeView = [[UDTreeViewController alloc] initWithDataProvider:self workbench:workbench title:@"Xcode Groups"];
        if (workbench.window) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_windowDidBecomeKey:)
                                                         name:NSWindowDidBecomeKeyNotification object:workbench.window];
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (nullable NSDate *)_projectFileDate {
    NSString *file = [_groups.projectURL.path stringByAppendingPathComponent:@"project.pbxproj"];
    return [[NSFileManager defaultManager] attributesOfItemAtPath:file error:NULL].fileModificationDate;
}

- (void)_windowDidBecomeKey:(NSNotification *)note {
    [self reloadIfChanged];
}

- (BOOL)reloadIfChanged {
    NSDate *date = [self _projectFileDate];
    if (!date || [date isEqualToDate:_readDate]) return NO;
    UDXcodeGroups *groups = [UDXcodeGroups groupsOfProjectAtURL:_groups.projectURL];
    if (!groups) return NO;
    _groups = groups;
    _readDate = date;
    [_treeView refresh];
    return YES;
}

// MARK: - UDProjectNavigator

- (NSViewController *)viewController {
    return _treeView;
}

- (BOOL)revealURL:(NSURL *)url {
    id element = url.isFileURL ? [_groups elementOfPath:url.path] : nil;
    return element && [_treeView revealElement:element];
}

- (NSArray<NSURL *> *)selectedURLs {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (id element in _treeView.selectedElements) {
        NSString *path = [_groups pathOfElement:element];
        if (path) [urls addObject:[NSURL fileURLWithPath:path]];
    }
    return urls;
}

- (void)filesDidChange {
    if (![self reloadIfChanged]) [_treeView refresh];
}

- (void)sourceControlDidChange {
    [_treeView refresh];
}

// MARK: - UDTreeDataProvider

- (NSArray *)treeView:(UDTreeViewController *)treeView childrenOfElement:(nullable id)element {
    return element ? [_groups childrenOfElement:element] : @[ _groups.mainGroup ];
}

- (UDTreeItem *)treeView:(UDTreeViewController *)treeView itemForElement:(id)element {
    UDTreeItem *item = [UDTreeItem itemWithLabel:[_groups nameOfElement:element]];
    NSString *path = [_groups pathOfElement:element];
    BOOL exists = path && [[NSFileManager defaultManager] fileExistsAtPath:path];
    if (exists) item.image = [self _iconOfFile:path];
    item.toolTip = path;
    if (exists && ![_groups isGroup:element]) item.detail = [_treeView.workbench sourceControlLetterOfURL:[NSURL fileURLWithPath:path]];
    if ([_groups isGroup:element]) {
        item.collapsibleState = element == _groups.mainGroup ? UDTreeItemCollapsibleStateExpanded
                                                              : UDTreeItemCollapsibleStateCollapsed;
    } else if (exists) {
        item.resourceURL = [NSURL fileURLWithPath:path];
        item.action = @selector(openResource:);
    }
    return item;
}

- (nullable id)treeView:(UDTreeViewController *)treeView parentOfElement:(id)element {
    return [_groups parentOfElement:element];
}

- (NSImage *)_iconOfFile:(NSString *)path {
    NSImage *icon = _icons[path];
    if (icon) return icon;
    icon = [[[NSWorkspace sharedWorkspace] iconForFile:path] copy];
    icon.size = NSMakeSize(16, 16);
    if (!_icons) _icons = [NSMutableDictionary dictionary];
    if (icon) _icons[path] = icon;
    return icon;
}

@end
