/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.h
 *
 *  An Xcode project's build, by xcodebuild, or on GNUstep libs-xcode's
 *  buildtool (xcodebuild's options): Debug, as Xcode's Run builds it (what a
 *  debugger can follow), -project when the folder has more than one. What
 *  runs, its scheme and its test targets are what the tool says, asked once
 *  (-showBuildSettings; -list; the test action's settings). buildtool lists
 *  only the schemes a project has files for; without one, its test action
 *  runs every unit-test target.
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

@end

NS_ASSUME_NONNULL_END
