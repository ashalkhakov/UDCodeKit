/*---------------------------------------------------------------------------------------------
 *  AppDelegate.m — Application-level delegate.
 *
 *  Per-document setup (text storage, editor accessories, LSP coordinator) lives
 *  in UDDocument.  AppDelegate is now application-level only.
 *--------------------------------------------------------------------------------------------*/

#import "AppDelegate.h"
#import "UDAskpass.h"
#import "UDUpdater.h"
#import "UDDocument.h"
#import "UDDocumentWindowController.h"
#import "UDDocumentController.h"
#import "UDWelcomeWindowController.h"
#import <UDCodeKit/UDCodeKit.h>

@interface AppDelegate () <UDFileWatcherDelegate>
@property (nonatomic, strong) UDUpdater *updater;
/// The user's settings.json's folder, watched for its files.associations.
@property (nonatomic, strong, nullable) UDFileWatcher *userSettingsWatcher;
@property (nonatomic, strong, nullable) UDPreferencesController *preferences;
@property (nonatomic, strong, nullable) UDExtensionsWindowController *extensionsWindow;
@property (nonatomic, strong, nullable) UDWelcomeWindowController *welcome;
@end

@implementation AppDelegate

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    // the app's document controller, before AppKit makes its own
    [UDDocumentController sharedDocumentController];
    // git's credential prompts: asked by UDCode itself (VS Code's askpass)
    NSString *executable = [[NSBundle mainBundle] executablePath];
    if (executable) UDSourceControlSetCredentialEnvironment(UDAskpassEnvironment(executable));

    // Updates, set up before the app finishes launching (as Sparkle asks),
    // and not started under XCTest, which reaches no network. Where there is
    // no updater, Check for Updates… checks the extensions alone.
    BOOL testing = [[NSProcessInfo processInfo] environment][@"XCTestConfigurationFilePath"] != nil;
    self.updater = [[UDUpdater alloc] initStarting:!testing];
    // the extensions' own (their feeds), once a day
    if (!testing) [[UDExtensionUpdates sharedUpdates] checkAtStart];
    // the user's files.associations, before a file opens (not a test's:
    // those are the user's, not the test's)
    if (!testing) [self _watchUserSettings];
#if defined(__APPLE__)
    // Finder's, the Dock's and open's files: AppKit gives one of the app's
    // document types to NSDocumentController, never to the delegate
    [[NSAppleEventManager sharedAppleEventManager] setEventHandler:self andSelector:@selector(_openDocuments:withReplyEvent:)
                                                     forEventClass:kCoreEventClass andEventID:kAEOpenDocuments];
#endif
}

#if defined(__APPLE__)
/// The files and folders an Open Documents event names, opened as anything
/// from outside is.
- (void)_openDocuments:(NSAppleEventDescriptor *)event withReplyEvent:(NSAppleEventDescriptor *)reply {
    NSAppleEventDescriptor *list = [event paramDescriptorForKeyword:keyDirectObject];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSInteger i = 1; i <= list.numberOfItems; i++) {
        NSURL *url = [list descriptorAtIndex:i].fileURLValue;
        if (url) [urls addObject:url];
    }
    [self application:NSApp openURLs:urls];
}
#endif

/// The user's settings.json (VS Code's User folder's, UDCode's own) read
/// for its files.associations, and again whenever its folder changes.
- (void)_watchUserSettings {
    NSURL *folder = [UDSettingsFile userSettings].URL.URLByDeletingLastPathComponent;
    [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    self.userSettingsWatcher = [[UDFileWatcher alloc] initWithFolderURL:folder ignoredNames:nil];
    self.userSettingsWatcher.delegate = self;
    [self _readUserSettings];
}

- (void)_readUserSettings {
    [[UDLanguageModeRegistry sharedRegistry] setFileAssociations:[UDSettingsFile userSettings].fileAssociations ofFolderURL:nil];
}

- (void)fileWatcher:(UDFileWatcher *)watcher didSeeChangesAtPaths:(NSSet<NSString *> *)paths {
    [self _readUserSettings];
}

- (IBAction)showPreferences:(id)sender {
    if (!self.preferences) self.preferences = [[UDPreferencesController alloc] init];
    [self.preferences showWindow:sender];
}

- (IBAction)showExtensions:(id)sender {
    if (!self.extensionsWindow) self.extensionsWindow = [[UDExtensionsWindowController alloc] init];
    [self.extensionsWindow showWindow:sender];
}

- (IBAction)showWelcomeWindow:(id)sender {
    if (!self.welcome) self.welcome = [[UDWelcomeWindowController alloc] init];
    [self.welcome showWindow:sender];
}

- (IBAction)newProject:(id)sender {
    NSArray<UDTemplate *> *templates = [UDTemplate projectTemplatesOfExtensions:[UDLanguageModeRegistry sharedRegistry].extensions];
    UDTemplateChooserController *chooser = [[UDTemplateChooserController alloc] initWithTemplates:templates
                                                                                           prompt:@"Choose a template for your new project:"];
    id main = NSApp.mainWindow.windowController;
    NSURL *project = [main isKindOfClass:[UDDocumentWindowController class]] ? [(UDDocumentWindowController *)main project].folderURL : nil;
    [self _open:[[chooser runModal] makeInFolderURL:project.URLByDeletingLastPathComponent]];
}

- (IBAction)newFileFromTemplate:(id)sender {
    UDTemplateChooserController *chooser = [[UDTemplateChooserController alloc] initWithTemplates:[UDTemplate fileTemplatesOfExtensions:@[] workbench:nil]
                                                                                           prompt:@"Choose a template for your new file:"];
    [self _open:[[chooser runModal] makeInFolderURL:nil]];
}

/// What a template made: a folder as a project, a file as a document.
- (void)_open:(nullable NSURL *)made {
    if (!made) return;
    [[UDDocumentController sharedController] openDocumentWithContentsOfURL:made display:YES
                                                         completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        if (!document && error) [NSApp presentError:error];
    }];
}

/// The project window of the folder at @a url (opened, or the one it has).
- (nullable UDWorkspace *)openFolderAtURL:(NSURL *)url {
    return [[UDDocumentController sharedController] openFolderAtURL:url];
}

/// What the system asks the app to open (Finder, the Dock, `open -a`, the
/// command line): a folder as a project, as File › Open… does; a file
/// package as the file it stands for; any other file in a tab of the window
/// VS Code would open it in, else as a document of its own.
- (void)application:(NSApplication *)application openURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) [self _openURLFromOutside:url];
}

- (BOOL)application:(NSApplication *)application openFile:(NSString *)filename {
    return [self _openURLFromOutside:[NSURL fileURLWithPath:filename]];
}

- (BOOL)_openURLFromOutside:(NSURL *)url {
    UDDocumentController *documents = [UDDocumentController sharedController];
    NSURL *file = [documents documentURLForURL:url];
    UDDocumentWindowController *window = file.isFileURL ? [UDDocumentWindowController windowControllerForFileURL:file] : nil;
    if (window) {
        [window openURLInNewTab:file];
        [window showWindow:self];
        return YES;
    }
    [documents openDocumentWithContentsOfURL:url display:YES
                           completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        if (!document && error) [NSApp presentError:error];
    }];
    return YES;
}

/// Product > Scheme > Launch Configuration and Product > Perform Action > Run Task: the key project window's
/// launch.json configurations and tasks.json tasks, as they are when the menu opens.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    BOOL configurations = [menu.title isEqualToString:@"Launch Configuration"];
    if (!configurations && ![menu.title isEqualToString:@"Run Task"]) return;
    // GNUstep updates a menu as its items change, which asks again: once is enough
    static BOOL updating = NO;
    if (updating) return;
    updating = YES;
    [menu removeAllItems];
    // the key window's project, else the main window's, else the frontmost one's
    UDTasks *tasks = nil;
    NSMutableArray<NSWindow *> *windows = [NSMutableArray array];
    if ([NSApp keyWindow]) [windows addObject:[NSApp keyWindow]];
    if ([NSApp mainWindow]) [windows addObject:[NSApp mainWindow]];
    [windows addObjectsFromArray:[NSApp orderedWindows]];
    for (NSWindow *window in windows) {
        id controller = window.windowController;
        tasks = [controller respondsToSelector:@selector(tasks)] ? [controller tasks] : nil;
        if (tasks) break;
    }
    NSArray *names = configurations ? [tasks.configurations valueForKey:@"name"] : [tasks.tasks valueForKey:@"label"];
    for (NSString *name in names) {
        NSMenuItem *item = [menu addItemWithTitle:name
                                           action:configurations ? @selector(selectLaunchConfiguration:) : @selector(runTask:)
                                    keyEquivalent:@""];
        item.representedObject = name;
    }
    if (!names.count) {
        // no action: disabled
        [menu addItemWithTitle:configurations ? @"No launch.json" : @"No tasks.json" action:NULL keyEquivalent:@""];
    }
    updating = NO;
}

/// UDCode's updater's check (where it has one), and its extensions' feeds
/// read: what they had said, installed or not.
- (IBAction)checkForUpdates:(id)sender {
    if (self.updater.available && self.updater.canCheckForUpdates) [self.updater checkForUpdates:sender];
    UDExtensionUpdates *updates = [UDExtensionUpdates sharedUpdates];
    [updates checkNowCompletion:^(NSArray<UDExtensionUpdate *> *found) {
        if (!found.count) {
            // with an updater of its own, that says whether UDCode is up to date
            if (self.updater.available) return;
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"Your extensions are up to date.";
            [alert runModal];
            return;
        }
        NSMutableArray *lines = [NSMutableArray array];
        for (UDExtensionUpdate *update in found) {
            [lines addObject:[NSString stringWithFormat:@"%@ %@ (you have %@)", update.displayName, update.version, update.installedVersion]];
        }
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = found.count == 1 ? @"An extension has an update." : @"Extensions have updates.";
        alert.informativeText = [[lines componentsJoinedByString:@"\n"] stringByAppendingString:updates.automaticallyUpdates
            ? @"\n\nIt is being installed, and is used when UDCode starts again."
            : @"\n\nUDCode > Extensions… installs it."];
        [alert runModal];
    }];
}

- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app {
    return YES;
}

/// At launch with nothing to open, and when the Dock's icon is clicked with
/// no window: the Welcome window, else (the user turned it off) an untitled
/// document.
- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender {
    if (![UDWelcomeWindowController showsAtLaunch]) return YES;
    [self showWelcomeWindow:nil];
    return NO;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    // Notify all loaded grammar extensions that the app is terminating.
    // Extension instances may linger in memory after this call (non-deterministic
    // teardown — see UDExtension.h for details).
    [[UDLanguageModeRegistry sharedRegistry] unloadAllExtensions];
}

@end
