/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.h
 *
 *  An Xcode project's build, by xcodebuild, or on GNUstep libs-xcode's
 *  buildtool (xcodebuild's options): Debug, as Xcode's Run builds it (what a
 *  debugger can follow), -project when the folder has more than one. What
 *  runs, its scheme and its test targets are what the tool says, asked once
 *  (-showBuildSettings; -list; the test action's settings). buildtool lists
 *  only the schemes a project has files for; without one, its test action
 *  runs every unit-test target. How each source file compiles, for clangd,
 *  is its target's Debug settings (-showBuildSettings of every target).
 *--------------------------------------------------------------------------------------------*/

#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDXcodeBuildSystem : UDBuildSystem

/// The .xcodeproj in @a project's folder that builds: by name, the first;
/// nil when it has none.
+ (nullable NSURL *)projectURLOfProject:(UDProject *)project;

/// What builds: xcodebuild; on GNUstep buildtool.
@property (nonatomic, readonly, copy) NSString *tool;
/// Whether the test action needs a scheme: xcodebuild's does.
@property (nonatomic, readonly) BOOL testsNeedScheme;
/// The scheme: -list's first.
@property (nonatomic, readonly, copy, nullable) NSString *scheme;
/// Its test targets: {name, bundle: where its .xctest is built, testHost: the app it runs in, if it does}.
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *testTargets;
/// The test target a test source at @a path is in: the one a folder of its
/// path is named after (Xcode's layout: CalcTests/CalcTests.m), else the
/// first; nil when there is none.
- (nullable NSDictionary *)testTargetOfSource:(nullable NSString *)path;
/// The tool, Debug, with the project and the scheme (when there is one).
@property (nonatomic, readonly, copy) NSString *toolCommand;

/// The product -showBuildSettings' output names: the first application's or
/// tool's TARGET_BUILD_DIR/FULL_PRODUCT_NAME.
+ (nullable NSString *)productOfBuildSettings:(NSString *)output;
/// Each target's settings in -showBuildSettings' output (TARGET_NAME its name).
+ (NSArray<NSDictionary *> *)targetsOfBuildSettings:(NSString *)output;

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
/// header and framework search paths, the prefix header, other flags), each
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
