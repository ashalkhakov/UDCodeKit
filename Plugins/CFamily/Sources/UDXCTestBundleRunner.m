/*---------------------------------------------------------------------------------------------
 *  UDXCTestBundleRunner.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXCTestBundleRunner.h"
#import "UDXCTestSources.h"

@implementation UDXCTestBundleRunner {
    BOOL _only;
}

- (instancetype)initWithProject:(UDProject *)project bundle:(NSString *)bundle only:(BOOL)only {
    if ((self = [super initWithProject:project])) {
        _bundle = [bundle copy];
        _only = only;
    }
    return self;
}

- (void)addTestsToCatalog:(UDTestCatalog *)catalog {
    // the sources' test cases (read once for the catalog), those it runs
    [UDXCTestSources addTestsOfProject:self.project toCatalog:catalog];
    for (UDTestSuite *suite in catalog.suites) {
        if (!suite.runner && [self runsSuite:suite]) suite.runner = self;
    }
}

/// An XCTest case whose file is in the bundle's folder; any, the only bundle.
- (BOOL)runsSuite:(UDTestSuite *)suite {
    if (![suite.kind isEqualToString:UDTestKindXCTest]) return NO;
    if (_only) return YES;
    NSString *folder = [self.project.folderURL.path stringByAppendingPathComponent:_bundle.stringByDeletingLastPathComponent];
    return [suite.path hasPrefix:[folder stringByAppendingString:@"/"]];
}

+ (BOOL)xctest:(NSString *)xctest hasOption:(NSString *)option {
    static NSMutableDictionary<NSString *, NSNumber *> *has;
    if (!xctest.length) return NO;
    NSString *key = [NSString stringWithFormat:@"%@ %@", xctest, option];
    @synchronized (self) {
        if (!has) has = [NSMutableDictionary dictionary];
        if (!has[key]) {
            // its usage text is in it; running it would need its libraries' environment
            NSData *executable = [NSData dataWithContentsOfFile:xctest options:NSDataReadingMappedIfSafe error:NULL];
            NSData *name = [[option stringByAppendingString:@" "] dataUsingEncoding:NSUTF8StringEncoding];
            has[key] = @(executable && [executable rangeOfData:name options:0 range:NSMakeRange(0, executable.length)].location != NSNotFound);
        }
        return has[key].boolValue;
    }
}

+ (NSArray<NSString *> *)appleOutputArgumentsOfXCTest:(NSString *)xctest {
    return [self xctest:xctest hasOption:@"-output-format"] ? @[ @"-output-format", @"apple" ] : @[];
}

/// make in its folder, debug=yes (for the debugger too).
- (NSString *)_buildCommand {
    NSString *folder = _bundle.stringByDeletingLastPathComponent;
    NSString *make = folder.length ? [@"make -C " stringByAppendingString:[UDProject quotedArgument:folder]] : @"make";
    return [make stringByAppendingString:@" debug=yes"];
}

- (NSArray<NSString *> *)_filtersOf:(NSArray<UDTest *> *)tests {
    NSMutableArray<NSString *> *filters = [NSMutableArray array];
    for (UDTest *test in tests) [filters addObject:test.identifier];
    return filters;
}

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    NSString *filters = [[self _filtersOf:tests] componentsJoinedByString:@","];
    NSString *filter = filters.length ? [@" -XCTest " stringByAppendingString:[UDProject quotedArgument:filters]] : @"";
    NSArray<NSString *> *output = [UDXCTestBundleRunner appleOutputArgumentsOfXCTest:[self.project pathOfToolOnBuildPath:@"xctest"]];
    NSString *format = output.count ? [@" " stringByAppendingString:[output componentsJoinedByString:@" "]] : @"";
    return [NSString stringWithFormat:@"( %@ && xctest%@%@ %@ )", [self _buildCommand], format, filter, [UDProject quotedArgument:_bundle]];
}

- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    NSString *xctest = [self.project pathOfToolOnBuildPath:@"xctest"];
    if (!xctest) {
        if (reason) *reason = @"xctest, which runs a GNUstep project's XCTest bundles, isn't on the build's PATH.";
        return nil;
    }
    NSString *folder = self.project.folderURL.path;
    NSMutableArray<NSString *> *arguments = [[UDXCTestBundleRunner appleOutputArgumentsOfXCTest:xctest] mutableCopy];
    if (tests.count) [arguments addObjectsFromArray:@[ @"-XCTest", [[self _filtersOf:tests] componentsJoinedByString:@","] ]];
    [arguments addObject:[folder stringByAppendingPathComponent:_bundle]];
    UDLaunchConfiguration *launch = [UDLaunchConfiguration configurationNamed:@"Tests" program:xctest arguments:arguments
                                                                    directory:[folder stringByAppendingPathComponent:
                                                                               _bundle.stringByDeletingLastPathComponent]];
    return [UDTestDebugPlan planBuilding:[self _buildCommand] debugging:launch];
}

@end
