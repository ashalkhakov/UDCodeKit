//
//  UDWelcomeWindowController.m
//  UDCode
//

#import "UDWelcomeWindowController.h"
#import "UDDocumentController.h"
#import <objc/runtime.h>

static NSString *const UDWelcomeShowsAtLaunchKey = @"UDWelcomeWindowShowsAtLaunch";

@implementation UDWelcomeWindowController {
    NSArray<NSURL *> *_recentProjectURLs;
}

+ (BOOL)showsAtLaunch {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:UDWelcomeShowsAtLaunchKey];
    return value ? [value boolValue] : YES;
}

+ (void)setShowsAtLaunch:(BOOL)shows {
    [[NSUserDefaults standardUserDefaults] setBool:shows forKey:UDWelcomeShowsAtLaunchKey];
}

- (instancetype)init {
    return [super initWithWindowNibName:@"UDWelcomeWindow" owner:self];
}

- (void)windowDidLoad {
    [super windowDidLoad];
    NSDictionary *info = [NSBundle mainBundle].infoDictionary;
    NSString *version = info[@"CFBundleShortVersionString"] ?: info[@"ApplicationRelease"];
    self.versionField.stringValue = version.length ? [NSString stringWithFormat:@"Version %@", version] : @"";
    self.recentsTable.target = self;
    self.recentsTable.doubleAction = @selector(openRecentProject:);
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_documentWasAdded:)
                                                 name:UDDocumentControllerDidAddDocumentNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)showWindow:(nullable id)sender {
    [self window];
    [self _reload];
    if (!self.window.isVisible) [self.window center];
    [super showWindow:sender];
}

- (NSArray<NSURL *> *)recentProjectURLs {
    return _recentProjectURLs ?: @[];
}

- (void)_reload {
    _recentProjectURLs = [UDDocumentController sharedController].recentProjectURLs;
    [self.recentsTable reloadData];
    self.noRecentsField.hidden = _recentProjectURLs.count > 0;
    self.cloneButton.enabled = [self _cloneItems].count > 0;
    self.showsAtLaunchButton.state = [[self class] showsAtLaunch] ? NSControlStateValueOn : NSControlStateValueOff;
}

/// A project or a file opened or made, from here or anywhere: the Welcome
/// window's work done, as in Xcode.
- (void)_documentWasAdded:(NSNotification *)note {
    [self close];
}

/// A project opened from here (or come to the front, open already).
- (void)_openProjectAtURL:(NSURL *)url {
    [[UDDocumentController sharedController] openDocumentWithContentsOfURL:url display:YES
                                                         completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        if (document) [self close];
        else if (error) [NSApp presentError:error];
    }];
}

// MARK: - Actions

/// What the source control extensions offer a window of no project.
- (NSArray<NSMenuItem *> *)_cloneItems {
    NSMutableArray<NSMenuItem *> *items = [NSMutableArray array];
    for (id<UDExtension> extension in [[UDLanguageModeRegistry sharedRegistry] extensionsActiveInFolder:nil]) {
        if (![extension respondsToSelector:@selector(sourceControlMenuItemsForHost:folder:)]) continue;
        [items addObjectsFromArray:[extension sourceControlMenuItemsForHost:self folder:nil]];
    }
    return items;
}

- (IBAction)cloneRepository:(nullable id)sender {
    NSArray<NSMenuItem *> *items = [self _cloneItems];
    if (items.count == 1) {
        [NSApp sendAction:items[0].action to:items[0].target from:items[0]];
    } else if (items.count > 1) {
        NSMenu *menu = [[NSMenu alloc] init];
        for (NSMenuItem *item in items) [menu addItem:item];
        [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(self.cloneButton.bounds)) inView:self.cloneButton];
    }
}

/// The row a context menu or a double click is about, else the selected one.
- (nullable NSURL *)_chosenProjectURL {
    NSInteger row = self.recentsTable.clickedRow >= 0 ? self.recentsTable.clickedRow : self.recentsTable.selectedRow;
    return row >= 0 && row < (NSInteger)_recentProjectURLs.count ? _recentProjectURLs[row] : nil;
}

- (IBAction)openRecentProject:(nullable id)sender {
    NSURL *url = [self _chosenProjectURL];
    if (url) [self _openProjectAtURL:url];
}

- (IBAction)showInFinder:(nullable id)sender {
    NSURL *url = [self _chosenProjectURL];
    if (url) [[NSWorkspace sharedWorkspace] selectFile:url.path inFileViewerRootedAtPath:@""];
}

- (IBAction)showsAtLaunchChanged:(nullable id)sender {
    [[self class] setShowsAtLaunch:self.showsAtLaunchButton.state == NSControlStateValueOn];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (sel_isEqual(item.action, @selector(openRecentProject:)) || sel_isEqual(item.action, @selector(showInFinder:)))
        return [self _chosenProjectURL] != nil;
    return YES;
}

// MARK: - The recent projects

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)_recentProjectURLs.count;
}

- (nullable id)tableView:(NSTableView *)tableView objectValueForTableColumn:(nullable NSTableColumn *)column row:(NSInteger)row {
    NSURL *url = _recentProjectURLs[row];
    if ([column.identifier isEqualToString:@"icon"]) {
        NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:url.path];
        icon.size = NSMakeSize(32, 32);
        return icon;
    }
    NSString *name = [url.pathExtension isEqualToString:@"udworkspace"] ? url.lastPathComponent.stringByDeletingPathExtension : url.lastPathComponent;
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineBreakMode = NSLineBreakByTruncatingMiddle;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:name attributes:@{
        NSFontAttributeName: [NSFont boldSystemFontOfSize:[NSFont systemFontSize]],
        NSParagraphStyleAttributeName: style }];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:url.path.stringByDeletingLastPathComponent.stringByAbbreviatingWithTildeInPath] attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: style }]];
    return text;
}

// MARK: - UDSourceControlHost (the clone's)

- (void)sourceControl:(nullable id<UDSourceControl>)sourceControl didFail:(UDSourceControlResult *)result {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"The operation didn't succeed.";
    alert.informativeText = result.message ?: @"";
    [alert beginSheetModalForWindow:self.window modalDelegate:nil didEndSelector:NULL contextInfo:NULL];
}

- (NSArray<NSString *> *)selectedPathsForSourceControl:(id<UDSourceControl>)sourceControl {
    return @[];
}

- (void)sourceControl:(id<UDSourceControl>)sourceControl showHistoryOfRef:(NSString *)ref title:(NSString *)title {
}

- (void)sourceControl:(nullable id<UDSourceControl>)sourceControl openFolder:(NSURL *)folder {
    [self _openProjectAtURL:folder];
}

- (void)reloadSourceControl {
}

@end
