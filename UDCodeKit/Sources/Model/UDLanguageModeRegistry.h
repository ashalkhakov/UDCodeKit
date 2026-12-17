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

/// Returns the mode associated with the given file extension (case-insensitive,
/// no leading dot), or the plaintext fallback. Of several modes for it, the
/// last registered of those with no -firstLine.
- (UDLanguageMode *)modeForFileExtension:(NSString *)extension;

/// The mode of the file at @a fileURL: one for its whole name, else for its
/// extension; the plaintext fallback for neither. Of several, the last
/// registered whose -firstLine the file's first line matches, else as
/// -modeForFileExtension:. The file is read for its first line only then.
- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL;
/// The same for @a text, the file's text.
- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL text:(nullable NSString *)text;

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
