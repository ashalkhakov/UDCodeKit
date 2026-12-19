/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeBuildSystem.h"
#import "UDXcodeTestRunner.h"
#import "UDXcodeGroups.h"
#import "UDGNUstepMakeBuildSystem.h"
#import <XCode/XCScheme.h>
#import <XCode/PBXCoder.h>
#import <XCode/PBXContainer.h>
#import <XCode/PBXProject.h>
#import <XCode/PBXTarget.h>
#import <XCode/XCConfigurationList.h>
#import <XCode/XCBuildConfiguration.h>
#if __has_include(<sys/utsname.h>)
#include <sys/utsname.h>
#endif

@implementation UDXcodeScheme {
    NSString *_program;
    BOOL _programAsked;
}

- (instancetype)initWithScheme:(XCScheme *)scheme buildSystem:(UDXcodeBuildSystem *)buildSystem settings:(NSDictionary *)settings {
    if ((self = [super initWithName:scheme.name buildSystem:buildSystem settings:settings])) _xcodeScheme = scheme;
    return self;
}

- (NSString *)program {
    @synchronized (self) {
        if (!_programAsked) {
            _programAsked = YES;
            _program = [(UDXcodeBuildSystem *)self.buildSystem productOfScheme:self];
        }
        return _program;
    }
}

- (BOOL)runs {
    return _xcodeScheme.runnable != nil || _xcodeScheme.runnablePath.length > 0;
}

/// Its file's document and launch action, read; nil when it has no file or
/// the file has no launch action.
- (nullable NSXMLElement *)_launchActionIn:(NSXMLDocument *__autoreleasing *)document error:(NSError **)error {
    NSString *path = _xcodeScheme.filename;
    NSData *data = path ? [NSData dataWithContentsOfFile:path options:0 error:error] : nil;
    if (!data) return nil;
    NSXMLDocument *read = [[NSXMLDocument alloc] initWithData:data options:NSXMLNodePreserveAll error:error];
    NSXMLElement *launch = [read.rootElement elementsForName:@"LaunchAction"].firstObject;
    if (!launch) return nil;
    *document = read;
    return launch;
}

static BOOL UDXcodeEnabled(NSXMLElement *element) {
    return ![[[element attributeForName:@"isEnabled"] stringValue] isEqualToString:@"NO"];
}

- (UDSchemeRunOptions *)runOptions {
    NSXMLDocument *document = nil;
    NSXMLElement *launch = [self _launchActionIn:&document error:NULL];
    if (!launch) return [super runOptions];
    UDSchemeRunOptions *options = [[UDSchemeRunOptions alloc] init];
    options.keepsDisabledOptions = YES;
    options.executable = _xcodeScheme.runnable.buildableName ?: _xcodeScheme.runnablePath.lastPathComponent;
    for (NSXMLElement *list in [launch elementsForName:@"CommandLineArguments"]) {
        for (NSXMLElement *argument in [list elementsForName:@"CommandLineArgument"]) {
            [options.arguments addObject:[UDSchemeOption argument:[[argument attributeForName:@"argument"] stringValue] ?: @""
                                                          enabled:UDXcodeEnabled(argument)]];
        }
    }
    for (NSXMLElement *list in [launch elementsForName:@"EnvironmentVariables"]) {
        for (NSXMLElement *variable in [list elementsForName:@"EnvironmentVariable"]) {
            [options.environment addObject:[UDSchemeOption variable:[[variable attributeForName:@"key"] stringValue] ?: @""
                                                              value:[[variable attributeForName:@"value"] stringValue] ?: @""
                                                            enabled:UDXcodeEnabled(variable)]];
        }
    }
    return options;
}

/// The elements of @a text, where each is in it: its name, its range (start
/// tag to end tag), its parent's index (-1: none), in the order they start.
/// Comments, processing instructions, CDATA and quoted attribute values are
/// passed over.
static NSArray<NSDictionary *> *UDXcodeElementRanges(NSString *text) {
    NSMutableArray<NSMutableDictionary *> *elements = [NSMutableArray array];
    NSMutableArray<NSNumber *> *open = [NSMutableArray array];
    NSUInteger length = text.length;
    NSCharacterSet *nameEnd = [NSCharacterSet characterSetWithCharactersInString:@" \t\r\n/>"];
    for (NSUInteger i = 0; i < length; i++) {
        if ([text characterAtIndex:i] != '<') continue;
        NSRange rest = NSMakeRange(i, length - i);
        NSString *closing = nil;
        if ([[text substringWithRange:NSMakeRange(i, MIN(4, length - i))] isEqualToString:@"<!--"]) closing = @"-->";
        else if ([[text substringWithRange:NSMakeRange(i, MIN(9, length - i))] isEqualToString:@"<![CDATA["]) closing = @"]]>";
        else if (i + 1 < length && [text characterAtIndex:i + 1] == '?') closing = @"?>";
        else if (i + 1 < length && [text characterAtIndex:i + 1] == '!') closing = @">";
        if (closing) {
            NSRange found = [text rangeOfString:closing options:0 range:rest];
            if (found.location == NSNotFound) break;
            i = NSMaxRange(found) - 1;
            continue;
        }
        // a tag: to its '>', quoted values passed over
        NSUInteger j = i + 1;
        unichar quote = 0;
        for (; j < length; j++) {
            unichar c = [text characterAtIndex:j];
            if (quote) { if (c == quote) quote = 0; }
            else if (c == '"' || c == '\'') quote = c;
            else if (c == '>') break;
        }
        if (j >= length) break;
        BOOL end = [text characterAtIndex:i + 1] == '/';
        if (end) {
            if (open.count) {
                elements[open.lastObject.unsignedIntegerValue][@"end"] = @(j + 1);
                [open removeLastObject];
            }
        } else {
            NSUInteger nameStart = i + 1;
            NSRange stop = [text rangeOfCharacterFromSet:nameEnd options:0 range:NSMakeRange(nameStart, j + 1 - nameStart)];
            NSString *name = [text substringWithRange:NSMakeRange(nameStart, stop.location - nameStart)];
            NSMutableDictionary *element = [@{ @"name": name, @"start": @(i), @"end": @(j + 1),
                                               @"parent": open.count ? open.lastObject : @(-1) } mutableCopy];
            [elements addObject:element];
            if ([text characterAtIndex:j - 1] != '/') [open addObject:@(elements.count - 1)];
        }
        i = j;
    }
    NSMutableArray<NSDictionary *> *ranges = [NSMutableArray array];
    for (NSDictionary *element in elements) {
        NSUInteger start = [element[@"start"] unsignedIntegerValue];
        [ranges addObject:@{ @"name": element[@"name"], @"parent": element[@"parent"],
                             @"range": [NSValue valueWithRange:NSMakeRange(start, [element[@"end"] unsignedIntegerValue] - start)] }];
    }
    return ranges;
}

/// The blank space before @a location on its line; nil when something else is.
static NSString *UDXcodeIndentAt(NSString *text, NSUInteger location) {
    NSUInteger line = [text lineRangeForRange:NSMakeRange(location, 0)].location;
    NSString *before = [text substringWithRange:NSMakeRange(line, location - line)];
    return [before stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length ? nil : before;
}

/// @a text with @a launch's (an element's index in @a elements) list @a name
/// holding @a children: its text replaced, else added after the last of its
/// children named in @a after (as Xcode orders them), else taken away (its
/// line with it) when they are none. The list's markup is the XML
/// library's, each child on a line of its own, indented as its siblings.
static NSString *UDXcodeTextSettingList(NSString *text, NSUInteger launch, NSString *name, NSArray<NSXMLElement *> *children,
                                        NSArray<NSString *> *after) {
    NSArray<NSDictionary *> *elements = UDXcodeElementRanges(text);
    NSRange launchRange = [elements[launch][@"range"] rangeValue];
    NSDictionary *list = nil, *previous = nil, *first = nil;
    for (NSDictionary *element in elements) {
        if ([element[@"parent"] integerValue] != (NSInteger)launch) continue;
        if (!first) first = element;
        if ([element[@"name"] isEqualToString:name]) list = element;
        else if ([after containsObject:element[@"name"]]) previous = element;
    }
    NSString *outer = UDXcodeIndentAt(text, launchRange.location) ?: @"";
    NSString *indent = (first ? UDXcodeIndentAt(text, [first[@"range"] rangeValue].location) : nil) ?: [outer stringByAppendingString:@"   "];
    NSString *step = indent.length > outer.length ? [indent substringFromIndex:outer.length] : @"   ";
    if (!children.count) {
        if (!list) return text;
        NSRange range = [list[@"range"] rangeValue];
        NSString *before = UDXcodeIndentAt(text, range.location);
        if (before) {
            NSRange line = [text lineRangeForRange:range];
            if (line.location + before.length == range.location && NSMaxRange(range) <= NSMaxRange(line)) {
                NSString *after = [text substringWithRange:NSMakeRange(NSMaxRange(range), NSMaxRange(line) - NSMaxRange(range))];
                if (![after stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length) range = line;
            }
        }
        return [text stringByReplacingCharactersInRange:range withString:@""];
    }
    NSXMLElement *element = [NSXMLElement elementWithName:name];
    for (NSXMLElement *child in children) {
        [element addChild:[NSXMLNode textWithStringValue:[NSString stringWithFormat:@"\n%@%@", indent, step]]];
        [element addChild:child];
    }
    [element addChild:[NSXMLNode textWithStringValue:[@"\n" stringByAppendingString:indent]]];
    NSString *markup = [element XMLStringWithOptions:NSXMLNodeExpandEmptyElement];
    if (list) return [text stringByReplacingCharactersInRange:[list[@"range"] rangeValue] withString:markup];
    NSUInteger at = previous ? NSMaxRange([previous[@"range"] rangeValue])
                             : [text rangeOfString:@">" options:0 range:launchRange].location + 1;
    return [text stringByReplacingCharactersInRange:NSMakeRange(at, 0) withString:[NSString stringWithFormat:@"\n%@%@", indent, markup]];
}

- (BOOL)saveRunOptions:(UDSchemeRunOptions *)options error:(NSError **)error {
    NSString *path = _xcodeScheme.filename;
    if (!path) return [super saveRunOptions:options error:error];
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:error];
    if (!text) return NO;
    NSArray<NSDictionary *> *elements = UDXcodeElementRanges(text);
    NSUInteger launch = NSNotFound;
    for (NSUInteger index = 0; index < elements.count; index++) {
        NSInteger parent = [elements[index][@"parent"] integerValue];
        if (parent >= 0 && [elements[(NSUInteger)parent][@"parent"] integerValue] == -1
            && [elements[index][@"name"] isEqualToString:@"LaunchAction"]) {
            launch = index;
            break;
        }
    }
    if (launch == NSNotFound) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:@{ NSFilePathErrorKey: path }];
        return NO;
    }
    NSMutableArray<NSXMLElement *> *arguments = [NSMutableArray array];
    for (UDSchemeOption *option in options.arguments) {
        NSXMLElement *argument = [NSXMLElement elementWithName:@"CommandLineArgument"];
        [argument addAttribute:[NSXMLNode attributeWithName:@"argument" stringValue:option.value]];
        [argument addAttribute:[NSXMLNode attributeWithName:@"isEnabled" stringValue:option.enabled ? @"YES" : @"NO"]];
        [arguments addObject:argument];
    }
    NSMutableArray<NSXMLElement *> *variables = [NSMutableArray array];
    for (UDSchemeOption *option in options.environment) {
        NSXMLElement *variable = [NSXMLElement elementWithName:@"EnvironmentVariable"];
        [variable addAttribute:[NSXMLNode attributeWithName:@"key" stringValue:option.name ?: @""]];
        [variable addAttribute:[NSXMLNode attributeWithName:@"value" stringValue:option.value]];
        [variable addAttribute:[NSXMLNode attributeWithName:@"isEnabled" stringValue:option.enabled ? @"YES" : @"NO"]];
        [variables addObject:variable];
    }
    NSArray<NSString *> *runnables = @[ @"BuildableProductRunnable", @"PathRunnable", @"RemoteRunnable", @"MacroExpansion" ];
    NSString *edited = UDXcodeTextSettingList(text, launch, @"CommandLineArguments", arguments, runnables);
    edited = UDXcodeTextSettingList(edited, launch, @"EnvironmentVariables", variables, [runnables arrayByAddingObject:@"CommandLineArguments"]);
    if ([edited isEqualToString:text]) return YES;
    return [edited writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error];
}

@end

@implementation UDXcodeBuildSystem {
    NSCondition *_reading;
    NSDictionary<NSString *, NSDictionary *> *_compileCommands;
    NSArray<NSString *> *_fallbackFlags;
    NSArray<UDXcodeScheme *> *_schemes;
    NSString *_schemesSignature;
    NSMutableDictionary<NSString *, NSArray<NSDictionary *> *> *_testTargets;
}

- (instancetype)initWithProject:(UDProject *)project {
    if (!(self = [super initWithProject:project])) return nil;
    _reading = [[NSCondition alloc] init];
    _testTargets = [NSMutableDictionary dictionary];
    [NSThread detachNewThreadSelector:@selector(_readCompileCommands:) toTarget:self withObject:nil];
    return self;
}

+ (BOOL)buildsProject:(UDProject *)project {
    return [self containerURLOfProject:project] != nil;
}

/// The folder's files with @a extension, by name.
+ (NSArray<NSString *> *)_namesInFolder:(NSURL *)folder extension:(NSString *)extension {
    return [[[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder.path error:NULL]
             filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"pathExtension == %@", extension]]
            sortedArrayUsingSelector:@selector(compare:)];
}

+ (nullable NSURL *)projectURLOfProject:(UDProject *)project {
    NSString *name = [self _namesInFolder:project.folderURL extension:@"xcodeproj"].firstObject;
    return name ? [project.folderURL URLByAppendingPathComponent:name] : nil;
}

+ (nullable NSURL *)workspaceURLOfProject:(UDProject *)project {
    NSString *name = [self _namesInFolder:project.folderURL extension:@"xcworkspace"].firstObject;
    return name ? [project.folderURL URLByAppendingPathComponent:name] : nil;
}

+ (nullable NSURL *)containerURLOfProject:(UDProject *)project {
    return [self workspaceURLOfProject:project] ?: [self projectURLOfProject:project];
}

+ (NSString *)name {
    return @"Xcode";
}

/// xcodebuild's -project, when the folder has more than one: its first.
- (NSArray<NSString *> *)_projectArguments {
    NSArray<NSString *> *projects = [[self class] _namesInFolder:self.project.folderURL extension:@"xcodeproj"];
    return projects.count < 2 ? @[] : @[ @"-project", projects.firstObject ];
}

/// The workspace's -workspace, else the project's arguments.
- (NSArray<NSString *> *)_containerArguments {
    NSURL *workspace = [[self class] workspaceURLOfProject:self.project];
    return workspace ? @[ @"-workspace", workspace.lastPathComponent ] : [self _projectArguments];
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

+ (NSString *)destination {
    NSString *architecture = @"";
#if __has_include(<sys/utsname.h>)
    struct utsname machine;
    if (uname(&machine) == 0) architecture = @(machine.machine);
#endif
    return architecture.length ? [@"platform=macOS,arch=" stringByAppendingString:architecture] : @"platform=macOS";
}

- (NSArray<NSString *> *)argumentsOfScheme:(nullable XCScheme *)scheme configuration:(nullable NSString *)configuration {
    NSMutableArray<NSString *> *arguments = [NSMutableArray arrayWithObjects:@"-configuration", configuration ?: @"Debug", nil];
    [arguments addObjectsFromArray:[self _containerArguments]];
    if (scheme) [arguments addObjectsFromArray:@[ @"-scheme", scheme.name ]];
    // xcodebuild's own: this Mac, not a simulator nor every architecture
    if ([self.tool isEqualToString:@"xcodebuild"]) [arguments addObjectsFromArray:@[ @"-destination", [UDXcodeBuildSystem destination] ]];
    return arguments;
}

/// The tool with @a arguments, as a command line.
- (NSString *)_commandWithArguments:(NSArray<NSString *> *)arguments {
    NSMutableArray<NSString *> *words = [NSMutableArray arrayWithObject:self.tool];
    for (NSString *argument in arguments) [words addObject:[UDProject quotedArgument:argument]];
    return [words componentsJoinedByString:@" "];
}

// ---------------------------------------------------------------------------
// MARK: - Its schemes
// ---------------------------------------------------------------------------

/// @a value with Xcode's macros for the project's folder ($(PROJECT_DIR),
/// $(SRCROOT), $(SOURCE_ROOT)) put in as @a folder.
static NSString *UDExpandedFolderMacros(NSString *value, NSString *folder) {
    for (NSString *name in @[ @"PROJECT_DIR", @"SRCROOT", @"SOURCE_ROOT" ]) {
        for (NSString *form in @[ @"$(%@)", @"${%@}" ]) {
            value = [value stringByReplacingOccurrencesOfString:[NSString stringWithFormat:form, name] withString:folder];
        }
    }
    return value;
}

/// The folder of the project whose target @a scheme runs (else builds first).
+ (NSString *)_projectFolderOfScheme:(XCScheme *)scheme {
    XCBuildableReference *reference = scheme.runnable ?: scheme.buildReferences.firstObject;
    NSString *project = [reference projectPathInDirectory:scheme.directory];
    return UDRealPath(project ? project.stringByDeletingLastPathComponent : scheme.directory);
}

+ (NSDictionary *)settingsOfScheme:(XCScheme *)scheme build:(NSString *)build clean:(NSString *)clean test:(NSString *)test {
    NSString *folder = [self _projectFolderOfScheme:scheme];
    NSMutableArray<NSString *> *arguments = [NSMutableArray array];
    for (NSString *argument in scheme.launchArguments) {
        [arguments addObjectsFromArray:[UDProject argumentsOfCommandLine:UDExpandedFolderMacros(argument, folder)]];
    }
    NSMutableDictionary<NSString *, NSString *> *environment = [NSMutableDictionary dictionary];
    for (NSString *key in scheme.launchEnvironment) environment[key] = UDExpandedFolderMacros(scheme.launchEnvironment[key], folder);
    NSMutableDictionary *run = [NSMutableDictionary dictionary];
    if (arguments.count) run[@"arguments"] = arguments;
    if (environment.count) run[@"environment"] = environment;
    if (scheme.workingDirectory.length) run[@"directory"] = UDExpandedFolderMacros(scheme.workingDirectory, folder);
    NSMutableDictionary *settings = [@{ @"build": build, @"clean": clean, @"test": test } mutableCopy];
    if (run.count) settings[@"run"] = run;
    return settings;
}

/// The settings of the project at @a path's target @a name in @a configuration,
/// over the project's; read once for each project.
- (NSDictionary *)_settingsOfTarget:(NSString *)name inProjectAtPath:(NSString *)path configuration:(NSString *)configuration
                            projects:(NSMutableDictionary<NSString *, id> *)projects {
    if (!path) return @{};
    if (!projects[path]) {
        PBXCoder *coder = [[PBXCoder alloc] initForReadingProjectFile:path];
        projects[path] = [[coder unarchive] rootObject] ?: [NSNull null];
    }
    PBXProject *project = projects[path] == [NSNull null] ? nil : projects[path];
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    XCConfigurationList *list = project.buildConfigurationList;
    [settings addEntriesFromDictionary:([list configurationWithName:configuration] ?: list.defaultConfiguration).buildSettings ?: @{}];
    for (PBXTarget *target in project.targets) {
        if (![target.name isEqualToString:name]) continue;
        list = target.buildConfigurationList;
        [settings addEntriesFromDictionary:([list configurationWithName:configuration] ?: list.defaultConfiguration).buildSettings ?: @{}];
    }
    return settings;
}

+ (BOOL)settingsBuildForThisMachine:(NSDictionary *)settings {
    NSString *sdk = [settings[@"SDKROOT"] isKindOfClass:[NSString class]] ? settings[@"SDKROOT"] : @"";
    if (!sdk.length || [sdk hasPrefix:@"macosx"]) return YES;
    if (![sdk isEqualToString:@"auto"]) return NO;
    NSString *platforms = [settings[@"SUPPORTED_PLATFORMS"] isKindOfClass:[NSString class]] ? settings[@"SUPPORTED_PLATFORMS"] : @"";
    return !platforms.length || [[platforms componentsSeparatedByString:@" "] containsObject:@"macosx"];
}

/// Whether @a scheme builds for this machine: its runnable's (else its
/// first target's) settings do.
- (BOOL)_isLocalScheme:(XCScheme *)scheme projects:(NSMutableDictionary<NSString *, id> *)projects {
    XCBuildableReference *reference = scheme.runnable ?: scheme.buildReferences.firstObject;
    if (!reference.blueprintName) return YES;
    NSDictionary *settings = [self _settingsOfTarget:reference.blueprintName inProjectAtPath:[reference projectPathInDirectory:scheme.directory]
                                       configuration:scheme.launchConfiguration ?: @"Debug" projects:projects];
    return [UDXcodeBuildSystem settingsBuildForThisMachine:settings];
}

/// What the schemes are read from, as it is now: the folder's projects and
/// workspaces, their scheme files and project files, each with its date.
- (NSString *)_schemesSignature {
    NSMutableString *signature = [NSMutableString string];
    NSFileManager *files = [NSFileManager defaultManager];
    NSURL *folder = self.project.folderURL;
    NSArray *containers = [[[self class] _namesInFolder:folder extension:@"xcworkspace"]
                           arrayByAddingObjectsFromArray:[[self class] _namesInFolder:folder extension:@"xcodeproj"]];
    for (NSString *name in containers) {
        NSString *container = [folder.path stringByAppendingPathComponent:name];
        [signature appendFormat:@"%@\n", name];
        for (NSString *path in [files enumeratorAtPath:container]) {
            NSString *last = path.lastPathComponent;
            if (![last.pathExtension isEqualToString:@"xcscheme"] && ![last isEqualToString:@"project.pbxproj"]
                && ![last isEqualToString:@"contents.xcworkspacedata"]) continue;
            NSDate *date = [files attributesOfItemAtPath:[container stringByAppendingPathComponent:path] error:NULL].fileModificationDate;
            [signature appendFormat:@"%@ %f\n", path, date.timeIntervalSinceReferenceDate];
        }
    }
    return signature;
}

- (NSArray<UDScheme *> *)schemes {
    NSString *signature = [self _schemesSignature];
    @synchronized (self) {
        if (!_schemes || ![_schemesSignature isEqualToString:signature]) {
            _schemesSignature = signature;
            [_testTargets removeAllObjects];
            NSURL *container = [[self class] containerURLOfProject:self.project];
            NSMutableArray<UDXcodeScheme *> *schemes = [NSMutableArray array];
            NSMutableDictionary *projects = [NSMutableDictionary dictionary];
            for (XCScheme *scheme in container ? [XCScheme schemesInContainer:container.path] : @[]) {
                if (![self _isLocalScheme:scheme projects:projects]) continue;
                NSString *launch = scheme.launchConfiguration ?: @"Debug";
                NSString *command = [self _commandWithArguments:[self argumentsOfScheme:scheme configuration:launch]];
                NSString *test = [self _commandWithArguments:[self argumentsOfScheme:scheme configuration:scheme.testConfiguration ?: launch]];
                NSDictionary *settings = [UDXcodeBuildSystem settingsOfScheme:scheme
                                                                        build:[command stringByAppendingString:@" build"]
                                                                        clean:[command stringByAppendingString:@" clean"]
                                                                         test:[test stringByAppendingString:@" test"]];
                [schemes addObject:[[UDXcodeScheme alloc] initWithScheme:scheme buildSystem:self settings:settings]];
            }
            // none read: the project or workspace, as the tool builds it without one
            if (!schemes.count && container) {
                [schemes addObject:[[UDXcodeScheme alloc] initWithName:container.lastPathComponent.stringByDeletingPathExtension
                                                           buildSystem:self settings:[self _settingsWithoutScheme]]];
            }
            _schemes = schemes;
        }
        return _schemes;
    }
}

/// The first of its schemes that runs something, else its first.
- (nullable UDXcodeScheme *)_defaultScheme {
    NSArray<UDScheme *> *schemes = self.schemes;
    for (UDScheme *scheme in schemes) {
        if (scheme.runs) return (UDXcodeScheme *)scheme;
    }
    return (UDXcodeScheme *)schemes.firstObject;
}

- (nullable UDXcodeScheme *)currentScheme {
    UDScheme *chosen = self.project.scheme;
    return chosen.buildSystem == self ? (UDXcodeScheme *)chosen : [self _defaultScheme];
}

- (NSString *)scheme {
    return self.currentScheme.name;
}

- (NSDictionary *)_settingsWithoutScheme {
    NSString *command = [self _commandWithArguments:[self argumentsOfScheme:nil configuration:@"Debug"]];
    return @{ @"build": [command stringByAppendingString:@" build"], @"clean": [command stringByAppendingString:@" clean"],
              @"test": [command stringByAppendingString:@" test"] };
}

- (NSDictionary *)inferredSettings {
    return self.currentScheme.settings ?: [self _settingsWithoutScheme];
}

- (NSString *)toolCommand {
    XCScheme *scheme = self.currentScheme.xcodeScheme;
    return [self _commandWithArguments:[self argumentsOfScheme:scheme configuration:scheme.testConfiguration ?: scheme.launchConfiguration]];
}

- (NSString *)testCommand {
    return self.inferredSettings[@"test"];
}

- (NSArray<UDTestRunner *> *)testRunners {
    return @[ [[UDXcodeTestRunner alloc] initWithBuildSystem:self] ];
}

// ---------------------------------------------------------------------------
// MARK: - What the tool says
// ---------------------------------------------------------------------------

- (NSString *)productOfScheme:(UDXcodeScheme *)scheme {
    XCScheme *its = scheme.xcodeScheme;
    if (its.runnablePath.length) return UDExpandedFolderMacros(its.runnablePath, [UDXcodeBuildSystem _projectFolderOfScheme:its]);
    NSString *tool = its.runnable ? [self _toolPath] : nil;
    if (!tool) return nil;
    NSArray *arguments = [[self argumentsOfScheme:its configuration:its.launchConfiguration] arrayByAddingObject:@"-showBuildSettings"];
    NSString *output = [self.project outputOf:tool arguments:arguments timeout:120];
    return output ? [UDXcodeBuildSystem productOfBuildSettings:output target:its.runnable.blueprintName] : nil;
}

+ (NSString *)productOfBuildSettings:(NSString *)output target:(NSString *)name {
    NSArray<NSDictionary *> *targets = [self targetsOfBuildSettings:output];
    for (NSDictionary *target in targets) {
        if (name && ![target[@"TARGET_NAME"] isEqualToString:name]) continue;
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

+ (NSArray<NSDictionary *> *)targetsOfSchemeSettings:(NSString *)scheme allTargetsSettings:(NSString *)all {
    NSMutableArray<NSDictionary *> *targets = [[self targetsOfBuildSettings:scheme] mutableCopy];
    NSSet *named = [NSSet setWithArray:[targets valueForKey:@"TARGET_NAME"]];
    NSString *products = targets.firstObject[@"BUILT_PRODUCTS_DIR"];
    for (NSDictionary *target in [self targetsOfBuildSettings:all]) {
        if ([named containsObject:target[@"TARGET_NAME"]]) continue;
        NSMutableDictionary *settings = [target mutableCopy];
        if (products.length) settings[@"BUILT_PRODUCTS_DIR"] = products;
        [targets addObject:settings];
    }
    return targets;
}

- (NSArray<NSDictionary *> *)testTargets {
    XCScheme *scheme = self.currentScheme.xcodeScheme;
    NSString *key = scheme.name ?: @"";
    @synchronized (self) {
        if (_testTargets[key]) return _testTargets[key];
    }
    NSString *tool = [self _toolPath];
    NSMutableArray<NSDictionary *> *targets = [NSMutableArray array];
    if (tool && (scheme || !self.testsNeedScheme)) {
        // the test action's settings: its test targets (the build action's leave them out)
        NSArray *arguments = [[self argumentsOfScheme:scheme configuration:scheme.testConfiguration ?: scheme.launchConfiguration]
                              arrayByAddingObjectsFromArray:@[ @"-showBuildSettings", @"test" ]];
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
    }
    @synchronized (self) {
        _testTargets[key] = targets;
    }
    return targets;
}

- (NSSet<NSString *> *)testSources {
    XCScheme *scheme = self.currentScheme.xcodeScheme;
    if (!scheme) return nil;
    NSMutableOrderedSet<NSString *> *projects = [NSMutableOrderedSet orderedSet];
    NSURL *own = [[self class] projectURLOfProject:self.project];
    if (own) [projects addObject:own.path];
    for (XCBuildableReference *reference in [scheme.buildReferences arrayByAddingObjectsFromArray:scheme.runnable ? @[ scheme.runnable ] : @[]]) {
        NSString *path = [reference projectPathInDirectory:scheme.directory];
        if (path) [projects addObject:path];
    }
    NSMutableDictionary<NSString *, NSDictionary *> *targets = [NSMutableDictionary dictionary];
    for (NSString *path in projects) {
        NSDictionary *sources = [UDXcodeGroups groupsOfProjectAtURL:[NSURL fileURLWithPath:path]].sourcesOfTargets;
        for (NSString *name in sources) if (!targets[name]) targets[name] = sources[name];
    }
    NSMutableSet<NSString *> *paths = [NSMutableSet set];
    for (NSString *name in scheme.testTargetNames) {
        if (!targets[name]) return nil;
        for (NSString *source in targets[name]) [paths addObject:UDRealPath(source)];
    }
    return paths;
}

- (NSDictionary *)testTargetOfSource:(NSString *)path {
    NSString *folder = self.project.folderURL.path;
    NSArray<NSString *> *folders = [path hasPrefix:[folder stringByAppendingString:@"/"]]
                                 ? [[path substringFromIndex:folder.length + 1] stringByDeletingLastPathComponent].pathComponents : @[];
    NSArray<NSDictionary *> *targets = self.testTargets;
    for (NSDictionary *target in targets) {
        if ([folders containsObject:target[@"name"]]) return target;
    }
    return targets.firstObject;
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
            NSMutableArray *arguments = [@[ @"-configuration", @"Debug" ] mutableCopy];
            [arguments addObjectsFromArray:[self _projectArguments]];
            [arguments addObject:@"-showBuildSettings"];
            if ([self.tool isEqualToString:@"xcodebuild"]) [arguments addObject:@"-alltargets"];
            NSString *output = [project outputOf:tool arguments:arguments timeout:120] ?: @"";
            XCScheme *scheme = [self _defaultScheme].xcodeScheme;
            // the scheme's build and test actions: its test targets in the products folder it builds them in
            NSArray *actions = [self.tool isEqualToString:@"xcodebuild"] ? @[ @"-showBuildSettings", @"build", @"test" ] : @[ @"-showBuildSettings" ];
            NSString *schemeSettings = scheme ? [project outputOf:tool arguments:[[self argumentsOfScheme:scheme configuration:scheme.launchConfiguration]
                                                                                   arrayByAddingObjectsFromArray:actions] timeout:120] : nil;
#ifdef GNUSTEP
            NSArray *base = [UDGNUstepMakeBuildSystem compileFlagsForShell:project.shell];
#else
            NSArray *base = @[];
#endif
            NSArray<NSDictionary *> *targets = [UDXcodeBuildSystem targetsOfSchemeSettings:schemeSettings ?: @"" allTargetsSettings:output];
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
    for (NSString *path in UDSettingWords(settings, @"SYSTEM_FRAMEWORK_SEARCH_PATHS"))
        [flags addObjectsFromArray:@[ @"-iframework", UDSearchFolder(path, folder) ]];
    NSString *prefix = settings[@"GCC_PREFIX_HEADER"];
    if (prefix.length && [prefix rangeOfString:@"$("].location == NSNotFound)
        [flags addObjectsFromArray:@[ @"-include", UDSearchFolder(prefix, folder) ]];
    NSString *products = settings[@"BUILT_PRODUCTS_DIR"];
    if (products.isAbsolutePath) {
        [flags addObject:[@"-I" stringByAppendingString:[UDRealPath(products) stringByAppendingPathComponent:@"include"]]];
        [flags addObject:[@"-F" stringByAppendingString:UDRealPath(products)]];
    }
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

