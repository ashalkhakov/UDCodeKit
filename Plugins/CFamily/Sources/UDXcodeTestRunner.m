/*---------------------------------------------------------------------------------------------
 *  UDXcodeTestRunner.m
 *--------------------------------------------------------------------------------------------*/

#import "UDXcodeTestRunner.h"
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
    // the sources' test cases (read once for the catalog), those it runs
    [UDXCTestSources addTestsOfProject:self.project toCatalog:catalog];
    for (UDTestSuite *suite in catalog.suites) {
        if (!suite.runner && [self runsSuite:suite]) suite.runner = self;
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
    BOOL xcodebuild = [_buildSystem.tool isEqualToString:@"xcodebuild"];
    UDTestDebugPlan *plan = [UDTestDebugPlan planBuilding:[self _tool:xcodebuild ? @"build-for-testing" : @"build" tests:nil]
                                                debugging:[UDLaunchConfiguration configurationAttachingTo:host]];
    plan.testCommand = [self _tool:xcodebuild ? @"test-without-building" : @"test" tests:tests];
    return plan;
}

@end
