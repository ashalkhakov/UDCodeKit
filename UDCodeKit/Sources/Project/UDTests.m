/*---------------------------------------------------------------------------------------------
 *  UDTests.m
 *--------------------------------------------------------------------------------------------*/

#import "UDTests.h"
#import "UDTestRunner.h"
#import "UDPaths.h"

@interface UDTest ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, weak) UDTestSuite *suite;
@end

@interface UDTestSuite ()
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, strong) NSMutableArray<UDTest *> *mutableTests;
@end

@implementation UDTest

- (instancetype)init {
    if ((self = [super init])) _failures = [NSMutableArray array];
    return self;
}

- (void)setStatus:(UDTestStatus)status {
    _status = status;
    _outdated = NO;
    if (status == UDTestStatusPassed || status == UDTestStatusFailed) _resultDate = [NSDate date];
}

@end

@implementation UDTestSuite

- (instancetype)init {
    if ((self = [super init])) {
        _mutableTests = [NSMutableArray array];
        _failures = [NSMutableArray array];
    }
    return self;
}

- (NSArray<UDTest *> *)tests {
    return [_mutableTests copy];
}

- (UDTestStatus)status {
    BOOL running = NO, allPassed = _mutableTests.count > 0;
    for (UDTest *test in _mutableTests) {
        if (test.status == UDTestStatusFailed) return UDTestStatusFailed;
        running = running || test.status == UDTestStatusRunning;
        allPassed = allPassed && test.status == UDTestStatusPassed;
    }
    if (_failures.count) return UDTestStatusFailed;
    return running ? UDTestStatusRunning : allPassed ? UDTestStatusPassed : UDTestStatusNotRun;
}

- (BOOL)outdated {
    for (UDTest *test in _mutableTests) {
        if (test.outdated) return YES;
    }
    return NO;
}

@end

@implementation UDTestFailure

+ (instancetype)failureOfTest:(UDTest *)test file:(NSString *)file line:(NSInteger)line message:(NSString *)message {
    UDTestFailure *failure = [[self alloc] init];
    failure.test = test;
    failure.file = file;
    failure.line = line;
    failure.message = message ?: @"";
    return failure;
}

@end

@implementation UDTestCatalog {
    NSMutableArray<UDTestSuite *> *_suites;
    NSMutableDictionary<NSString *, UDTestSuite *> *_suitesByName;
    NSMutableArray<NSString *> *_paths;
}

- (instancetype)init {
    if ((self = [super init])) {
        _suites = [NSMutableArray array];
        _suitesByName = [NSMutableDictionary dictionary];
        _paths = [NSMutableArray array];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    UDTestCatalog *copy = [[UDTestCatalog alloc] init];
    for (UDTestSuite *suite in _suites) {
        UDTestSuite *its = [copy addSuiteNamed:suite.name];
        its.path = suite.path;
        its.line = suite.line;
        its.kind = suite.kind;
        its.executable = suite.executable;
        its.runner = suite.runner;
        [its.failures addObjectsFromArray:suite.failures];
        for (UDTest *test in suite.mutableTests) {
            UDTest *same = [copy addTest:test.name toSuite:its];
            same.path = test.path;
            same.line = test.line;
            same.command = test.command;
            same.directory = test.directory;
            same.status = test.status;
            same.outdated = test.outdated;
            same.resultDate = test.resultDate;
            [same.failures addObjectsFromArray:test.failures];
        }
    }
    [copy addSourcePaths:_paths];
    copy.runners = _runners;
    return copy;
}

- (NSArray<UDTestSuite *> *)suites {
    return [_suites copy];
}

- (NSArray<UDTest *> *)allTests {
    NSMutableArray *tests = [NSMutableArray array];
    for (UDTestSuite *suite in _suites) [tests addObjectsFromArray:suite.mutableTests];
    return tests;
}

- (UDTestSuite *)_suiteNamed:(NSString *)name create:(BOOL)create {
    UDTestSuite *suite = _suitesByName[name];
    if (!suite && create) {
        suite = [[UDTestSuite alloc] init];
        suite.name = name;
        _suitesByName[name] = suite;
        [_suites addObject:suite];
    }
    return suite;
}

- (void)removeSuite:(UDTestSuite *)suite {
    if (_suitesByName[suite.name] == suite) [_suitesByName removeObjectForKey:suite.name];
    [_suites removeObject:suite];
}

- (UDTest *)_test:(NSString *)name inSuite:(UDTestSuite *)suite create:(BOOL)create {
    for (UDTest *test in suite.mutableTests) {
        if ([test.name isEqualToString:name]) return test;
    }
    if (!create) return nil;
    UDTest *test = [[UDTest alloc] init];
    test.name = name;
    test.suite = suite;
    [suite.mutableTests addObject:test];
    return test;
}

- (UDTestSuite *)addSuiteNamed:(NSString *)name {
    return [self _suiteNamed:name create:YES];
}

- (UDTest *)addTest:(NSString *)name toSuite:(UDTestSuite *)suite {
    return [self _test:name inSuite:suite create:YES];
}

- (void)addSourcePaths:(NSArray<NSString *> *)paths {
    for (NSString *path in paths) {
        if (![_paths containsObject:path]) [_paths addObject:path];
    }
}

- (NSDictionary<NSNumber *, id> *)testsByLineInFile:(NSString *)path {
    NSString *wanted = path.stringByStandardizingPath;
    NSMutableDictionary<NSNumber *, id> *found = [NSMutableDictionary dictionary];
    for (UDTestSuite *suite in self.suites) {
        BOOL here = [suite.path.stringByStandardizingPath isEqualToString:wanted];
        if (here && suite.line > 0) found[@(suite.line)] = suite;
        for (UDTest *test in suite.tests) {
            if (test.line > 0 && [test.path.stringByStandardizingPath isEqualToString:wanted]) found[@(test.line)] = test;
        }
    }
    return found;
}

- (UDTestSuite *)suiteNamed:(NSString *)name {
    return _suitesByName[name];
}

- (UDTest *)testNamed:(NSString *)name inSuite:(NSString *)suite {
    UDTestSuite *found = _suitesByName[suite];
    return found ? [self _test:name inSuite:found create:NO] : nil;
}

// ---------------------------------------------------------------------------
// MARK: - Who runs them
// ---------------------------------------------------------------------------

- (UDTestRunner *)runnerOfSuite:(UDTestSuite *)suite {
    if (!suite.runner) {
        for (UDTestRunner *runner in _runners) {
            if ([runner runsSuite:suite]) {
                suite.runner = runner;
                break;
            }
        }
    }
    return suite.runner;
}

- (NSArray<UDTest *> *)_testsOf:(NSArray<UDTest *> *)tests runBy:(UDTestRunner *)runner {
    NSMutableArray<UDTest *> *its = [NSMutableArray array];
    for (UDTest *test in tests) {
        if (test.suite && [self runnerOfSuite:test.suite] == runner) [its addObject:test];
    }
    return its;
}

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    NSMutableArray<NSString *> *steps = [NSMutableArray array];
    for (UDTestRunner *runner in _runners) {
        if (runner.runsAlone && steps.count) continue;
        NSArray<UDTest *> *its = tests ? [self _testsOf:tests runBy:runner] : nil;
        if (tests && !its.count) continue;
        NSString *command = [runner commandRunningTests:its];
        if (command) [steps addObject:command];
    }
    return [UDTestRunner commandOfSteps:steps];
}

- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    UDTest *first = (tests ?: self.allTests).firstObject;
    UDTestRunner *runner = first ? [self runnerOfSuite:first.suite] : _runners.firstObject;
    if (!runner) {
        if (reason) *reason = @"Nothing runs these tests.";
        return nil;
    }
    return [runner debugPlanForTests:tests ? [self _testsOf:tests runBy:runner] : nil reason:reason];
}

- (void)resetTests:(NSArray<UDTest *> *)tests {
    for (UDTest *test in tests ?: self.allTests) {
        test.status = UDTestStatusNotRun;
        [test.failures removeAllObjects];
    }
    if (!tests) {
        for (UDTestSuite *suite in _suites) [suite.failures removeAllObjects];
    }
}

- (void)takeResultsOfCatalog:(UDTestCatalog *)catalog {
    if (!catalog) return;
    for (UDTest *test in self.allTests) {
        UDTest *before = [catalog testNamed:test.name inSuite:test.suite.name];
        if (!before) continue;
        test.status = before.status;
        test.outdated = before.outdated;
        test.resultDate = before.resultDate;
        [test.failures setArray:before.failures];
    }
    for (UDTestSuite *suite in _suites) {
        UDTestSuite *before = [catalog suiteNamed:suite.name];
        if (before) [suite.failures setArray:before.failures];
    }
}

/// @a paths as files are compared: real (UDRealPath; standardized, /private/var would be /var again).
static NSSet<NSString *> *UDRealPaths(NSSet<NSString *> *paths) {
    NSMutableSet<NSString *> *real = [NSMutableSet set];
    for (NSString *path in paths) [real addObject:UDRealPath(path)];
    return real;
}

- (NSArray<UDTest *> *)markResultsOutdatedByChangesAtPaths:(NSSet<NSString *> *)paths {
    NSSet<NSString *> *changed = UDRealPaths(paths);
    // when they changed, as the files there say (a save's temporary file
    // gone says nothing); only files gone, now
    NSDate *latest = nil;
    for (NSString *path in changed) {
        NSDate *date = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL].fileModificationDate;
        if (date && (!latest || [date compare:latest] == NSOrderedDescending)) latest = date;
    }
    if (!latest) latest = [NSDate date];
    NSMutableArray<UDTest *> *marked = [NSMutableArray array];
    for (UDTestRunner *runner in _runners) {
        NSMutableArray<UDTest *> *its = [NSMutableArray array];
        for (UDTest *test in self.allTests) {
            if (test.suite && [self runnerOfSuite:test.suite] == runner) [its addObject:test];
        }
        if (!its.count) continue;
        for (UDTest *test in [runner testsOf:its outdatedByChangesAtPaths:changed]) {
            if (test.outdated || (test.status != UDTestStatusPassed && test.status != UDTestStatusFailed)) continue;
            if (test.resultDate && [latest compare:test.resultDate] != NSOrderedDescending) continue;
            test.outdated = YES;
            [marked addObject:test];
        }
    }
    return marked;
}

- (BOOL)testsMayChangeWithPaths:(NSSet<NSString *> *)paths {
    NSSet<NSString *> *changed = UDRealPaths(paths);
    for (UDTestSuite *suite in _suites) {
        if (suite.path && [changed containsObject:UDRealPath(suite.path)]) return YES;
        for (UDTest *test in suite.mutableTests) {
            if (test.path && [changed containsObject:UDRealPath(test.path)]) return YES;
        }
    }
    for (UDTestRunner *runner in _runners) {
        for (NSString *path in changed) {
            if ([runner findsTestsInFile:path]) return YES;
        }
    }
    return NO;
}

- (NSUInteger)passedCount {
    NSUInteger count = 0;
    for (UDTest *test in self.allTests) count += test.status == UDTestStatusPassed;
    return count;
}

- (NSUInteger)failedCount {
    NSUInteger count = 0;
    for (UDTest *test in self.allTests) count += test.status == UDTestStatusFailed;
    return count;
}

- (NSString *)pathOfFile:(NSString *)file {
    if (!file.length) return nil;
    if (file.isAbsolutePath) return file;
    NSString *tail = [@"/" stringByAppendingString:file];
    for (NSString *path in _paths) {
        if ([path hasSuffix:tail] || [path isEqualToString:file]) return path;
    }
    return nil;
}

// ---------------------------------------------------------------------------
// MARK: - A run's output: its runners'
// ---------------------------------------------------------------------------

- (UDTestFailure *)readLine:(NSString *)line {
    line = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    for (UDTestRunner *runner in _runners) {
        UDTestFailure *failure = nil;
        if ([runner readLine:line inCatalog:self failure:&failure]) return failure;
    }
    return nil;
}

@end
