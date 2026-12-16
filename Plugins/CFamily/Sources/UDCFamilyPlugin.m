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

@implementation UDCFamilyPlugin {
    /// Each window's Xcode groups navigator.
    NSMapTable<id, UDXcodeGroupsNavigator *> *_navigators;
}

- (void)extensionDidLoad:(NSBundle *)bundle {
}

- (void)extensionWillUnload:(NSBundle *)bundle {
    _navigators = nil;
}

- (nullable NSViewController *)navigatorViewControllerForWorkbench:(id<UDWorkbench>)workbench {
    UDXcodeGroupsNavigator *navigator = [UDXcodeGroupsNavigator navigatorOfWorkbench:workbench];
    if (!navigator) return nil;
    if (!_navigators) _navigators = [NSMapTable weakToStrongObjectsMapTable];
    [_navigators setObject:navigator forKey:workbench];
    return navigator.treeView;
}

/// A folder, as Xcode's project navigator's segment shows one.
- (NSImage *)navigatorImage {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
    [image lockFocus];
    [[NSColor colorWithCalibratedWhite:0.3 alpha:1] setStroke];
    NSBezierPath *folder = [NSBezierPath bezierPath];
    folder.lineWidth = 1.2;
    [folder moveToPoint:NSMakePoint(1.5, 3)];
    [folder lineToPoint:NSMakePoint(1.5, 13)];
    [folder lineToPoint:NSMakePoint(6, 13)];
    [folder lineToPoint:NSMakePoint(7.5, 11.5)];
    [folder lineToPoint:NSMakePoint(14.5, 11.5)];
    [folder lineToPoint:NSMakePoint(14.5, 3)];
    [folder closePath];
    [folder moveToPoint:NSMakePoint(1.5, 9.5)];
    [folder lineToPoint:NSMakePoint(14.5, 9.5)];
    [folder stroke];
    [image unlockFocus];
    image.template = YES;
    return image;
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
#ifdef GNUSTEP
    // each file's own, as make compiles it (-fobjc-arc, its -I's)
    if ([project.buildSystem isKindOfClass:[UDGNUstepMakeBuildSystem class]]) {
        NSDictionary *commands = ((UDGNUstepMakeBuildSystem *)project.buildSystem).compileCommands;
        if (commands.count) options[@"compilationDatabaseChanges"] = commands;
    }
#endif
    return options;
}

+ (NSArray<NSString *> *)fallbackCompileFlagsForProject:(UDProject *)project {
    NSMutableArray<NSString *> *flags = [NSMutableArray array];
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
