/*---------------------------------------------------------------------------------------------
 *  UDXcodeTestRunner.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeTestRunner.h"
#import "UDXCTestBundleRunner.h"
#import "UDXCTestSources.h"
#import "UDXcodeBuildSystem.h"

@implementation UDXcodeTestRunner {
    UDXcodeBuildSystem *_buildSystem;
}

- (instancetype)initWithBuildSystem:(UDXcodeBuildSystem *)buildSystem {
    if ((self = [super initWithProject:buildSystem.project])) _buildSystem = buildSystem;
    return self;
}

- (void)addTestsToCatalog:(UDTestCatalog *)catalog {
    // the sources' test cases (read once for the catalog), those it runs:
    // the scheme's test targets', as Xcode's test navigator shows them
    [UDXCTestSources addTestsOfProject:self.project toCatalog:catalog];
    NSSet<NSString *> *sources = _buildSystem.testSources;
    for (UDTestSuite *suite in catalog.suites) {
        if (suite.runner || ![self runsSuite:suite]) continue;
        if (sources && suite.path && ![sources containsObject:UDRealPath(suite.path)]) [catalog removeSuite:suite];
        else suite.runner = self;
    }
}

- (BOOL)runsSuite:(UDTestSuite *)suite {
    return [suite.kind isEqualToString:UDTestKindXCTest];
}

/// The tool's @a action, -only-testing each of @a tests.
- (nullable NSString *)_tool:(NSString *)action tests:(NSArray<UDTest *> *)tests {
    if (!_buildSystem.scheme && _buildSystem.testsNeedScheme) return nil;
    NSString *command = [NSString stringWithFormat:@"%@ %@", _buildSystem.toolCommand, action];
    for (UDTest *test in tests) {
        NSString *target = [_buildSystem testTargetOfSource:test.path ?: test.suite.path][@"name"];
        if (!target.length) return command;
        command = [command stringByAppendingFormat:@" -only-testing:%@", [UDProject quotedArgument:
                   [NSString stringWithFormat:@"%@/%@/%@", target, test.suite.name, test.name]]];
    }
    return command;
}

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    return [self _tool:@"test" tests:tests];
}

- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    UDTest *first = tests.firstObject;
    NSDictionary *target = [_buildSystem testTargetOfSource:first.path ?: first.suite.path];
    NSString *host = target[@"testHost"] ?: [self.project pathOfToolOnBuildPath:@"xctest"];
    if ((!_buildSystem.scheme && _buildSystem.testsNeedScheme) || !target || !host) {
        if (reason) *reason = [NSString stringWithFormat:@"%@ names no test target%@.", _buildSystem.tool,
                               _buildSystem.testsNeedScheme ? @" for the scheme" : @""];
        return nil;
    }
    if (![_buildSystem.tool isEqualToString:@"xcodebuild"]) return [self _buildtoolPlanForTests:tests target:target];
    UDTestDebugPlan *plan = [UDTestDebugPlan planBuilding:[self _tool:@"build-for-testing" tests:nil]
                                                debugging:[UDLaunchConfiguration configurationAttachingTo:host]];
    plan.testCommand = [self _tool:@"test-without-building" tests:tests];
    return plan;
}

/// buildtool's: built, then the target's tests run by xctest as buildtool
/// test runs them: launched under the debugger; or, run inside the test
/// host (-host), the debugger waiting for the host, which xctest lets it
/// attach to (-host-debuggable: Linux lets a debugger trace only what it
/// started).
- (nullable UDTestDebugPlan *)_buildtoolPlanForTests:(NSArray<UDTest *> *)tests target:(NSDictionary *)target {
    NSString *xctest = [self.project pathOfToolOnBuildPath:@"xctest"];
    if (!xctest || !target[@"bundle"]) return nil;
    NSMutableArray<NSString *> *arguments = [[UDXCTestBundleRunner appleOutputArgumentsOfXCTest:xctest] mutableCopy];
    NSString *host = target[@"testHost"];
    if (host) {
        if ([UDXCTestBundleRunner xctest:xctest hasOption:@"-host-debuggable"]) [arguments addObject:@"-host-debuggable"];
        [arguments addObjectsFromArray:@[ @"-host", host ]];
    }
    NSMutableArray<NSString *> *filters = [NSMutableArray array];
    for (UDTest *test in tests) [filters addObject:test.identifier];
    if (filters.count) [arguments addObjectsFromArray:@[ @"-XCTest", [filters componentsJoinedByString:@","] ]];
    [arguments addObject:target[@"bundle"]];
    NSString *build = [self _tool:@"build" tests:nil];
    if (!host) {
        return [UDTestDebugPlan planBuilding:build debugging:[UDLaunchConfiguration configurationNamed:@"Tests" program:xctest
                                                                                         arguments:arguments
                                                                                         directory:self.project.folderURL.path]];
    }
    UDTestDebugPlan *plan = [UDTestDebugPlan planBuilding:build debugging:[UDLaunchConfiguration configurationAttachingTo:host]];
    NSMutableArray<NSString *> *words = [NSMutableArray arrayWithObject:[UDProject quotedArgument:xctest]];
    for (NSString *argument in arguments) [words addObject:[UDProject quotedArgument:argument]];
    plan.testCommand = [words componentsJoinedByString:@" "];
    return plan;
}

@end
