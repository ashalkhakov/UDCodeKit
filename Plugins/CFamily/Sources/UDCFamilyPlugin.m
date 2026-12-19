/*---------------------------------------------------------------------------------------------
 *  UDCFamilyPlugin.m
 *--------------------------------------------------------------------------------------------*/

#import "UDCFamilyPlugin.h"
#import "UDGNUstepMakeBuildSystem.h"
#import "UDMakeBuildSystem.h"
#import "UDXcodeBuildSystem.h"
#import "UDCMakeBuildSystem.h"
#import "UDGoogleTestRunner.h"
#import "UDXCTestSourcesRunner.h"
#import "UDXCTestBundleRunner.h"
#import "UDCFamilyDebuggers.h"
#import "UDXcodeGroupsNavigator.h"

@implementation UDCFamilyPlugin

- (void)extensionDidLoad:(NSBundle *)bundle {
}

- (void)extensionWillUnload:(NSBundle *)bundle {
}

- (nullable id<UDProjectNavigator>)projectNavigatorForWorkbench:(id<UDWorkbench>)workbench {
    return [UDXcodeGroupsNavigator navigatorOfWorkbench:workbench];
}

- (const void *)languageFuncForIdentifier:(NSString *)identifier {
    return NULL;
}

- (NSArray<Class> *)buildSystemClasses {
#if defined(GNUSTEP) && defined(_WIN32)
    // buildtool runs its commands through cmd.exe, which its quoting isn't for
    return @[ [UDGNUstepMakeBuildSystem class], [UDMakeBuildSystem class], [UDCMakeBuildSystem class] ];
#elif defined(GNUSTEP)
    return @[ [UDGNUstepMakeBuildSystem class], [UDXcodeBuildSystem class], [UDMakeBuildSystem class], [UDCMakeBuildSystem class] ];
#else
    return @[ [UDAppleMakeBuildSystem class], [UDXcodeBuildSystem class], [UDMakeBuildSystem class], [UDCMakeBuildSystem class] ];
#endif
}

- (NSArray<Class> *)debuggerClasses {
    // lldb-dap (Xcode's, MSYS2's, a distribution's), which reads an
    // Objective-C object's ivars where its runtime put them: gdb takes each
    // to be at offset 0, as clang's debug information says of a non-fragile
    // ivar. gdb where there is no lldb-dap.
    return @[ [UDLLDBDebugger class], [UDGDBDebugger class] ];
}

/// The sources' XCTest cases and test executables (TestMate's way), where no
/// build system of ours has its say on them (ours name their own runners).
- (NSArray<UDTestRunner *> *)testRunnersForProject:(UDProject *)project {
    for (Class mine in [self buildSystemClasses]) {
        if ([project.buildSystem isKindOfClass:mine]) return @[];
    }
    return @[ [[UDXCTestSourcesRunner alloc] initWithProject:project], [[UDGoogleTestRunner alloc] initWithProject:project] ];
}

- (NSDictionary<NSString *, NSString *> *)environmentForProject:(UDProject *)project {
#ifdef GNUSTEP
    // GNUstep's, as GNUstep.sh sets it (a desktop doesn't run it): make finds
    // its makefiles, and what is built its libraries; xctest, as buildtool
    // test and xctest.make's check run it, prints Apple's output, which the
    // test catalog reads
    NSDictionary<NSString *, NSString *> *environment = [UDGNUstepMakeBuildSystem environmentForShell:project.shell];
    if (environment[@"XCTEST_FLAGS"]) return environment;
    for (NSString *folder in [environment[@"PATH"] componentsSeparatedByString:UDPathListSeparator()]) {
        NSString *xctest = folder.length ? UDExecutableAtPath([folder stringByAppendingPathComponent:@"xctest"]) : nil;
        if (!xctest) continue;
        NSArray<NSString *> *output = [UDXCTestBundleRunner appleOutputArgumentsOfXCTest:xctest];
        if (!output.count) break;
        NSMutableDictionary *withFlags = [environment mutableCopy];
        withFlags[@"XCTEST_FLAGS"] = [output componentsJoinedByString:@" "];
        return withFlags;
    }
    return environment;
#else
    return nil;
#endif
}

- (NSDictionary *)initializationOptionsForLanguageServer:(NSArray<NSString *> *)command project:(UDProject *)project {
    if (![[command.firstObject lastPathComponent] hasPrefix:@"clangd"]) return nil;
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    options[@"fallbackFlags"] = [UDCFamilyPlugin fallbackCompileFlagsForProject:project];
    // each file's own, as the build compiles it (-fobjc-arc, its -I's)
    UDBuildSystem *compiling = [UDCFamilyPlugin compilingBuildSystemOfProject:project];
    NSDictionary *commands = [compiling respondsToSelector:@selector(compileCommands)]
                           ? [(UDXcodeBuildSystem *)compiling compileCommands] : nil;
    if (commands.count) options[@"compilationDatabaseChanges"] = commands;
    return options;
}

+ (BOOL)_buildSystemSaysHowFilesCompile:(UDBuildSystem *)system {
#ifdef GNUSTEP
    if ([system isKindOfClass:[UDGNUstepMakeBuildSystem class]]) return YES;
#endif
    return [system isKindOfClass:[UDXcodeBuildSystem class]];
}

+ (nullable UDBuildSystem *)compilingBuildSystemOfProject:(UDProject *)project {
    UDBuildSystem *chosen = project.buildSystem;
    if ([self _buildSystemSaysHowFilesCompile:chosen]) return chosen;
    for (UDBuildSystem *system in project.buildSystems) {
        if ([self _buildSystemSaysHowFilesCompile:system]) return system;
    }
    return nil;
}

+ (NSArray<NSString *> *)fallbackCompileFlagsForProject:(UDProject *)project {
    NSMutableArray<NSString *> *flags = [NSMutableArray array];
    UDBuildSystem *compiling = [self compilingBuildSystemOfProject:project];
    NSArray<NSString *> *target = [compiling isKindOfClass:[UDXcodeBuildSystem class]]
                                ? ((UDXcodeBuildSystem *)compiling).fallbackFlags : nil;
    if (target.count) return target;
#ifdef GNUSTEP
    [flags addObjectsFromArray:[UDGNUstepMakeBuildSystem compileFlagsForShell:project.shell]];
#else
    NSString *sdk = [UDToolLocator outputOf:@"/usr/bin/xcrun" arguments:@[ @"--show-sdk-path" ]];
    if (sdk.length) [flags addObjectsFromArray:@[ @"-isysroot", sdk ]];
#endif
    [flags addObject:[@"-I" stringByAppendingString:project.folderURL.path]];
    return flags;
}

@end
