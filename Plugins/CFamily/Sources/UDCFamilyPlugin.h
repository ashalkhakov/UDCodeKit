/*---------------------------------------------------------------------------------------------
 *  UDCFamilyPlugin.h
 *
 *  UDCode's C family: what VS Code's C/C++, CMake Tools, Makefile Tools and
 *  C++ TestMate extensions bring it, here one bundle's, with UDCodeKit's
 *  kinds of each:
 *
 *    build systems   GNUstep make (on GNUstep), Makefile.apple (on macOS),
 *                    Xcode (xcodebuild; on GNUstep libs-xcode's buildtool),
 *                    make, CMake
 *    test runners    XCTest bundles (GNUstep's xctest), Xcode's test
 *                    targets, CTest, GoogleTest executables (TestMate's way)
 *    debuggers       lldb-dap, gdb
 *    navigator       an .xcodeproj's groups, the project navigator's in
 *                    place of the files (UDXcodeGroupsNavigator.h)
 *    and             GNUstep's environment for a project's build, on GNUstep;
 *                    clangd's fallbackFlags (gnustep-config's, the SDK's)
 *
 *  No language modes: the grammar bundles have C's and Objective-C's.
 *--------------------------------------------------------------------------------------------*/

#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDCFamilyPlugin : NSObject <UDExtension>

/// What clangd compiles a file of @a project's with when nothing says how
/// it compiles (a header, a file no target or makefile builds): an Xcode
/// project's first target's flags (UDXcodeBuildSystem's fallbackFlags), else
/// GNUstep's Objective-C flags on GNUstep (gnustep-config --objc-flags) or
/// the SDK on macOS, and the folder's own headers.
+ (NSArray<NSString *> *)fallbackCompileFlagsForProject:(UDProject *)project;

/// The build system that says how @a project's files compile (Xcode's, and
/// GNUstep make's on GNUstep): the chosen scheme's, else the first of the
/// project's, so a scheme of another language's chosen (a web application
/// beside the server) leaves clangd as it was; nil: none does.
+ (nullable UDBuildSystem *)compilingBuildSystemOfProject:(UDProject *)project;

@end

NS_ASSUME_NONNULL_END
