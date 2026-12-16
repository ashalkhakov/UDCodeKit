/*---------------------------------------------------------------------------------------------
 *  UDXCTestBundleRunner.h
 *
 *  A GNUstep XCTest bundle's tests: the sources' test cases in its folder
 *  (any, when it is the project's only bundle), built with its GNUmakefile
 *  (debug=yes) and run by xctest, -XCTest Suite.test,... for some of them,
 *  in Apple's output when xctest has it (tools-xctest's fork: its own
 *  differs from upstream's, which the catalog also reads); debugged as
 *  xctest runs them.
 *--------------------------------------------------------------------------------------------*/

#import "UDCFamilyTestOutput.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDXCTestBundleRunner : UDCFamilyTestRunner

/// @a bundle: relative to the project's folder (CalculatorTests/CalculatorTests.bundle);
/// @a only: the project's only one.
- (instancetype)initWithProject:(UDProject *)project bundle:(NSString *)bundle only:(BOOL)only;
@property (nonatomic, readonly, copy) NSString *bundle;

/// Whether @a xctest has @a option (its usage text names it).
+ (BOOL)xctest:(nullable NSString *)xctest hasOption:(NSString *)option;
/// The arguments that ask @a xctest for Apple's output (-output-format
/// apple), when it has that option; none when it hasn't.
+ (NSArray<NSString *> *)appleOutputArgumentsOfXCTest:(nullable NSString *)xctest;

@end

NS_ASSUME_NONNULL_END
