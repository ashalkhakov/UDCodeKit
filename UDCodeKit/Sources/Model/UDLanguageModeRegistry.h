/*---------------------------------------------------------------------------------------------
 *  UDLanguageModeRegistry.h  —  Global registry of known language modes.
 *
 *  The registry ships one built-in language mode (Plain Text) and loads the
 *  others from the grammar bundles in the app's PlugIns directory, then
 *  from the extensions installed outside it (UDInstalledExtensions); the
 *  application can register more.
 *
 *  Built-in modes are registered automatically when the shared registry is first accessed.
 *  Custom modes can be added at any time via -registerMode:.  A custom mode whose
 *  -fileExtensions overlap with an already-registered mode's extensions will shadow the
 *  earlier registration for those extensions (last registration wins).
 *
 *  Usage:
 *    // Get the mode for an open file:
 *    UDLanguageMode *mode = [[UDLanguageModeRegistry sharedRegistry]
 *                                modeForFileURL:document.fileURL];
 *
 *    // Enumerate all modes (e.g. to build a language picker menu):
 *    for (UDLanguageMode *m in [UDLanguageModeRegistry sharedRegistry].allModes) { … }
 *
 *  Thread safety:
 *    All public methods are safe to call from any thread.  The registry uses a
 *    dispatch_barrier to serialise writes while allowing concurrent reads.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDLanguageMode.h"
#import "UDInstalledExtensions.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted when files.associations change (-setFileAssociations:ofFolderURL:),
/// on the thread that changed them. object = the registry.
UDCODEKIT_EXPORT NSNotificationName const UDLanguageModeAssociationsDidChangeNotification;

@interface UDLanguageModeRegistry : NSObject

// ---------------------------------------------------------------------------
// MARK: - Shared instance
// ---------------------------------------------------------------------------

/// Returns the application-wide registry. The built-in mode (Plain Text) and
/// the grammar bundles' modes are registered on the first call: every
/// grammar bundle in the main bundle's PlugIns folder (UDCodeKit's and the
/// app's own), or in the folders of $UD_PLUGINS_PATH (separated as PATH's are) when it
/// is set.
+ (instancetype)sharedRegistry;

// ---------------------------------------------------------------------------
// MARK: - Registration
// ---------------------------------------------------------------------------

/// Add a new language mode (or replace an existing one with the same identifier).
///
/// The mode's -fileExtensions are also indexed so that -modeForFileExtension:
/// and -modeForFileURL: can find it.  When two modes share a file extension the
/// most recently registered one takes precedence.
- (void)registerMode:(UDLanguageMode *)mode;

/// An extension the app makes itself, not a bundle's (an editor of its own
/// for a mode it registers): among -extensions from now on, after those
/// loaded. Its -extensionDidLoad: is given the main bundle.
- (void)registerExtension:(id<UDExtension>)extension;
/// The same, asked for what it brings a window only on @a events (as a
/// bundle's LanguageInfo.plist's activationEvents); nil: always.
- (void)registerExtension:(id<UDExtension>)extension activationEvents:(nullable NSArray<NSString *> *)events;

// ---------------------------------------------------------------------------
// MARK: - Lookup
// ---------------------------------------------------------------------------

/// Returns the mode registered for @c identifier, or the plaintext fallback.
- (UDLanguageMode *)modeForIdentifier:(NSString *)identifier;

/// The last registered mode for @a extension (case ignored, no leading
/// dot), else the plaintext fallback.
- (UDLanguageMode *)modeForFileExtension:(NSString *)extension;

/// The mode of the file at @a fileURL, in VS Code's order: the one its
/// folder's files.associations give it; else the last registered for its
/// whole name (case ignored); else for the longest extension its name ends
/// with; else, only then, the last registered whose -firstLine its first
/// line matches (the file read for it); else the plaintext fallback.
- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL;
/// The same, @a text the file's text.
- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL text:(nullable NSString *)text;

/// The files under @a folderURL given a mode by @a associations, VS Code's
/// files.associations (a glob, the file's name's or, with a /, its path's,
/// to a mode's identifier) from the folder's .vscode/settings.json; with a
/// nil folder, every file's, from the user's settings. nil associations:
/// none. A file has the user's and its innermost folder's, the folder's
/// for a glob both have.
- (void)setFileAssociations:(nullable NSDictionary<NSString *, NSString *> *)associations ofFolderURL:(nullable NSURL *)folderURL;
/// Every mode, by display name (case ignored), as VS Code's language
/// picker lists them.
@property (nonatomic, readonly) NSArray<UDLanguageMode *> *modesByName;

// ---------------------------------------------------------------------------
// MARK: - Enumeration
// ---------------------------------------------------------------------------

/// All registered modes in registration order (built-ins first, then custom).
@property (nonatomic, strong, readonly) NSArray<UDLanguageMode *> *allModes;

/// The extensions the bundles loaded, in load order: what is asked for
/// what they contribute besides language modes (UDExtension's projects part).
@property (nonatomic, readonly, copy) NSArray<id<UDExtension>> *extensions;

/// Those of -extensions a window of @a folder (nil: a window of files alone)
/// asks for what they bring it (its navigators, menus, providers, editors,
/// source control), as VS Code
/// activates its extensions: each whose LanguageInfo.plist has no
/// activationEvents, or has "*", or "workspaceContains:<glob>" matching a file
/// in @a folder ("*.qworkspace": at its top; "**/*.qworkspace": anywhere).
- (NSArray<id<UDExtension>> *)extensionsActiveInFolder:(nullable NSURL *)folder;

/// The file the folder @a url stands for, when an extension takes it for a
/// file package (-[UDExtension mainFileOfPackageAtURL:]); else nil.
- (nullable NSURL *)mainFileOfPackageAtURL:(NSURL *)url;

/// The innermost folder over @a fileURL that is a package standing for it;
/// else nil.
- (nullable NSURL *)packageOfFileAtURL:(nullable NSURL *)fileURL;

/// Every extension found — built in (the app's PlugIns), then installed
/// (~/.udcode/extensions, UDInstalledExtensions) — loaded, or why not (for
/// another UDCode or platform, disabled, its place taken by one installed…).
@property (nonatomic, readonly, copy) NSArray<UDExtensionInfo *> *extensionInfos;

// ---------------------------------------------------------------------------
// MARK: - Lifecycle
// ---------------------------------------------------------------------------

/// Notifies all loaded extensions that the application is about to terminate
/// by calling -extensionWillUnload: on each.
///
/// Call this from -applicationWillTerminate: in the app delegate.
/// After this call the registry releases its strong references to extension
/// instances; their -dealloc methods may still run at a later, non-deterministic
/// time (see UDExtension.h).
- (void)unloadAllExtensions;

@end

NS_ASSUME_NONNULL_END
