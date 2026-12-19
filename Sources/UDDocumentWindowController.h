/*---------------------------------------------------------------------------------------------
 *  UDDocumentWindowController.h
 *
 *  NSWindowController for a UDWorkspace.  Loaded from
 *  UDDocumentWindowController.xib (bare window only).
 *  All content is built programmatically in -windowDidLoad:
 *
 *    NSSplitViewController
 *      ├── UDErrorsViewController   — diagnostic list (left, fixed width)
 *      └── NSTabViewController      — one or more editor tabs (right, resizable)
 *              └── UDCodeEditorViewController ×N
 *
 *  Each tab is backed by a UDEditorTabContext (defined privately in the .m).
 *  A context owns the text storage, diagnostics pipeline, and LSP coordinator
 *  for ONE document.  Multiple tabs may share a single context to provide
 *  multiple simultaneous views of the same file.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>

@class UDDebugSession, UDBreakpointStore, UDProject, UDFileNavigatorViewController, UDBuildRunner, UDProjectSettingsController, UDSchemeEditorController,
       UDTasks, UDSearchResultsViewController, UDOpenQuicklyController, UDQuickPickController, UDLinkedEditing, UDIssuePopupController, UDTerminalViewController, UDTest, UDTestCatalog, UDTestNavigatorViewController, UDTemplate;
@protocol UDSourceControl;

NS_ASSUME_NONNULL_BEGIN

@interface UDDocumentWindowController : NSWindowController

// MARK: - Workspace / save notifications (called by UDWorkspace)

/// Called by UDWorkspace just before the workspace file is written.
- (void)documentWillSave;

/// Called by UDWorkspace after the write attempt, whether or not it succeeded.
- (void)documentDidSave:(BOOL)success;

// MARK: - Tab management

/// Open a new blank editor tab backed by an empty JSON document.
/// Can be wired from a menu item or toolbar button.
- (IBAction)addEditorTab:(nullable id)sender;
/// View > Open as Text: the front tab's document, shown by an extension's
/// editor, in a text tab.
- (IBAction)openAsText:(nullable id)sender;
/// Editor > Run (⌘↩) and Run All (⇧⌘↩): the front tab's document, as text or
/// in its own editor, run by the extension whose it is (UDExtension's
/// -workbench:runDocument:…).
- (IBAction)runDocument:(nullable id)sender;
- (IBAction)runAllOfDocument:(nullable id)sender;

/// The window VS Code opens a file from outside in (Finder, the Dock,
/// `open -a`, the command line): the project window whose folder holds it,
/// the innermost; else the frontmost window; nil when there is none.
+ (nullable instancetype)windowControllerForFileURL:(NSURL *)url;

/// Present an NSOpenPanel and open each selected file in a new tab.
- (IBAction)openFileInNewTab:(nullable id)sender;

/// Open a specific URL in a new tab.
///
/// • If the URL is already open in another tab, a second *view* of the same
///   document context is created — both tabs share one UDTextModelTextStorage,
///   so edits in either are immediately visible in both.
/// • If the URL has not been opened yet, a new independent context is created.
/// • If the file cannot be read, logs an error and returns without adding a tab.
- (void)openURLInNewTab:(NSURL *)url;

// MARK: - The project

/// The folder opened as a project (File › Open…), nil for files alone.
@property (nonatomic, strong, readonly, nullable) UDProject *project;
/// Its files, in the navigator's Files tab (nil without a project).
@property (nonatomic, strong, readonly, nullable) UDFileNavigatorViewController *fileNavigator;
/// Its build (Product > Build), whose log is the navigator's Build tab.
@property (nonatomic, strong, readonly, nullable) UDBuildRunner *buildRunner;

/// Product > Build (⌘B) and Clean (⇧⌘K): the project's own commands, the
/// edited files saved first; the build's errors in the Issues navigator.
- (IBAction)build:(nullable id)sender;
- (IBAction)clean:(nullable id)sender;
/// Product › Perform Action › Run Without Debugging: built, then run, its output in the console.
- (IBAction)runWithoutDebugging:(nullable id)sender;
/// Product › Perform Action › Run Without Building (⌃⌘R): Run, its build left
/// out (and a launch configuration's preLaunchTask).
- (IBAction)runWithoutBuilding:(nullable id)sender;
- (IBAction)showBuildNavigator:(nullable id)sender;
/// The folder's .vscode/tasks.json and launch.json, read now (with the
/// selected tab's file for ${file}); nil without a project.
- (nullable UDTasks *)tasks;
/// The launch configuration Run uses (its name), remembered for the project:
/// the one chosen, else launch.json's first; nil when it has none.
@property (nonatomic, copy, nullable) NSString *selectedLaunchConfiguration;
/// Product › Scheme › Launch Configuration and Product › Perform Action › Run Task: a menu item's
/// representedObject is the configuration's name, the task's label.
- (IBAction)selectLaunchConfiguration:(nullable id)sender;
/// Without a launch.json, the scheme Run, Build and Test follow, among the
/// project's (UDProject's schemes), as the scheme pop-up chose it: its
/// identifier, kept with the project; nil: the project's own choice.
@property (nonatomic, copy, nullable) NSString *selectedScheme;
- (IBAction)selectScheme:(nullable id)sender;
/// Product › Scheme › Choose Scheme (⌃0): the toolbar's scheme pop-up, open.
- (IBAction)chooseScheme:(nullable id)sender;
/// Product › Scheme › Select Next Scheme (⌃⌘]) and Select Previous Scheme
/// (⌃⌘[): the pop-up's next or previous scheme (or launch configuration),
/// round from the last to the first.
- (IBAction)selectNextScheme:(nullable id)sender;
- (IBAction)selectPreviousScheme:(nullable id)sender;
/// The toolbar's activity view: the project, and what is going on ("Building",
/// "Running hello", "Build Succeeded | 2 warnings").
@property (nonatomic, readonly, copy) NSString *activityText;
- (BOOL)validateToolbarItem:(NSToolbarItem *)toolbarItem;
- (IBAction)runTask:(nullable id)sender;

/// File > Project Settings…: what can't be guessed, for this system (a sheet).
- (IBAction)showProjectSettings:(nullable id)sender;
/// The sheet, while it shows.
@property (nonatomic, strong, readonly, nullable) UDProjectSettingsController *projectSettings;
/// Product › Scheme › Edit Scheme… (⌘<, and the scheme pop-up's last item): the chosen
/// scheme's Run arguments and environment, as Xcode's scheme editor (a sheet).
- (IBAction)editScheme:(nullable id)sender;
/// The sheet, while it shows.
@property (nonatomic, strong, readonly, nullable) UDSchemeEditorController *schemeEditor;
/// File > Save in a project: the selected tab's file (and every edited one, Save All).
- (IBAction)saveDocument:(nullable id)sender;
/// File › New › File from Template… (⌘N): Xcode's chooser of the file
/// templates the window's extensions give its project, and the empty file;
/// the file made in the selected folder of the navigator (else the
/// project's), opened in a tab.
- (IBAction)newFileFromTemplate:(nullable id)sender;
/// The templates File from Template… offers here.
@property (nonatomic, readonly, copy) NSArray<UDTemplate *> *fileTemplates;
/// File › Close Other Tabs (⌥⌘W): every editor tab but the selected one,
/// each edited file asked about as its tab closes.
- (IBAction)closeOtherEditorTabs:(nullable id)sender;
/// File › Show in Finder: the selected tab's file, selected in the file viewer.
- (IBAction)showInFinder:(nullable id)sender;
/// File › Open with External Editor: the selected tab's file, in the
/// application the system opens it with.
- (IBAction)openWithExternalEditor:(nullable id)sender;

/// Xcode's Code Review: the selected tab's editor, the file as saved beside
/// it (⌥⇧⌘↩, the button at the tab bar's right). Two files compared: the
/// file navigator's Select for Compare, then Compare with “…”, a tab of its
/// own (VS Code's diff editor). Next / Previous Change go from change to change.
- (IBAction)toggleCodeReview:(nullable id)sender;

/// The project's source control (an extension's: git's; nil: none): Xcode's
/// Source Control navigator (⌘2) and Integrate menu, an extension underneath.
@property (nonatomic, strong, readonly, nullable) id<UDSourceControl> sourceControl;
/// Asks the extensions again (a repository made, say).
- (void)reloadSourceControl;
- (IBAction)showSourceControlNavigator:(nullable id)sender;
/// Integrate > Commit… (⌥⌘C): the Source Control navigator's message.
- (IBAction)commitChanges:(nullable id)sender;
- (IBAction)toggleAuthors:(nullable id)sender;
- (IBAction)goToNextChange:(nullable id)sender;
- (IBAction)goToPreviousChange:(nullable id)sender;
- (IBAction)saveAllDocuments:(nullable id)sender;

// MARK: - The language's (LSP), as Xcode's Navigate and Editor menus

/// The Find navigator: workspace searches and references.
@property (nonatomic, strong, readonly) UDSearchResultsViewController *searchResults;
- (IBAction)showFindNavigator:(nullable id)sender;
- (IBAction)findInWorkspace:(nullable id)sender;
- (IBAction)jumpToDefinition:(nullable id)sender;
- (IBAction)findReferences:(nullable id)sender;
- (IBAction)openQuickly:(nullable id)sender;
@property (nonatomic, strong, readonly, nullable) UDOpenQuicklyController *openQuickly;
/// Change Language Mode (⌘K M), as VS Code's: a quick pick of the modes for
/// the front text editor's document.
- (IBAction)changeLanguageMode:(nullable id)sender;
/// The quick pick showing, or last shown; nil: none yet.
@property (nonatomic, strong, readonly, nullable) UDQuickPickController *quickPick;
/// Rename Symbol: the symbol edited where it stands (Return: everywhere).
- (IBAction)renameSymbol:(nullable id)sender;
@property (nonatomic, readonly, nullable) UDLinkedEditing *renaming;
- (IBAction)formatDocument:(nullable id)sender;
/// Fix Issue: the code actions found, in a Fix-its panel; each performed by its index.
- (IBAction)fixIssue:(nullable id)sender;
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *codeActions;
/// Their panel, while it is up.
@property (nonatomic, readonly, nullable) UDIssuePopupController *issuePopup;
- (void)performCodeActionAtIndex:(NSUInteger)index;
/// The call's signature shown as it is typed; nil when none is.
@property (nonatomic, readonly, copy, nullable) NSString *signatureHelpText;

// MARK: - Debugging

/// The window's breakpoints, which its editors show and set, with the watch
/// expressions and the exception filters; kept in the user defaults under
/// "UDCode Debugger <the workspace's path, or Untitled>".
@property (nonatomic, strong, readonly) UDBreakpointStore *breakpoints;

/// The focused session (the breakpoints' focusedSession): the one the debug
/// bar and area show, kept when it ends while none other runs, for its
/// console. Run while sessions run asks, as Xcode does, whether to stop them
/// or add another; every running one is in the debug navigator.
@property (nonatomic, strong, readonly, nullable) UDDebugSession *debugSession;

/// The adapter Product > Run starts for a language whose grammar bundle has
/// none: UDCode itself, as the demo adapter (UDCode --debug-adapter).
@property (nonatomic, copy) NSArray<NSString *> *debugAdapterCommand;

/// Product > Run: a session for the selected file (saved: the adapter reads
/// it), with the adapter its language's bundle gives, or the demo's.
- (IBAction)startDebugging:(nullable id)sender;
- (IBAction)stopDebugging:(nullable id)sender;
- (IBAction)toggleDebugArea:(nullable id)sender;
/// View > Debug Area > Terminal (⌃`): a shell in the bottom area, in the project's folder.
- (IBAction)showTerminal:(nullable id)sender;
/// Product › Test (⌘U): the project's tests, run; the Test navigator says how they went.
- (IBAction)test:(nullable id)sender;
/// Product › Perform Action › Test Selected Items (⌃⌥⌘U): the Test
/// navigator's selected tests.
- (IBAction)testSelectedItems:(nullable id)sender;
/// Product › Perform Action › Test Again (⌃⌥⌘G): the last run's tests (all
/// of them, or those chosen), run as they were (or debugged).
- (IBAction)testAgain:(nullable id)sender;
/// Product › Clear Test Results (⌃⌥⌘K): every test unmarked.
- (IBAction)clearTestResults:(nullable id)sender;
- (IBAction)showTestNavigator:(nullable id)sender;
/// Runs (or debugs) @a tests; nil: all of them.
- (void)runTests:(nullable NSArray<UDTest *> *)tests debugging:(BOOL)debugging;
/// The project's tests, as its sources have them: found in the background
/// from the window's opening on; asked before they are all found, found here.
@property (nonatomic, readonly, nullable) UDTestCatalog *testCatalog;
/// The tests found again now.
- (void)reloadTests;
@property (nonatomic, strong, readonly) UDTestNavigatorViewController *testNavigator;
/// The bottom area's switch, Debug | Terminal.
- (IBAction)bottomAreaChanged:(nullable id)sender;
@property (nonatomic, strong, readonly, nullable) UDTerminalViewController *terminal;
- (IBAction)showDebugNavigator:(nullable id)sender;
- (IBAction)showBreakpointNavigator:(nullable id)sender;

// MARK: - Workspace state (used by UDWorkspace for workspace file serialisation)

/// Returns the ordered, de-duplicated list of file URLs currently open as tabs.
/// Tabs backed by unsaved (fileURL-less) contexts are omitted.
- (NSArray<NSURL *> *)currentOpenFileURLs;

@end

NS_ASSUME_NONNULL_END
