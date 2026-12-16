/*---------------------------------------------------------------------------------------------
 *  UDXcodeBuildSystem.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeBuildSystem.h"
#import "UDXcodeTestRunner.h"

@implementation UDXcodeBuildSystem {
    NSString *_product;
    BOOL _productAsked;
    NSString *_scheme;
    NSArray<NSDictionary *> *_testTargets;
    BOOL _testsAsked;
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

@end
