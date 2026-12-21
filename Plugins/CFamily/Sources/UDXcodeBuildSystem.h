/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.h
 *
 *  An Xcode project's or workspace's build, by xcodebuild, or on GNUstep
 *  libs-xcode's buildtool (xcodebuild's options), as SweetPad's VS Code
 *  extension does it: a workspace in the folder over a project; its schemes
 *  as their .xcscheme files say (libs-xcode's XCScheme: the ones Xcode
 *  creates when there are none), read again when those files change,
 *  those that build for this Mac (iOS's left out); one named after the
 *  project when none can be read. Each builds, cleans and tests with -scheme, in its launch
 *  action's configuration (its test action's for tests), into DerivedData,
 *  for this Mac (-destination); it runs its launch action's runnable, which
 *  the scheme's -showBuildSettings place, with its arguments, environment
 *  and working directory. Its test targets are what the test action's
 *  settings say. How each source file compiles, for clangd, is its
 *  target's Debug settings: the first scheme that runs's, else
 *  -showBuildSettings of every target's.
 *--------------------------------------------------------------------------------------------*/

#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@class XCScheme, UDXcodeBuildSystem;

/// One of an Xcode project's schemes.
@interface UDXcodeScheme : UDScheme

- (instancetype)initWithScheme:(XCScheme *)scheme buildSystem:(UDXcodeBuildSystem *)buildSystem settings:(NSDictionary *)settings;
/// Its .xcscheme, as libs-xcode reads it.
@property (nonatomic, readonly) XCScheme *xcodeScheme;

/// Its Run options are its .xcscheme's launch action's, as Xcode's scheme
/// editor shows and writes them (CommandLineArguments, EnvironmentVariables,
/// each with its isEnabled), those turned off kept; a scheme no file holds
/// (one the tool makes up) has the folder settings' section as every scheme.
- (UDSchemeRunOptions *)runOptions;
- (BOOL)saveRunOptions:(UDSchemeRunOptions *)options error:(NSError **)error;

@end

@interface UDXcodeBuildSystem : UDBuildSystem

/// The .xcodeproj in @a project's folder: by name, the first; nil when it has none.
+ (nullable NSURL *)projectURLOfProject:(UDProject *)project;
/// The .xcworkspace in @a project's folder: by name, the first; nil when it has none.
+ (nullable NSURL *)workspaceURLOfProject:(UDProject *)project;
/// What builds: the workspace, else the project; nil: neither is there.
+ (nullable NSURL *)containerURLOfProject:(UDProject *)project;

/// What builds: xcodebuild; on GNUstep buildtool.
@property (nonatomic, readonly, copy) NSString *tool;
/// Whether the test action needs a scheme: xcodebuild's does.
@property (nonatomic, readonly) BOOL testsNeedScheme;
/// xcodebuild's -destination: this Mac, its architecture.
+ (NSString *)destination;
/// The tool's arguments for @a scheme (nil: none) in @a configuration (nil:
/// Debug): -configuration, -workspace (else -project when the folder has
/// more than one), -scheme, xcodebuild's -destination.
- (NSArray<NSString *> *)argumentsOfScheme:(nullable XCScheme *)scheme configuration:(nullable NSString *)configuration;
/// Whether a target of @a settings builds for this machine: its SDKROOT
/// is macOS's or says none, or (auto) its SUPPORTED_PLATFORMS have macOS's.
+ (BOOL)settingsBuildForThisMachine:(NSDictionary *)settings;
/// What @a scheme says as the settings would: @a build, @a clean and @a test;
/// "run": its launch action's arguments (each split as a shell splits
/// words), environment and working directory, the macros for the project's
/// folder put in.
+ (NSDictionary *)settingsOfScheme:(XCScheme *)scheme build:(NSString *)build clean:(NSString *)clean test:(NSString *)test;
/// The scheme in effect: the project's when it is one of these, else the
/// first that runs, else the first; nil: none.
@property (nonatomic, readonly, nullable) UDXcodeScheme *currentScheme;
/// Its name.
@property (nonatomic, readonly, copy, nullable) NSString *scheme;
/// What @a scheme runs: its PathRunnable's program, else where its
/// -showBuildSettings place its runnable's product; nil: nothing.
- (nullable NSString *)productOfScheme:(UDXcodeScheme *)scheme;
/// Its test targets: {name, bundle: where its .xctest is built, testHost: the app it runs in, if it does}.
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *testTargets;
/// The sources of the scheme's test targets (their real paths), as the
/// projects it builds name them; nil: not known (a test target none of
/// them has).
@property (nonatomic, readonly, copy, nullable) NSSet<NSString *> *testSources;
/// The test target a test source at @a path is in: the one a folder of its
/// path is named after (Xcode's layout: CalcTests/CalcTests.m), else the
/// first; nil when there is none.
- (nullable NSDictionary *)testTargetOfSource:(nullable NSString *)path;
/// The tool with the scheme's arguments (argumentsOfScheme:…), in its test
/// configuration: what its test actions follow.
@property (nonatomic, readonly, copy) NSString *toolCommand;

/// The product -showBuildSettings' output names: target @a name's (nil:
/// the first application's or tool's) TARGET_BUILD_DIR/FULL_PRODUCT_NAME.
+ (nullable NSString *)productOfBuildSettings:(NSString *)output target:(nullable NSString *)name;
/// Each target's settings in -showBuildSettings' output (TARGET_NAME its name).
+ (NSArray<NSDictionary *> *)targetsOfBuildSettings:(NSString *)output;
/// Each target's settings: the scheme's (@a scheme, its -showBuildSettings'
/// output), then the other targets' in @a all (-alltargets'), built where the
/// scheme builds (its first target's BUILT_PRODUCTS_DIR).
+ (NSArray<NSDictionary *> *)targetsOfSchemeSettings:(NSString *)scheme allTargetsSettings:(NSString *)all;

/// How each source file and header of the project compiles, as its
/// target's Debug settings say (a header, the project's or one in its
/// folder: as the first target that compiles any compiles its files): its path to its workingDirectory and compilationCommand,
/// as clangd's compilationDatabaseChanges take them. Read in the background
/// from when the build system is made; waited for a while; empty when the
/// tool says nothing.
@property (readonly, copy) NSDictionary<NSString *, NSDictionary *> *compileCommands;
/// The flags of a file no target compiles and the project does not name (a
/// folder reference's source): those of an Objective-C file of the first target that compiles
/// any, without the compiler; read and waited for with compileCommands.
@property (readonly, copy) NSArray<NSString *> *fallbackFlags;

/// The compile commands of @a sources ({target name: {source path: its own
/// flags}}) by @a targets' settings (targetsOfBuildSettings:), the first
/// target's for a file in several: the compiler, @a baseFlags, then the
/// settings' (the SDK, the language standards, ARC, modules, definitions,
/// header and framework search paths, the products' folder's include and
/// frameworks as Xcode adds them, the prefix header, other flags), each
/// of @a headerFolders searched as Xcode's header map finds headers by name,
/// and the file's own flags. Every path is its real path, as the editor
/// names its files: a header reached by two paths is two headers to a
/// compiler (an @interface defined twice).
/// An Objective-C file's flags in the target of @a settings, as
/// compileCommandsOfSources:… gives them, without the compiler, the file's
/// own flags and the file.
+ (NSArray<NSString *> *)flagsOfTarget:(NSDictionary *)settings headerFolders:(NSArray<NSString *> *)headerFolders
                             baseFlags:(NSArray<NSString *> *)baseFlags folder:(NSString *)folder;

/// The headers in @a folder and the folders under it, but hidden ones,
/// build output (build, DerivedData) and bundles.
+ (NSArray<NSString *> *)headersInFolder:(NSString *)folder;

/// The compile commands of @a headers: each with @a flags (flagsOfTarget:…),
/// as an Objective-C header, or Objective-C++ when the project compiles C++
/// (@a cPlusPlus), as Xcode compiles it in the files that import it, not as
/// clangd takes a header it has no command for (Objective-C++, where a
/// project's "Version" file is <version> to libc++ on a disk that ignores case).
+ (NSDictionary<NSString *, NSDictionary *> *)compileCommandsOfHeaders:(NSArray<NSString *> *)headers flags:(NSArray<NSString *> *)flags
                                                                folder:(NSString *)folder cPlusPlus:(BOOL)cPlusPlus;

+ (NSDictionary<NSString *, NSDictionary *> *)compileCommandsOfSources:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)sources
                                                              targets:(NSArray<NSDictionary *> *)targets
                                                        headerFolders:(NSArray<NSString *> *)headerFolders
                                                            baseFlags:(NSArray<NSString *> *)baseFlags
                                                               folder:(NSString *)folder;

@end

NS_ASSUME_NONNULL_END
