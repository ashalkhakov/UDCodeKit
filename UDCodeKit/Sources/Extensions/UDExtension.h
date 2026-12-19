/*---------------------------------------------------------------------------------------------
 *  UDExtension.h  —  Protocol adopted by the principal class of every grammar bundle.
 *
 *  PUBLIC API
 *  ----------
 *  The UDCodeKit/Sources/Extensions/ directory is the public API of the editor exposed to
 *  extension bundles.  All headers that extension code may import are here:
 *    • UDExtension.h          — this file; extension lifecycle + factory methods
 *    • UDLanguageKeyHandler.h — key-event handling protocol
 *    • UDDiagnosticItem.h     — a diagnostic, for extensions that produce them
 *    • UDFileSystemProvider.h — documents of a URL scheme of the extension's own
 *    • UDTreeView.h           — a tree of the extension's own, in a navigator
 *    • UDCustomDocument.h     — a document whose model is the extension's, not its text
 *
 *  Extension bundle targets have $(SRCROOT)/../UDCodeKit/Sources/Extensions in their
 *  HEADER_SEARCH_PATHS, making these headers available as #import "...".
 *  Key handlers get the text model itself (UDTextModel, from the UDPieceTable
 *  framework). Symbols are resolved at runtime via -undefined dynamic_lookup.
 *
 *  OVERVIEW
 *  --------
 *  Each grammar bundle exposes a single Objective-C entry point: its NSPrincipalClass,
 *  which must conform to UDExtension.  The host application:
 *
 *    1. Loads the bundle.
 *    2. Instantiates the principal class and calls -extensionDidLoad:.
 *    3. Reads LanguageInfo.plist to discover the language modes the extension provides.
 *    4. For each mode identifier found in the plist, calls -languageFuncForIdentifier:
 *       to obtain the tree-sitter C factory function.
 *    5. When the application is about to terminate, calls -extensionWillUnload:.
 *
 *  MULTIPLE LANGUAGE MODES
 *  -----------------------
 *  An extension may declare zero, one, or multiple language modes in its
 *  LanguageInfo.plist (via the "languageModes" array).  -languageFuncForIdentifier:
 *  should return a non-NULL pointer for each identifier that maps to a tree-sitter
 *  grammar compiled into this bundle, and NULL for identifiers it does not recognise
 *  or for non-language extensions.
 *
 *  NON-DETERMINISTIC TEARDOWN
 *  --------------------------
 *  Objective-C and Swift objects are reference-counted.  When -extensionWillUnload:
 *  is called the host releases its strong references, but other retain cycles or
 *  autorelease pools may keep objects alive for an indeterminate period after the
 *  call returns.  Extension code must not assume any specific teardown order.
 *  NSBundle itself does not unload the bundle's Mach-O image — objects created by
 *  the extension outlive the unload notification.  -dealloc implementations in
 *  extension classes may therefore run after -extensionWillUnload: has returned.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDPieceTable/UDPieceTable.h>   // UDTextModel, UDTypes, UDRange, etc.
#import "UDLanguageKeyHandler.h"

/* UDCodeKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef UDCODEKIT_EXPORT
#define UDCODEKIT_EXPORT FOUNDATION_EXPORT
#endif

// Forward declarations for types used in optional factory methods.
@class UDDiagnosticStore, UDProject, UDTestRunner, UDCodeDocument, NSMenuItem, NSViewController, NSImage, UDTemplate;
@protocol UDSourceControl, UDSourceControlHost, UDWorkbench, UDFileSystemProvider, UDCustomDocument;

/// Posted by an extension when a language server that was previously unavailable
/// becomes ready (e.g. after an async download/install). The object is the
/// extension instance. The userInfo key UDExtensionLanguageServerReadyIdentifierKey
/// contains the language mode identifier (NSString *).
///
/// The host should re-query -languageServerCommandForIdentifier: for the given
/// identifier and start the language server for any open documents of that mode.
UDCODEKIT_EXPORT NSNotificationName const UDExtensionLanguageServerDidBecomeReadyNotification;
UDCODEKIT_EXPORT NSString * const UDExtensionLanguageServerReadyIdentifierKey;

/// On a preview's (-previewOfText:…) heading: the anchor a link's #fragment
/// names it by (GitHub's: "Getting Started" is "getting-started"). A link to
/// it scrolls the preview there. Defined here, not exported: a bundle needs
/// no symbol of the host's for it.
static NSString * const UDPreviewAnchorAttributeName = @"UDPreviewAnchor";

/// A link in a text (-linksInText:…), as VS Code's ILink: its range in the
/// text (an NSValue of an NSRange) and where it goes (an NSURL).
static NSString * const UDLinkRangeKey = @"range";
static NSString * const UDLinkURLKey = @"url";

/// A window's project navigator of an extension's, in the first tab in place
/// of the folder's files (-[UDExtension projectNavigatorForWorkbench:]): what
/// the window asks of it that it would ask of the files.
@protocol UDProjectNavigator <NSObject>
/// Its view's controller: a UDTreeViewController (UDTreeView.h), say.
@property (nonatomic, readonly) NSViewController *viewController;
@optional
/// The file at @a url shown and selected (Reveal in Project Navigator); NO
/// when it isn't in the navigator.
- (BOOL)revealURL:(NSURL *)url;
/// The files of what is selected (the Integrate menu's Selected Files).
@property (nonatomic, readonly) NSArray<NSURL *> *selectedURLs;
/// Files changed on the disk (a build, git, another editor): what it lists of
/// the disk is listed again.
- (void)filesDidChange;
/// The files' source control states changed: their letters
/// (-[UDWorkbench sourceControlLetterOfURL:]) are shown again.
- (void)sourceControlDidChange;
@end

@protocol UDExtension <NSObject>

/// Called by the host after the bundle has been loaded and the principal-class
/// instance has been created.  Perform any one-time initialisation here.
- (void)extensionDidLoad:(NSBundle *)bundle;

/// Called by the host when the application is about to terminate.  Release
/// resources, flush state, etc.  See note above about non-deterministic teardown.
- (void)extensionWillUnload:(NSBundle *)bundle;

/// Returns the tree-sitter C language factory for the given language mode
/// identifier (e.g. @"bash", @"c"), or NULL when this extension does not
/// provide a grammar for that identifier.
///
/// The returned pointer is cast to @c LanguageFunc by the registry; it must
/// have the signature @c const TSLanguage *(*)(void).
///
/// Extensions that provide no language modes (e.g. theme or snippet bundles)
/// should always return NULL.
- (nullable const void *)languageFuncForIdentifier:(NSString *)identifier;

@optional

/// Returns the command used to launch the language server for the given
/// language mode identifier, or @c nil when this extension does not provide a
/// language server for that identifier.
///
/// The returned array must be non-empty.  The first element is the absolute
/// path (or PATH-resolvable name) of the language server executable.  All
/// remaining elements are passed to the process as command-line arguments.
/// For most LSP servers the correct arguments array is @c @[@"--stdio"].
///
/// This method is called once per mode when the bundle is first loaded.  The
/// host caches the result in @c UDLanguageMode.languageServerCommand; the
/// extension is not queried again for subsequent documents of the same mode.
///
/// If this method is not implemented, or returns @c nil, the host will not
/// start a language server for the corresponding mode.
- (nullable NSArray<NSString *> *)languageServerCommandForIdentifier:(NSString *)identifier;

/// Called when a document of the mode wants its language server and
/// -languageServerCommandForIdentifier: has none yet — the moment to offer
/// to install one (not at load: nobody may ever open such a document).
/// When it is ready, post UDExtensionLanguageServerDidBecomeReadyNotification.
- (void)languageServerWantedForIdentifier:(NSString *)identifier;

/// Returns a language-specific key handler for the given language mode
/// identifier, or @c nil when this extension provides no special key handling
/// for that mode.
///
/// The host retains the returned object and attaches it to the
/// @c UDLanguageMode.keyHandler property.  The editor's @c UDAutoIndenter then
/// delegates typed-character events to it, giving the bundle a chance to
/// implement language-aware behaviour such as XML auto-close-tag on @c > or
/// JSON trailing-comma insertion.
///
/// Implement this method only for modes that need custom key handling.
- (nullable id<UDLanguageKeyHandler>)keyHandlerForIdentifier:(NSString *)identifier;

/// The text of a document of the mode as it reads: Markdown's, rendered.
/// The editor shows it in place of the text when its tab is switched to
/// Preview, and asks again as the text changes (a moment after an edit), so
/// it should be quick. Relative links and images are resolved against
/// @a baseURL, the document's file (nil: not saved); headings carry
/// UDPreviewAnchorAttributeName, for links' #fragments. Return nil for a mode
/// without a preview; asked once with empty text to find out whether the
/// mode has one.
- (nullable NSAttributedString *)previewOfText:(NSString *)text
                                 forIdentifier:(NSString *)identifier
                                       baseURL:(nullable NSURL *)baseURL;

/// The links in @a text, as VS Code's LinkProvider gives them: each its
/// range and URL (UDLinkRangeKey, UDLinkURLKey), relative ones resolved
/// against @a baseURL. The editor underlines them and follows one ⌘-clicked;
/// it asks again a moment after an edit.
- (nullable NSArray<NSDictionary<NSString *, id> *> *)linksInText:(NSString *)text
                                                    forIdentifier:(NSString *)identifier
                                                          baseURL:(nullable NSURL *)baseURL;

/// Returns the command that starts the debug adapter for the given language
/// mode identifier, or @c nil when this extension has none for it.
///
/// As -languageServerCommandForIdentifier:: the first element is the absolute
/// path of the adapter's executable, the rest its arguments. The adapter
/// speaks the Debug Adapter Protocol
/// (https://microsoft.github.io/debug-adapter-protocol/specification) on its
/// standard input and output, each message a Content-Length header and JSON,
/// as LSP's. The host starts one per debugging session
/// (UDDebugSession +sessionForLanguageMode:breakpoints:), and asks each time,
/// so an adapter installed later is found.
- (nullable NSArray<NSString *> *)debugAdapterCommandForIdentifier:(NSString *)identifier;

/// Returns the arguments of the adapter's launch request for debugging the
/// file at @a fileURL (the adapter's own: "program", and whatever else it
/// takes), or @c nil for { "program": the file's path }. A host that knows
/// better (the game to start, say) builds its own.
- (nullable NSDictionary *)debugLaunchArgumentsForIdentifier:(NSString *)identifier fileURL:(NSURL *)fileURL;

// ---------------------------------------------------------------------------
// Projects: what VS Code's extensions contribute (task providers, debuggers,
// test controllers), each asked by UDCodeKit's own kind of it. The core knows
// no build system, debugger or test framework; a bundle (UDCode's CFamily:
// make, CMake, Xcode, lldb-dap, gdb, XCTest, CTest, GoogleTest) brings them.
// ---------------------------------------------------------------------------

/// The build systems it knows (UDBuildSystem subclasses), in the order they
/// are asked whether they build a folder.
- (NSArray<Class> *)buildSystemClasses;

/// The debuggers it knows (UDDebugger subclasses), the one to use when a
/// project names none first.
- (NSArray<Class> *)debuggerClasses;

/// What finds and runs @a project's tests besides its build system's own
/// runners (C++ TestMate's test executables, say): new each time it is asked.
- (NSArray<UDTestRunner *> *)testRunnersForProject:(UDProject *)project;

/// What @a project's build and program get in their environment (GNUstep's,
/// as GNUstep.sh sets it); nil: nothing.
- (nullable NSDictionary<NSString *, NSString *> *)environmentForProject:(UDProject *)project;

/// The initializationOptions a language server started with @a command for
/// @a project takes (clangd's fallbackFlags); nil: none.
- (nullable NSDictionary *)initializationOptionsForLanguageServer:(NSArray<NSString *> *)command
                                                          project:(UDProject *)project;

/// The source control of @a folder (UDSourceControl.h: its repository's,
/// git's), when this extension has one for it; nil otherwise.
- (nullable id<UDSourceControl>)sourceControlForFolder:(NSString *)folder;

/// The Integrate menu's items of this extension's own, that need no
/// folder's source control (Clone…, New Git Repository… of @a folder, the
/// project's, nil when the window has none): what comes of them told to @a host.
- (NSArray<NSMenuItem *> *)sourceControlMenuItemsForHost:(id<UDSourceControlHost>)host folder:(nullable NSString *)folder;

// ---------------------------------------------------------------------------
// The workbench: what VS Code's extensions contribute to its window (a view
// container in the sidebar, commands in menus, a custom editor's files),
// each given the window's UDWorkbench.
//
// A window asks only the extensions active in it, as VS Code activates its
// extensions: those whose LanguageInfo.plist has no activationEvents, or "*",
// or "workspaceContains:<glob>" matching a file in the window's folder (a
// project system's: "workspaceContains:*.qworkspace", as the C# extension's
// "workspaceContains:**/*.sln"). See docs/extensions.md, "Project systems".
// ---------------------------------------------------------------------------

/// The provider of the documents of URLs of @a scheme in @a workbench's
/// window (VS Code's registerFileSystemProvider): a project system's, its
/// items' (quarry:/material/textures/foo), read and written by it; nil: not
/// this extension's scheme. Asked once per window and scheme, when the first
/// URL of it is opened (-[UDWorkbench showURL:]).
- (nullable id<UDFileSystemProvider>)workbench:(id<UDWorkbench>)workbench fileSystemProviderForScheme:(NSString *)scheme;

/// A navigator of its own (VS Code's view container): its view controller for
/// @a workbench, asked once per window; its title is the segment's tool tip.
/// A project system's tree: a UDTreeViewController (UDTreeView.h).
- (nullable NSViewController *)navigatorViewControllerForWorkbench:(id<UDWorkbench>)workbench;
/// The navigator's segment's image (16 points square); nil: a generic one.
- (nullable NSImage *)navigatorImage;
/// The window's project navigator, in the first tab in place of the
/// folder's files, as Xcode's shows an .xcodeproj's groups: for
/// @a workbench, asked once per window; the first active extension's that
/// gives one. nil: the files.
- (nullable id<UDProjectNavigator>)projectNavigatorForWorkbench:(id<UDWorkbench>)workbench;
/// Its segment's image in the bottom area's switch, beside the debugger's
/// and the terminal's (16 points square), for what it shows there
/// (-[UDWorkbench showBottomAreaViewController:title:extension:]); nil: a
/// generic one.
- (nullable NSImage *)bottomAreaImage;

/// Its items in the Editor menu (Stop Running…), for @a workbench's window:
/// asked again when the window becomes key. Each validates itself (its
/// target's -validateMenuItem:), against the workbench's selected document.
/// They come after UDCode's own, and a key UDCode's take is not theirs: the
/// first item with a key equivalent takes it, enabled or not.
- (NSArray<NSMenuItem *> *)editorMenuItemsForWorkbench:(id<UDWorkbench>)workbench;

/// File › New › Project…'s templates (⇧⌘N, Xcode's chooser): the projects
/// it makes (UDTemplate subclasses), asked with a window open or none.
- (NSArray<UDTemplate *> *)projectTemplates;
/// File › New › File from Template…'s (⌘N): the files it makes in
/// @a workbench's project.
- (NSArray<UDTemplate *> *)fileTemplatesForWorkbench:(id<UDWorkbench>)workbench;

/// Editor > Run (⌘↩) and Run All (⇧⌘↩): whether @a document, in front as
/// text or in the extension's own editor, is the extension's to run now (a
/// SQL statement, an OData request or query); the first extension that says
/// so runs it.
- (BOOL)workbench:(id<UDWorkbench>)workbench canRunDocument:(UDCodeDocument *)document;
/// What it runs: the one at @a selection (the text's selection, or its
/// caret; {NSNotFound, 0} in an editor of the extension's own) or, with
/// @a all, every one, in order.
- (void)workbench:(id<UDWorkbench>)workbench runDocument:(UDCodeDocument *)document selection:(NSRange)selection all:(BOOL)all;

/// Whether it opens @a url itself (a database file, say) rather than the
/// window as text: asked before a file is opened in a tab.
- (BOOL)workbench:(id<UDWorkbench>)workbench openURL:(NSURL *)url;

/// The file in the folder @a url that the folder stands for, when it is a
/// file package of this extension's (NeXT's: a folder that is one document
/// to the user, Core Data's .xcdatamodel, say); nil for any other folder.
/// The file is what opens, and what is edited and saved; the tab has the
/// package's name, and the file navigator shows the package as one file,
/// or, with packages in it (one for each version, say), as a folder that
/// opens when it is chosen.  Asked of every folder listed, so look at the
/// name first.
- (nullable NSURL *)mainFileOfPackageAtURL:(NSURL *)url;

/// The model of what is at @a url (a file, or of @a provider's scheme), when
/// it is the extension's own and not its text (VS Code's CustomEditorProvider
/// and its openCustomDocument: an archive, a decl as Core Data objects;
/// UDCustomDocument.h): asked before it is read as text. nil: its text is its
/// model, unless *outError is set (it is the extension's, and can't be read).
- (nullable id<UDCustomDocument>)workbench:(id<UDWorkbench>)workbench
                 openCustomDocumentAtURL:(NSURL *)url
                      fileSystemProvider:(nullable id<UDFileSystemProvider>)provider
                                   error:(NSError *__autoreleasing *)outError;

/// @a document's own editor, in place of its text's, as VS Code's custom
/// text editors are (a query by example's file): the document is its model,
/// its changes edits of its text (its text model's -applyEdits:), so undo,
/// saving and its tab's dot are the document's, and a tab of its text
/// (-showDocumentAsText:) shows it as it is. Of a custom document's
/// (-customDocument), the editor of its model: undo is its undoManager's
/// while the editor is in front. Asked as a document opens in a tab;
/// nil: its text.
- (nullable NSViewController *)workbench:(id<UDWorkbench>)workbench editorForDocument:(UDCodeDocument *)document;

@end
