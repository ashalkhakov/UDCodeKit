/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeBuildSystem.h"
#import "UDXcodeTestRunner.h"
#import "UDXcodeGroups.h"
#import "UDGNUstepMakeBuildSystem.h"

@implementation UDXcodeBuildSystem {
    NSCondition *_reading;
    NSDictionary<NSString *, NSDictionary *> *_compileCommands;
    NSArray<NSString *> *_fallbackFlags;
    NSString *_product;
    BOOL _productAsked;
    NSString *_scheme;
    NSArray<NSDictionary *> *_testTargets;
    BOOL _testsAsked;
}

- (instancetype)initWithProject:(UDProject *)project {
    if (!(self = [super initWithProject:project])) return nil;
    _reading = [[NSCondition alloc] init];
    [NSThread detachNewThreadSelector:@selector(_readCompileCommands:) toTarget:self withObject:nil];
    return self;
}

+ (BOOL)buildsProject:(UDProject *)project {
    return [self projectURLOfProject:project] != nil;
}

/// The folder's .xcodeproj files, by name.
+ (NSArray<NSString *> *)_projectNamesInFolder:(NSURL *)folder {
    return [[[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder.path error:NULL]
             filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"pathExtension == 'xcodeproj'"]]
            sortedArrayUsingSelector:@selector(compare:)];
}

+ (nullable NSURL *)projectURLOfProject:(UDProject *)project {
    NSString *name = [self _projectNamesInFolder:project.folderURL].firstObject;
    return name ? [project.folderURL URLByAppendingPathComponent:name] : nil;
}

+ (NSString *)name {
    return @"Xcode";
}

/// The project to build, when the folder has more than one: its first.
- (nullable NSString *)_projectName {
    NSArray<NSString *> *projects = [[self class] _projectNamesInFolder:self.project.folderURL];
    return projects.count < 2 ? nil : projects.firstObject;
}

/// xcodebuild's -project, as arguments and as a command line's.
- (NSArray<NSString *> *)_projectArguments {
    NSString *name = [self _projectName];
    return name ? @[ @"-project", name ] : @[];
}

- (NSString *)_projectArgument {
    NSString *name = [self _projectName];
    return name ? [@" -project " stringByAppendingString:[UDProject quotedArgument:name]] : @"";
}

- (NSString *)tool {
#ifdef GNUSTEP
    return @"buildtool";
#else
    return @"xcodebuild";
#endif
}

- (BOOL)testsNeedScheme {
    return [self.tool isEqualToString:@"xcodebuild"];
}

- (nullable NSString *)_toolPath {
    return [self.project pathOfToolOnBuildPath:self.tool];
}

- (NSString *)_debugCommand {
    return [[self.tool stringByAppendingString:@" -configuration Debug"] stringByAppendingString:[self _projectArgument]];
}

- (NSDictionary *)inferredSettings {
    NSString *command = [self _debugCommand];
    return @{ @"build": [command stringByAppendingString:@" build"],
              @"clean": [command stringByAppendingString:@" clean"] };
}

- (NSString *)toolCommand {
    NSString *command = [self _debugCommand];
    NSString *scheme = self.scheme;
    return scheme ? [command stringByAppendingFormat:@" -scheme %@", [UDProject quotedArgument:scheme]] : command;
}

- (NSString *)testCommand {
    return [self.toolCommand stringByAppendingString:@" test"];
}

- (NSArray<UDTestRunner *> *)testRunners {
    return @[ [[UDXcodeTestRunner alloc] initWithBuildSystem:self] ];
}

// ---------------------------------------------------------------------------
// MARK: - What the tool says
// ---------------------------------------------------------------------------

/// What the Debug build makes to run (its first application or tool).
- (NSString *)product {
    if (_productAsked) return _product;
    _productAsked = YES;
    NSString *tool = [self _toolPath];
    NSArray *arguments = [[self _projectArguments] arrayByAddingObjectsFromArray:@[ @"-configuration", @"Debug", @"-showBuildSettings" ]];
    NSString *output = tool ? [self.project outputOf:tool arguments:arguments timeout:120] : nil;
    _product = output ? [UDXcodeBuildSystem productOfBuildSettings:output] : nil;
    return _product;
}

+ (NSString *)productOfBuildSettings:(NSString *)output {
    for (NSDictionary *target in [self targetsOfBuildSettings:output]) {
        BOOL runnable = [target[@"PRODUCT_TYPE"] isEqualToString:@"com.apple.product-type.application"] ||
                        [target[@"PRODUCT_TYPE"] isEqualToString:@"com.apple.product-type.tool"];
        if (runnable && [target[@"TARGET_BUILD_DIR"] length] && [target[@"FULL_PRODUCT_NAME"] length]) {
            return [target[@"TARGET_BUILD_DIR"] stringByAppendingPathComponent:target[@"FULL_PRODUCT_NAME"]];
        }
    }
    return nil;
}

+ (NSArray<NSDictionary *> *)targetsOfBuildSettings:(NSString *)output {
    // "Build settings for action build and target Name:", then "    KEY = value" lines
    NSMutableArray<NSDictionary *> *targets = [NSMutableArray array];
    NSMutableDictionary *settings = nil;
    NSString *prefix = @"Build settings for action ";
    for (NSString *line in [output componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:prefix]) {
            NSRange target = [line rangeOfString:@" and target "];
            NSString *name = target.location == NSNotFound ? @"" : [line substringFromIndex:NSMaxRange(target)];
            if ([name hasSuffix:@":"]) name = [name substringToIndex:name.length - 1];
            settings = [NSMutableDictionary dictionaryWithObject:name forKey:@"TARGET_NAME"];
            [targets addObject:settings];
            continue;
        }
        NSRange equals = [line rangeOfString:@" = "];
        if (!settings || equals.location == NSNotFound) continue;
        NSString *key = [[line substringToIndex:equals.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (key.length && ![key containsString:@" "]) settings[key] = [line substringFromIndex:NSMaxRange(equals)];
    }
    return targets;
}

/// The scheme (-list's first) and its test targets, asked once.
- (void)_askForTests {
    if (_testsAsked) return;
    _testsAsked = YES;
    NSString *tool = [self _toolPath];
    if (!tool) return;
    NSArray<NSString *> *project = [self _projectArguments];
    NSString *list = [self.project outputOf:tool arguments:[project arrayByAddingObjectsFromArray:@[ @"-list", @"-json" ]] timeout:60];
    NSRange brace = [list rangeOfString:@"{"];
    id json = brace.location == NSNotFound ? nil
            : [NSJSONSerialization JSONObjectWithData:[[list substringFromIndex:brace.location] dataUsingEncoding:NSUTF8StringEncoding]
                                              options:0 error:NULL];
    NSArray *schemes = [json isKindOfClass:[NSDictionary class]] ? (json[@"project"] ?: json[@"workspace"])[@"schemes"] : nil;
    _scheme = [schemes isKindOfClass:[NSArray class]] ? schemes.firstObject : nil;
    if (!_scheme && self.testsNeedScheme) return;
    // the test action's settings: its test targets (the build action's leave them out)
    NSArray *scheme = _scheme ? @[ @"-scheme", _scheme ] : @[];
    NSArray *arguments = [[project arrayByAddingObjectsFromArray:scheme]
                          arrayByAddingObjectsFromArray:@[ @"-configuration", @"Debug", @"-showBuildSettings", @"test" ]];
    NSMutableArray<NSDictionary *> *targets = [NSMutableArray array];
    NSString *settings = [self.project outputOf:tool arguments:arguments timeout:120] ?: @"";
    for (NSDictionary *target in [UDXcodeBuildSystem targetsOfBuildSettings:settings]) {
        if (![target[@"PRODUCT_TYPE"] hasPrefix:@"com.apple.product-type.bundle.unit-test"] &&
            ![target[@"PRODUCT_TYPE"] hasPrefix:@"com.apple.product-type.bundle.ui-testing"]) continue;
        NSMutableDictionary *test = [@{ @"name": target[@"TARGET_NAME"] ?: @"" } mutableCopy];
        if (target[@"TARGET_BUILD_DIR"] && target[@"FULL_PRODUCT_NAME"]) {
            test[@"bundle"] = [target[@"TARGET_BUILD_DIR"] stringByAppendingPathComponent:target[@"FULL_PRODUCT_NAME"]];
        }
        if ([target[@"TEST_HOST"] length]) test[@"testHost"] = target[@"TEST_HOST"];
        [targets addObject:test];
    }
    _testTargets = targets;
}

- (NSString *)scheme {
    [self _askForTests];
    return _scheme;
}

- (NSArray<NSDictionary *> *)testTargets {
    [self _askForTests];
    return _testTargets ?: @[];
}

- (NSDictionary *)testTargetOfSource:(NSString *)path {
    NSString *folder = self.project.folderURL.path;
    NSArray<NSString *> *folders = [path hasPrefix:[folder stringByAppendingString:@"/"]]
                                 ? [[path substringFromIndex:folder.length + 1] stringByDeletingLastPathComponent].pathComponents : @[];
    for (NSDictionary *target in self.testTargets) {
        if ([folders containsObject:target[@"name"]]) return target;
    }
    return self.testTargets.firstObject;
}

// ---------------------------------------------------------------------------
// MARK: - How it compiles
// ---------------------------------------------------------------------------

- (void)_readCompileCommands:(id)unused {
    @autoreleasepool {
        NSDictionary *commands = @{};
        NSArray *fallback = @[];
        UDProject *project = self.project;
        NSURL *projectURL = project ? [UDXcodeBuildSystem projectURLOfProject:project] : nil;
        UDXcodeGroups *groups = projectURL ? [UDXcodeGroups groupsOfProjectAtURL:projectURL] : nil;
        NSString *tool = groups ? [self _toolPath] : nil;
        if (tool) {
            NSMutableArray *arguments = [[self _projectArguments] mutableCopy];
            [arguments addObjectsFromArray:@[ @"-configuration", @"Debug", @"-showBuildSettings" ]];
            if ([self.tool isEqualToString:@"xcodebuild"]) [arguments addObject:@"-alltargets"];
            NSString *output = [project outputOf:tool arguments:arguments timeout:120] ?: @"";
#ifdef GNUSTEP
            NSArray *base = [UDGNUstepMakeBuildSystem compileFlagsForShell:project.shell];
#else
            NSArray *base = @[];
#endif
            NSArray<NSDictionary *> *targets = [UDXcodeBuildSystem targetsOfBuildSettings:output];
            NSDictionary *sources = groups.sourcesOfTargets;
            NSArray *headerFolders = groups.headerFolders;
            NSString *folder = projectURL.path.stringByDeletingLastPathComponent;
            NSMutableDictionary *all = [[UDXcodeBuildSystem compileCommandsOfSources:sources targets:targets headerFolders:headerFolders
                                                                           baseFlags:base folder:folder] mutableCopy];
            for (NSDictionary *settings in targets) {
                if (![sources[settings[@"TARGET_NAME"] ?: @""] count]) continue;
                fallback = [UDXcodeBuildSystem flagsOfTarget:settings headerFolders:headerFolders baseFlags:base folder:folder];
                NSMutableOrderedSet *named = [NSMutableOrderedSet orderedSetWithArray:groups.headers];
                [named addObjectsFromArray:[UDXcodeBuildSystem headersInFolder:folder]];
                NSDictionary *headers = [UDXcodeBuildSystem compileCommandsOfHeaders:named.array flags:fallback
                                                                              folder:UDRealPath([settings[@"SRCROOT"] length] ? settings[@"SRCROOT"] : folder)
                                                                           cPlusPlus:[UDXcodeBuildSystem _compilesCPlusPlus:sources]];
                for (NSString *header in headers) if (!all[header]) all[header] = headers[header];
                break;
            }
            commands = all;
        }
        [_reading lock];
        _compileCommands = commands;
        _fallbackFlags = fallback;
        [_reading broadcast];
        [_reading unlock];
    }
}

/// What the background read found, waited for a while.
- (void)_waitForCompileCommands {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:20];
    [_reading lock];
    while (!_compileCommands && [_reading waitUntilDate:until]) {
    }
    [_reading unlock];
}

- (NSDictionary<NSString *, NSDictionary *> *)compileCommands {
    [self _waitForCompileCommands];
    [_reading lock];
    NSDictionary *commands = _compileCommands ?: @{};
    [_reading unlock];
    return commands;
}

- (NSArray<NSString *> *)fallbackFlags {
    [self _waitForCompileCommands];
    [_reading lock];
    NSArray *flags = _fallbackFlags ?: @[];
    [_reading unlock];
    return flags;
}

/// A setting's words, as the tool writes them (quoted when they have
/// spaces); without what it left unexpanded ($(inherited)).
static NSArray<NSString *> *UDSettingWords(NSDictionary *settings, NSString *key) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [UDProject argumentsOfCommandLine:settings[key] ?: @""]) {
        if (word.length && [word rangeOfString:@"$("].location == NSNotFound) [words addObject:word];
    }
    return words;
}

/// A search path's folder (a recursive one's, "Sources/**", is its top),
/// from @a folder when relative; its real path, as the editor names its
/// files (a header reached by two paths is two headers to a compiler).
static NSString *UDSearchFolder(NSString *word, NSString *folder) {
    if ([word hasSuffix:@"/**"]) word = [word substringToIndex:word.length - 3];
    return UDRealPath(word.isAbsolutePath ? word : [folder stringByAppendingPathComponent:word].stringByStandardizingPath);
}

/// The settings' flags for a file in C++ (@a cPlusPlus), Objective-C (@a objC) or C.
+ (NSArray<NSString *> *)_flagsOfSettings:(NSDictionary *)settings folder:(NSString *)folder
                                cPlusPlus:(BOOL)cPlusPlus objC:(BOOL)objC {
    NSMutableArray<NSString *> *flags = [NSMutableArray array];
    NSString *sdk = settings[@"SDKROOT"];
    if (sdk.isAbsolutePath) [flags addObjectsFromArray:@[ @"-isysroot", UDRealPath(sdk) ]];
    NSString *platform = settings[@"PLATFORM_NAME"];
    if ([platform isEqualToString:@"macosx"] && [settings[@"MACOSX_DEPLOYMENT_TARGET"] length])
        [flags addObject:[@"-mmacosx-version-min=" stringByAppendingString:settings[@"MACOSX_DEPLOYMENT_TARGET"]]];
    NSString *standard = settings[cPlusPlus ? @"CLANG_CXX_LANGUAGE_STANDARD" : @"GCC_C_LANGUAGE_STANDARD"];
    if (standard.length && ![standard isEqualToString:@"compiler-default"] && [standard rangeOfString:@"$("].location == NSNotFound)
        [flags addObject:[@"-std=" stringByAppendingString:standard]];
    if (objC && [settings[@"CLANG_ENABLE_OBJC_ARC"] isEqualToString:@"YES"]) [flags addObject:@"-fobjc-arc"];
    if ([settings[@"CLANG_ENABLE_MODULES"] isEqualToString:@"YES"]) [flags addObject:@"-fmodules"];
    for (NSString *definition in UDSettingWords(settings, @"GCC_PREPROCESSOR_DEFINITIONS"))
        [flags addObject:[@"-D" stringByAppendingString:definition]];
    for (NSString *path in UDSettingWords(settings, @"HEADER_SEARCH_PATHS"))
        [flags addObject:[@"-I" stringByAppendingString:UDSearchFolder(path, folder)]];
    for (NSString *path in UDSettingWords(settings, @"USER_HEADER_SEARCH_PATHS"))
        [flags addObjectsFromArray:@[ @"-iquote", UDSearchFolder(path, folder) ]];
    for (NSString *path in UDSettingWords(settings, @"SYSTEM_HEADER_SEARCH_PATHS"))
        [flags addObjectsFromArray:@[ @"-isystem", UDSearchFolder(path, folder) ]];
    for (NSString *path in UDSettingWords(settings, @"FRAMEWORK_SEARCH_PATHS"))
        [flags addObject:[@"-F" stringByAppendingString:UDSearchFolder(path, folder)]];
    NSString *prefix = settings[@"GCC_PREFIX_HEADER"];
    if (prefix.length && [prefix rangeOfString:@"$("].location == NSNotFound)
        [flags addObjectsFromArray:@[ @"-include", UDSearchFolder(prefix, folder) ]];
    [flags addObjectsFromArray:UDSettingWords(settings, cPlusPlus ? @"OTHER_CPLUSPLUSFLAGS" : @"OTHER_CFLAGS")];
    [flags addObjectsFromArray:UDSettingWords(settings, @"WARNING_CFLAGS")];
    return flags;
}

/// A file's flags in @a settings' target: @a baseFlags, the settings', the
/// header map's folders.
+ (NSArray<NSString *> *)_flagsOfTarget:(NSDictionary *)settings headerFolders:(NSArray<NSString *> *)headerFolders
                              baseFlags:(NSArray<NSString *> *)baseFlags folder:(NSString *)folder
                              cPlusPlus:(BOOL)cPlusPlus objC:(BOOL)objC {
    NSMutableArray<NSString *> *flags = [baseFlags mutableCopy];
    [flags addObjectsFromArray:[self _flagsOfSettings:settings folder:folder cPlusPlus:cPlusPlus objC:objC]];
    if (![settings[@"USE_HEADERMAP"] isEqualToString:@"NO"]) {
        for (NSString *headers in headerFolders) [flags addObjectsFromArray:@[ @"-iquote", UDRealPath(headers) ]];
    }
    return flags;
}

+ (NSArray<NSString *> *)flagsOfTarget:(NSDictionary *)settings headerFolders:(NSArray<NSString *> *)headerFolders
                             baseFlags:(NSArray<NSString *> *)baseFlags folder:(NSString *)folder {
    NSString *directory = UDRealPath([settings[@"SRCROOT"] length] ? settings[@"SRCROOT"] : folder);
    return [self _flagsOfTarget:settings headerFolders:headerFolders baseFlags:baseFlags folder:directory cPlusPlus:NO objC:YES];
}

+ (NSArray<NSString *> *)headersInFolder:(NSString *)folder {
    NSMutableArray<NSString *> *headers = [NSMutableArray array];
    NSSet *skipped = [NSSet setWithObjects:@"build", @"DerivedData", @"node_modules", nil];
    NSDirectoryEnumerator *walk = [[NSFileManager defaultManager] enumeratorAtURL:[NSURL fileURLWithPath:folder]
                                                       includingPropertiesForKeys:@[ NSURLIsDirectoryKey ]
                                                                          options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                     errorHandler:nil];
    for (NSURL *url in walk) {
        NSString *name = url.lastPathComponent;
        NSNumber *directory = nil;
        [url getResourceValue:&directory forKey:NSURLIsDirectoryKey error:NULL];
        if (directory.boolValue) {
            if ([skipped containsObject:name] || [@[ @"xcodeproj", @"xcworkspace", @"app", @"framework", @"bundle" ] containsObject:name.pathExtension])
                [walk skipDescendants];
            continue;
        }
        if ([@[ @"h", @"hh", @"hpp", @"hxx" ] containsObject:name.pathExtension]) [headers addObject:url.path];
    }
    return headers;
}

/// Whether any of @a sources is C++ (or Objective-C++).
+ (BOOL)_compilesCPlusPlus:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)sources {
    for (NSDictionary *files in sources.allValues) {
        for (NSString *path in files) {
            if ([@[ @"mm", @"cc", @"cpp", @"cxx", @"C", @"M" ] containsObject:path.pathExtension]) return YES;
        }
    }
    return NO;
}

+ (NSDictionary<NSString *, NSDictionary *> *)compileCommandsOfHeaders:(NSArray<NSString *> *)headers flags:(NSArray<NSString *> *)flags
                                                                folder:(NSString *)folder cPlusPlus:(BOOL)cPlusPlus {
    NSMutableDictionary<NSString *, NSDictionary *> *commands = [NSMutableDictionary dictionary];
    for (NSString *header in headers) {
        NSString *path = UDRealPath(header);
        NSMutableArray<NSString *> *command = [NSMutableArray arrayWithObject:cPlusPlus ? @"clang++" : @"clang"];
        [command addObjectsFromArray:flags];
        [command addObjectsFromArray:@[ @"-x", cPlusPlus ? @"objective-c++-header" : @"objective-c-header", @"-c", path ]];
        commands[path] = @{ @"workingDirectory": folder, @"compilationCommand": command };
    }
    return commands;
}

+ (NSDictionary<NSString *, NSDictionary *> *)compileCommandsOfSources:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)sources
                                                              targets:(NSArray<NSDictionary *> *)targets
                                                        headerFolders:(NSArray<NSString *> *)headerFolders
                                                            baseFlags:(NSArray<NSString *> *)baseFlags
                                                               folder:(NSString *)folder {
    NSMutableDictionary<NSString *, NSDictionary *> *commands = [NSMutableDictionary dictionary];
    for (NSDictionary *settings in targets) {
        NSDictionary<NSString *, NSString *> *files = sources[settings[@"TARGET_NAME"] ?: @""];
        if (!files.count) continue;
        NSString *directory = UDRealPath([settings[@"SRCROOT"] length] ? settings[@"SRCROOT"] : folder);
        for (NSString *source in [files.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *path = UDRealPath(source);
            if (commands[path]) continue;
            NSString *extension = path.pathExtension;
            BOOL cPlusPlus = [@[ @"mm", @"cc", @"cpp", @"cxx", @"C", @"M" ] containsObject:extension];
            BOOL objC = [@[ @"m", @"mm", @"M" ] containsObject:extension];
            NSMutableArray<NSString *> *command = [NSMutableArray arrayWithObject:cPlusPlus ? @"clang++" : @"clang"];
            [command addObjectsFromArray:[self _flagsOfTarget:settings headerFolders:headerFolders baseFlags:baseFlags
                                                       folder:directory cPlusPlus:cPlusPlus objC:objC]];
            [command addObjectsFromArray:[UDProject argumentsOfCommandLine:files[source]]];
            [command addObjectsFromArray:@[ @"-c", path ]];
            commands[path] = @{ @"workingDirectory": directory, @"compilationCommand": command };
        }
    }
    return commands;
}

@end

