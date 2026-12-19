/*---------------------------------------------------------------------------------------------
 *  UDProject.h
 *
 *  A folder opened as a project, as VS Code opens one: its files, and how it is
 *  built, run and debugged, kept in the folder (.udcode/settings.json) so that
 *  it goes with the project.
 *
 *    {
 *      "build":  "make",                       // a shell command, in the folder
 *      "clean":  "make clean",
 *      "run": {
 *        "program":   "obj/hello",             // relative to the folder, or absolute
 *        "arguments": "--verbose \"two words\"",
 *        "directory": ".",
 *        "environment": { "NAME": "value" }
 *      },
 *      "debugger": "lldb",                     // "lldb" (lldb-dap), "gdb" (gdb -i dap),
 *                                              // or the adapter's command, an array
 *      "languageServers": { "c": ["clangd", "--background-index"] },
 *      "shell":   "C:/msys64/usr/bin/bash.exe",  // what its commands and terminal run in
 *      "macos":   { "build": "make -f Makefile.apple", "run": { "program": "build/Hello.app" } },
 *      "gnustep": { "run": { "program": "Hello.app" } }
 *    }
 *
 *  One folder for both systems: what "macos" or "gnustep" says overrides the
 *  rest on that system ("run" key by key), as VS Code's launch.json has
 *  "osx" and "linux".
 *
 *  What the folder doesn't say is its scheme's to say (UDScheme: the one
 *  chosen among its build systems', UDBuildSystem, every one that builds
 *  the folder), and its tests its test runners' (UDTestRunner). UDCodeKit knows none of them: extension bundles bring
 *  them (UDExtension's projects part), as VS Code's extensions bring task
 *  providers, debuggers and test controllers — UDCode's CFamily: GNUstep
 *  make, Makefile.apple, Xcode, make, CMake; XCTest, CTest, GoogleTest;
 *  lldb-dap, gdb; clangd's flags. The existing tools are used, never
 *  reimplemented.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

/* UDCodeKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef UDCODEKIT_EXPORT
#define UDCODEKIT_EXPORT FOUNDATION_EXPORT
#endif

NS_ASSUME_NONNULL_BEGIN

/// Posted when a project's settings change (set, or read again).
UDCODEKIT_EXPORT NSNotificationName const UDProjectSettingsDidChangeNotification;

@class UDBuildSystem, UDScheme, UDTestCatalog;

/// The system's key in the settings: "macos" or "gnustep".
UDCODEKIT_EXPORT NSString * const UDProjectPlatformKey;
/// The key of the schemes' own sections in the settings: "schemes".
UDCODEKIT_EXPORT NSString * const UDProjectSchemesKey;

/// The user defaults' key of the shell the user chose (Preferences): its path.
UDCODEKIT_EXPORT NSString * const UDShellDefaultsKey;

@interface UDProject : NSObject

/// The project of the folder at @a folderURL, its settings read (none, when
/// it has none yet).
- (instancetype)initWithFolderURL:(NSURL *)folderURL;
- (instancetype)init NS_UNAVAILABLE;

/// The folder, by its real path (links resolved).
@property (nonatomic, readonly, copy) NSURL *folderURL;
/// The folder's name.
@property (nonatomic, readonly, copy) NSString *name;
/// .udcode/settings.json in the folder.
@property (nonatomic, readonly, copy) NSURL *settingsURL;

/// What builds the folder: every UDBuildSystem that recognises it, as it is
/// now (each the same object while it still does), in their order.
@property (nonatomic, readonly, copy) NSArray<UDBuildSystem *> *buildSystems;
/// Their schemes, in their order.
@property (nonatomic, readonly, copy) NSArray<UDScheme *> *schemes;
/// The identifier of the scheme chosen (UDScheme -identifier); nil: none is.
@property (nonatomic, copy, nullable) NSString *preferredSchemeIdentifier;
/// The scheme in effect: the one chosen, else the first that runs
/// something, else the first; nil: nothing builds the folder.
@property (nonatomic, readonly, nullable) UDScheme *scheme;
/// The scheme's build system; nil: nothing builds the folder.
@property (nonatomic, readonly, nullable) UDBuildSystem *buildSystem;
/// Whether this machine has the tool @a name (UDToolLocator): what a build
/// system asks (with a Makefile and a CMakeLists.txt both, CFamily's builds
/// with the one this machine has the tool for).
- (BOOL)hasTool:(NSString *)name;
/// Whether the folder has @a path (relative to it).
- (BOOL)hasFile:(NSString *)path;
/// @a path relative to the folder, when in it.
- (NSString *)relativePath:(NSString *)path;

/// The settings as the folder has them (empty when it has none), both
/// systems' sections in them; and set: written to the folder, each value
/// that changed edited in its text (UDSettingsFile), the rest as it was.
@property (nonatomic, readonly, copy) NSDictionary *settings;
- (BOOL)setSettings:(NSDictionary *)settings error:(NSError **)error;
/// The value at @a path (keys, outermost first) of the folder's settings
/// set to @a value (nil: taken away), the rest of their text as it was.
- (BOOL)setSettingsValue:(nullable id)value atPath:(NSArray<NSString *> *)path error:(NSError **)error;
/// What the folder's settings say for @a scheme alone ("schemes": {
/// <its identifier>: { … } }), in effect over the rest when it is the scheme
/// chosen; empty when they say nothing.
- (NSDictionary *)settingsOfScheme:(UDScheme *)scheme;
/// @a settings written as @a scheme's (none: its section taken away).
- (BOOL)setSettings:(NSDictionary *)settings ofScheme:(UDScheme *)scheme error:(NSError **)error;
/// Reads them from the folder again (after another program changed them).
- (void)reloadSettings;

/// What the scheme says: its build and clean commands, what runs and how.
- (NSDictionary *)inferredSettings;
/// What the scheme runs, as the settings would name it (relative to the
/// folder when in it). Nil when nothing is.
@property (nonatomic, readonly, copy, nullable) NSString *inferredProgram;
/// What runs all the tests at once: the settings' "test", else the
/// scheme's, else its build system's (make check, ctest, xcodebuild test);
/// nil when nothing says.
@property (nonatomic, readonly, copy, nullable) NSString *testCommand;

/// Its tests: what the runners of its schemes' build systems (the chosen
/// scheme's first, those that only list tests last) and the extensions'
/// find, each suite with its runner; and the project's test command
/// (UDCommandTestRunner), run when no runner runs anything.
- (UDTestCatalog *)testCatalog;
/// The same, @a found told a copy of it each time a runner has added its
/// suites (on the thread this runs on: a window finds them in the background
/// and shows them as they come, as Xcode's Test navigator fills).
- (UDTestCatalog *)testCatalogAsFound:(nullable void (^)(UDTestCatalog *soFar))found;

/// @a argument as a shell reads it back, quoted when it has to be.
+ (NSString *)quotedArgument:(NSString *)argument;

/// The settings in effect on this system: what is inferred, under the
/// folder's, under its section for this system.
- (NSDictionary *)effectiveSettings;

// What the effective settings say.

/// The shell commands that build and clean it; nil when there is none.
@property (nonatomic, readonly, copy, nullable) NSString *buildCommand;
@property (nonatomic, readonly, copy, nullable) NSString *cleanCommand;
/// The program Run runs (an absolute path): the settings', else the
/// scheme's; nil when there is none.
@property (nonatomic, readonly, copy, nullable) NSString *runProgram;
/// Its arguments, split as a shell splits words ("two words" kept whole).
@property (nonatomic, readonly, copy) NSArray<NSString *> *runArguments;
/// Where it runs: the folder, unless set.
@property (nonatomic, readonly, copy) NSString *runDirectory;
/// What its environment adds.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *runEnvironment;
/// "lldb", "gdb", or the adapter's command; nil: the system's (UDToolLocator).
@property (nonatomic, readonly, nullable) id debugger;
/// The shell its build, clean and test commands and its terminal run in:
/// the settings' "shell" when this machine has it (one for Windows leaves
/// macOS and Linux as they are), else the user's; nil: the system's (UDShell).
@property (nonatomic, readonly, copy, nullable) NSString *shell;
/// The shell the user chose (UDShellDefaultsKey) when this machine has it;
/// nil: the system's.
+ (nullable NSString *)userShell;
/// A language server's command set for language mode @a identifier, nil when none is.
- (nullable NSArray<NSString *> *)languageServerCommandForIdentifier:(NSString *)identifier;

/// The environment the build and the program run in: the machine's (an
/// AppImage's own left out), PATH with the folders tools are found in (its
/// shell's among them: MSYS2's on Windows), what
/// the extensions add (CFamily's, GNUstep's on GNUstep), what the settings
/// add.
- (NSDictionary<NSString *, NSString *> *)buildEnvironment;
/// A tool's path on the build's PATH (GNUstep's tools among them).
- (nullable NSString *)pathOfToolOnBuildPath:(NSString *)name;
/// What @a tool says (standard output and error) with @a arguments, in the
/// folder and the build's environment; given up after @a seconds.
- (nullable NSString *)outputOf:(NSString *)tool arguments:(NSArray<NSString *> *)arguments timeout:(NSTimeInterval)seconds;

/// The initializationOptions of a language server started with @a command
/// (clangd's fallbackFlags, from CFamily): the extensions'; nil: none.
- (nullable NSDictionary *)initializationOptionsForLanguageServer:(NSArray<NSString *> *)command;

/// A command line's words: split at white space, a quoted one kept whole.
+ (NSArray<NSString *> *)argumentsOfCommandLine:(NSString *)line;

@end

NS_ASSUME_NONNULL_END
