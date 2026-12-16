/*---------------------------------------------------------------------------------------------
 *  UDXcodeTestRunner.h
 *
 *  An Xcode project's tests: the sources' test cases, run by xcodebuild test
 *  with the project's scheme (buildtool test, with it or without one),
 *  -only-testing:Target/Suite/test for some of them; debugged as Xcode does:
 *  built for testing, the debugger waiting for what runs them (the test
 *  target's host, else xctest), then test-without-building (buildtool's
 *  build, then its test, which has neither).
 *--------------------------------------------------------------------------------------------*/

#import "UDCFamilyTestOutput.h"

NS_ASSUME_NONNULL_BEGIN

@class UDXcodeBuildSystem;

@interface UDXcodeTestRunner : UDCFamilyTestRunner
- (instancetype)initWithBuildSystem:(UDXcodeBuildSystem *)buildSystem;
@end

NS_ASSUME_NONNULL_END
