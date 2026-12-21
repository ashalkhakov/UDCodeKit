/*---------------------------------------------------------------------------------------------
 *  UDProject.m
 *--------------------------------------------------------------------------------------------*/

#import "UDProject.h"
#import "UDPaths.h"
#import "UDToolLocator.h"
#import "UDTasks.h"
#import "UDSettingsFile.h"
#import "UDTests.h"
#import "UDBuildSystem.h"
#import "UDScheme.h"
#import "UDTestRunner.h"
#import "UDCommandTestRunner.h"
#import "UDLanguageModeRegistry.h"
#import "UDExtension.h"
#import <UDCodeKit/UDShell.h>
#import <LSPKit/LSPKit.h>
#include <limits.h>
#include <stdlib.h>

NSNotificationName const UDProjectSettingsDidChangeNotification = @"UDProjectSettingsDidChangeNotification";

NSString * const UDShellDefaultsKey = @"UDShell";
NSString * const UDProjectSchemesKey = @"schemes";

#ifdef GNUSTEP
NSString * const UDProjectPlatformKey = @"gnustep";
#else
NSString * const UDProjectPlatformKey = @"macos";
#endif

@implementation UDProject {
    NSDictionary *_settings;
    NSArray<UDBuildSystem *> *_buildSystems;
}

- (instancetype)initWithFolderURL:(NSURL *)folderURL {
    if (!(self = [super init])) return nil;
    // its real path: what a compiler records in its debug information, and
    // so what a debugger's breakpoints are matched against (a folder opened
    // through a link, or macOS's /var, would match nothing)
    _folderURL = [NSURL fileURLWithPath:UDRealPath(folderURL.URLByStandardizingPath.path) isDirectory:YES];
    _settingsURL = [[_folderURL URLByAppendingPathComponent:@".udcode"] URLByAppendingPathComponent:@"settings.json"];
    [self _readSettings];
    return self;
}

- (NSString *)name {
    return _folderURL.lastPathComponent;
}

// ---------------------------------------------------------------------------
// MARK: - Settings
// ---------------------------------------------------------------------------

- (void)_readSettings {
    _settings = [[UDSettingsFile alloc] initWithURL:_settingsURL].settings;
}

- (NSDictionary *)settings {
    return _settings;
}

- (void)reloadSettings {
    [self _readSettings];
    [[NSNotificationCenter defaultCenter] postNotificationName:UDProjectSettingsDidChangeNotification object:self];
}

- (BOOL)setSettings:(NSDictionary *)settings error:(NSError **)error {
    if (![[[UDSettingsFile alloc] initWithURL:_settingsURL] setSettings:settings ?: @{} error:error]) return NO;
    [self reloadSettings];
    return YES;
}

- (BOOL)setSettingsValue:(id)value atPath:(NSArray<NSString *> *)path error:(NSError **)error {
    if (![[[UDSettingsFile alloc] initWithURL:_settingsURL] setValue:value atPath:path error:error]) return NO;
    [self reloadSettings];
    return YES;
}

/// @a over on top of @a under; "run" and "languageServers" merged key by key.
static NSDictionary *UDMergedSettings(NSDictionary *under, NSDictionary *over) {
    NSMutableDictionary *merged = [under mutableCopy];
    for (NSString *key in over) {
        id value = over[key];
        if (([key isEqualToString:@"run"] || [key isEqualToString:@"languageServers"])
            && [value isKindOfClass:[NSDictionary class]] && [merged[key] isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *inner = [merged[key] mutableCopy];
            [inner addEntriesFromDictionary:value];
            merged[key] = inner;
        } else {
            merged[key] = value;
        }
    }
    return merged;
}

- (NSDictionary *)effectiveSettings {
    NSMutableDictionary *mine = [_settings mutableCopy];
    NSDictionary *platform = [mine[UDProjectPlatformKey] isKindOfClass:[NSDictionary class]] ? mine[UDProjectPlatformKey] : @{};
    [mine removeObjectsForKeys:@[ @"macos", @"gnustep", UDProjectSchemesKey ]];
    UDScheme *scheme = self.scheme;
    NSDictionary *its = scheme ? [self settingsOfScheme:scheme] : @{};
    return UDMergedSettings(UDMergedSettings(UDMergedSettings([self inferredSettings], mine), platform), its);
}

- (NSDictionary *)settingsOfScheme:(UDScheme *)scheme {
    NSDictionary *schemes = [_settings[UDProjectSchemesKey] isKindOfClass:[NSDictionary class]] ? _settings[UDProjectSchemesKey] : nil;
    id its = schemes[scheme.identifier];
    return [its isKindOfClass:[NSDictionary class]] ? its : @{};
}

- (BOOL)setSettings:(NSDictionary *)settings ofScheme:(UDScheme *)scheme error:(NSError **)error {
    NSDictionary *schemes = [_settings[UDProjectSchemesKey] isKindOfClass:[NSDictionary class]] ? _settings[UDProjectSchemesKey] : @{};
    BOOL alone = schemes.count == 0 || (schemes.count == 1 && schemes[scheme.identifier]);
    if (!settings.count && alone) return [self setSettingsValue:nil atPath:@[ UDProjectSchemesKey ] error:error];
    return [self setSettingsValue:settings.count ? settings : nil atPath:@[ UDProjectSchemesKey, scheme.identifier ] error:error];
}

// ---------------------------------------------------------------------------
// MARK: - What the folder suggests: its build system's to say
// ---------------------------------------------------------------------------

static NSString *UDStringOrNil(id value);

- (BOOL)hasFile:(NSString *)path {
    return [[NSFileManager defaultManager] fileExistsAtPath:[_folderURL.path stringByAppendingPathComponent:path]];
}

- (BOOL)hasTool:(NSString *)name {
    return [UDToolLocator pathOfTool:name] != nil;
}

- (NSString *)relativePath:(NSString *)path {
    NSString *folder = [_folderURL.path stringByAppendingString:@"/"];
    return [path hasPrefix:folder] ? [path substringFromIndex:folder.length] : path;
}

- (NSArray<UDBuildSystem *> *)buildSystems {
    // what the folder has now: each made before while it still builds it
    // (what it asked its tool is kept); a build system's thread asks too
    @synchronized (self) {
        NSMutableArray<UDBuildSystem *> *systems = [NSMutableArray array];
        for (Class kind in [UDBuildSystem classesBuilding:self]) {
            UDBuildSystem *made = nil;
            for (UDBuildSystem *system in _buildSystems) {
                if ([system isMemberOfClass:kind]) made = system;
            }
            [systems addObject:made ?: [[kind alloc] initWithProject:self]];
        }
        _buildSystems = systems;
        return systems;
    }
}

- (NSArray<UDScheme *> *)schemes {
    NSMutableArray<UDScheme *> *schemes = [NSMutableArray array];
    for (UDBuildSystem *system in self.buildSystems) [schemes addObjectsFromArray:system.schemes ?: @[]];
    return schemes;
}

- (UDScheme *)scheme {
    NSArray<UDScheme *> *schemes = self.schemes;
    for (UDScheme *scheme in schemes) {
        if ([scheme.identifier isEqualToString:_preferredSchemeIdentifier]) return scheme;
    }
    for (UDScheme *scheme in schemes) {
        if (scheme.runs) return scheme;
    }
    return schemes.firstObject;
}

- (UDBuildSystem *)buildSystem {
    return self.scheme.buildSystem;
}

- (NSDictionary *)inferredSettings {
    return self.scheme.settings ?: @{};
}

- (NSString *)inferredProgram {
    // shown as the settings would say it: relative to the folder when in it
    NSString *program = self.scheme.program;
    return program ? [self relativePath:program] : nil;
}

- (NSString *)testCommand {
    return UDStringOrNil(self.effectiveSettings[@"test"]) ?: self.buildSystem.testCommand;
}

- (UDTestCatalog *)testCatalog {
    return [self testCatalogAsFound:nil];
}

- (UDTestCatalog *)testCatalogAsFound:(void (^)(UDTestCatalog *))found {
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    NSMutableArray<UDTestRunner *> *runners = [NSMutableArray array];
    // every build system's of its schemes, as VS Code's test controllers are all there
    // whatever is launched: the chosen scheme's first
    NSMutableArray<UDBuildSystem *> *systems = [NSMutableArray array];
    if (self.buildSystem) [systems addObject:self.buildSystem];
    for (UDScheme *scheme in self.schemes) {
        if (scheme.buildSystem && [systems indexOfObjectIdenticalTo:scheme.buildSystem] == NSNotFound) [systems addObject:scheme.buildSystem];
    }
    for (UDBuildSystem *system in systems) [runners addObjectsFromArray:system.testRunners ?: @[]];
    for (id<UDExtension> extension in [UDLanguageModeRegistry sharedRegistry].extensions) {
        if ([extension respondsToSelector:@selector(testRunnersForProject:)]) {
            [runners addObjectsFromArray:[extension testRunnersForProject:self] ?: @[]];
        }
    }
    // those that run their tests before those that only list them
    NSIndexSet *listing = [runners indexesOfObjectsPassingTest:^BOOL(UDTestRunner *runner, NSUInteger index, BOOL *stop) { return runner.listsOnly; }];
    NSArray *listers = [runners objectsAtIndexes:listing];
    [runners removeObjectsAtIndexes:listing];
    [runners addObjectsFromArray:listers];
    [runners addObject:[[UDCommandTestRunner alloc] initWithProject:self]];
    catalog.runners = runners;
    for (UDTestRunner *runner in runners) {
        NSUInteger before = catalog.allTests.count;
        [runner addTestsToCatalog:catalog];
        if (found && catalog.allTests.count != before) found([catalog copy]);
    }
    return catalog;
}

+ (NSString *)quotedArgument:(NSString *)argument {
    if ([argument rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@" \t'\"$\\"]].location == NSNotFound) {
        return argument;
    }
    return [NSString stringWithFormat:@"'%@'", [argument stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]];
}

- (NSString *)outputOf:(NSString *)tool arguments:(NSArray<NSString *> *)arguments timeout:(NSTimeInterval)seconds {
    NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createFileAtPath:file contents:nil attributes:nil];
    NSFileHandle *output = [NSFileHandle fileHandleForWritingAtPath:file];
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = tool;
    task.arguments = arguments;
    task.currentDirectoryPath = _folderURL.path;
    task.environment = [self buildEnvironment];
    task.standardOutput = output;
    task.standardError = output;
    task.standardInput = [NSFileHandle fileHandleWithNullDevice];
    @try {
        [task launch];
    } @catch (NSException *exception) {
        [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
        return nil;
    }
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (task.isRunning && deadline.timeIntervalSinceNow > 0) [NSThread sleepForTimeInterval:0.02];
    if (task.isRunning) [task terminate];
    [output closeFile];
    NSString *text = [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:file error:NULL];
    return text;
}

// ---------------------------------------------------------------------------
// MARK: - The settings in effect
// ---------------------------------------------------------------------------

static NSString *UDStringOrNil(id value) {
    return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

- (NSString *)buildCommand { return UDStringOrNil(self.effectiveSettings[@"build"]); }
- (NSString *)cleanCommand { return UDStringOrNil(self.effectiveSettings[@"clean"]); }

- (NSDictionary *)_run {
    id run = self.effectiveSettings[@"run"];
    return [run isKindOfClass:[NSDictionary class]] ? run : @{};
}

/// A path in the settings: relative to the folder unless absolute (~ expanded).
- (NSString *)_absolutePath:(NSString *)path {
    path = path.stringByExpandingTildeInPath;
    if (!path.isAbsolutePath) path = [_folderURL.path stringByAppendingPathComponent:path];
    return path.stringByStandardizingPath;
}

- (NSString *)runProgram {
    // the settings', else what the scheme's build makes (an Xcode scheme's)
    NSString *program = UDStringOrNil(self._run[@"program"]) ?: self.scheme.program;
    if (!program) return nil;
    program = [self _absolutePath:program];
    // an application: its executable, which a debugger runs
    if ([program.pathExtension isEqualToString:@"app"]) {
        NSString *executable = [NSBundle bundleWithPath:program].executablePath;
        if (executable) return executable;
#ifdef GNUSTEP
        return [program stringByAppendingPathComponent:program.lastPathComponent.stringByDeletingPathExtension];
#else
        return [[program stringByAppendingPathComponent:@"Contents/MacOS"]
                stringByAppendingPathComponent:program.lastPathComponent.stringByDeletingPathExtension];
#endif
    }
    return program;
}

- (NSArray<NSString *> *)runArguments {
    id arguments = self._run[@"arguments"];
    if ([arguments isKindOfClass:[NSArray class]]) return arguments;
    return [UDProject argumentsOfCommandLine:UDStringOrNil(arguments) ?: @""];
}

- (NSString *)runDirectory {
    NSString *directory = UDStringOrNil(self._run[@"directory"]);
    return directory ? [self _absolutePath:directory] : _folderURL.path;
}

- (NSDictionary<NSString *, NSString *> *)runEnvironment {
    id environment = self._run[@"environment"];
    return [environment isKindOfClass:[NSDictionary class]] ? environment : @{};
}

- (id)debugger {
    id debugger = self.effectiveSettings[@"debugger"];
    if ([debugger isKindOfClass:[NSArray class]] && [debugger count] > 0) return debugger;
    return UDStringOrNil(debugger);
}

/// A shell at @a path (~ expanded), when this machine has it.
static NSString *UDShellAt(id path) {
    NSString *shell = [UDStringOrNil(path) stringByExpandingTildeInPath];
    return shell && [[NSFileManager defaultManager] isExecutableFileAtPath:shell] ? shell : nil;
}

+ (NSString *)userShell {
    return UDShellAt([[NSUserDefaults standardUserDefaults] stringForKey:UDShellDefaultsKey]);
}

- (NSString *)shell {
    return UDShellAt(self.effectiveSettings[@"shell"]) ?: [UDProject userShell];
}

- (NSArray<NSString *> *)languageServerCommandForIdentifier:(NSString *)identifier {
    id servers = self.effectiveSettings[@"languageServers"];
    id command = [servers isKindOfClass:[NSDictionary class]] ? servers[identifier] : nil;
    if ([command isKindOfClass:[NSString class]]) command = [UDProject argumentsOfCommandLine:command];
    return [command isKindOfClass:[NSArray class]] && [command count] > 0 ? command : nil;
}

// ---------------------------------------------------------------------------
// MARK: - The environment
// ---------------------------------------------------------------------------

- (NSDictionary<NSString *, NSString *> *)buildEnvironment {
    NSMutableDictionary *environment = [[LSPTransport hostEnvironment] mutableCopy];
    // the extensions' (GNUstep's, as GNUstep.sh sets it, which a desktop doesn't run)
    for (id<UDExtension> extension in [UDLanguageModeRegistry sharedRegistry].extensions) {
        if ([extension respondsToSelector:@selector(environmentForProject:)]) {
            [environment addEntriesFromDictionary:[extension environmentForProject:self] ?: @{}];
        }
    }
    // an app started from a desktop, the Dock or the Start menu has a short
    // PATH: the folders the tools are found in (its shell's, MSYS2's on
    // Windows; Homebrew's), so the shell finds them too
    NSMutableArray<NSString *> *path = [[environment[@"PATH"] ?: @"" componentsSeparatedByString:UDPathListSeparator()] mutableCopy];
    [path removeObject:@""];
    for (NSString *folder in [UDShellToolFolders(self.shell) arrayByAddingObjectsFromArray:[UDToolLocator searchedFolders]]) {
        if (![path containsObject:folder] && [[NSFileManager defaultManager] fileExistsAtPath:folder]) [path addObject:folder];
    }
    environment[@"PATH"] = [path componentsJoinedByString:UDPathListSeparator()];
    [environment addEntriesFromDictionary:self.runEnvironment];
    return environment;
}

- (NSString *)pathOfToolOnBuildPath:(NSString *)name {
    for (NSString *folder in [self.buildEnvironment[@"PATH"] componentsSeparatedByString:UDPathListSeparator()]) {
        NSString *found = folder.length ? UDExecutableAtPath([folder stringByAppendingPathComponent:name]) : nil;
        if (found) return found;
    }
    return [UDToolLocator pathOfTool:name];
}

- (NSDictionary *)initializationOptionsForLanguageServer:(NSArray<NSString *> *)command {
    NSMutableDictionary *options = nil;
    for (id<UDExtension> extension in [UDLanguageModeRegistry sharedRegistry].extensions) {
        if (![extension respondsToSelector:@selector(initializationOptionsForLanguageServer:project:)]) continue;
        NSDictionary *its = [extension initializationOptionsForLanguageServer:command project:self];
        if (its.count) {
            if (!options) options = [NSMutableDictionary dictionary];
            [options addEntriesFromDictionary:its];
        }
    }
    return options;
}

+ (NSArray<NSString *> *)argumentsOfCommandLine:(NSString *)line {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSMutableString *word = nil;
    unichar quote = 0;
    for (NSUInteger i = 0; i < line.length; i++) {
        unichar c = [line characterAtIndex:i];
        if (quote != 0) {
            if (c == quote) quote = 0;
            else [word appendFormat:@"%C", c];
        } else if (c == '"' || c == '\'') {
            quote = c;
            if (word == nil) word = [NSMutableString string];
        } else if (c == ' ' || c == '\t' || c == '\n') {
            if (word != nil) [words addObject:word];
            word = nil;
        } else {
            if (word == nil) word = [NSMutableString string];
            [word appendFormat:@"%C", c];
        }
    }
    if (word != nil) [words addObject:word];
    return words;
}

@end
