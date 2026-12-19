//
//  UDProjectTests.m
//  UDCodeTests
//
//  A folder as a project: what its settings say (and what is guessed when
//  they say nothing, for this system), one folder for both systems; the tools
//  found; and File > Open Folder…, its files in the navigator, a file chosen
//  there opened in a tab.
//

#import <XCTest/XCTest.h>
#import "UDProjectTests.h"
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeKit.h>
#import "AppDelegate.h"
#import "UDDocument.h"
#import "UDDocumentWindowController.h"
#import "UDDocumentController.h"
// CFamily's, UDCode's plugin: its classes reached by name once the plugins
// are loaded (the tests link UDCodeKit, not the bundle); its headers for
// what they answer to
#import "UDCFamilyPlugin.h"
#import "UDCFamilyDebuggers.h"
#import "UDCFamilyTestOutput.h"
#import "UDXCTestSources.h"
#import "UDGNUstepMakeBuildSystem.h"
#import "UDXcodeBuildSystem.h"
#import <XCode/XCScheme.h>
#import "UDXcodeGroups.h"
#import "UDXcodeGroupsNavigator.h"
#import "UDCMakeBuildSystem.h"
#import "UDGoogleTestRunner.h"
#import "UDCTestRunner.h"
#import "UDXCTestBundleRunner.h"

static Class UDPluginClass(NSString *name) {
    (void)[UDLanguageModeRegistry sharedRegistry];
    return NSClassFromString(name);
}
#define UDPlugin(name) ((id)UDPluginClass(@#name))

#if defined(__APPLE__)
@interface AppDelegate (OpenDocumentsTesting)
- (void)_openDocuments:(NSAppleEventDescriptor *)event withReplyEvent:(NSAppleEventDescriptor *)reply;
@end
#endif

/// The app's document controller (its class, while a test runs), the
/// recent documents it notes kept here rather than in the user's.
@interface UDRecentsNotingController : UDDocumentController
@property (nonatomic, readonly) NSMutableArray<NSURL *> *noted;
@end

@implementation UDRecentsNotingController

- (NSMutableArray<NSURL *> *)noted {
    NSMutableArray<NSURL *> *noted = objc_getAssociatedObject(self, @selector(noted));
    if (!noted) {
        noted = [NSMutableArray array];
        objc_setAssociatedObject(self, @selector(noted), noted, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return noted;
}

- (void)noteNewRecentDocumentURL:(NSURL *)url {
    [self.noted addObject:url];
}

@end

@interface UDDocumentWindowController (ProjectTesting)
@property (nonatomic, strong) UDEditorTabsController *editorTabs;
@property (nonatomic, weak) NSTableView *filesTable;
@property (nonatomic, weak) NSView *projectHost;
- (void)searchResults:(UDSearchResultsViewController *)controller showResult:(UDSearchResult *)result;
- (void)textViewDidChangeSelection:(NSNotification *)note;
@property (nonatomic, weak) NSPopUpButton *schemePopUp;
@end

/// A machine with only the tools named (a Steam Deck: CMake, Ninja, no make).
/// Its rows' tool tips: AppKit's delegate method, which GNUstep's headers
/// don't declare.
@interface UDErrorsViewController (ToolTips)
- (NSString *)outlineView:(NSOutlineView *)outlineView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
              tableColumn:(NSTableColumn *)tableColumn item:(id)item mouseLocation:(NSPoint)mouseLocation;
@end

@interface UDProjectWithTools : UDProject
@property (nonatomic, copy) NSSet<NSString *> *tools;
@end

@implementation UDProjectWithTools
- (BOOL)hasTool:(NSString *)name {
    return [_tools containsObject:name];
}
@end


/// Folders named .testpkg stand for their main.txt; .testpkgs, for their last
/// package's.
@interface UDPackagesTestExtension : NSObject <UDExtension>
@end

@implementation UDPackagesTestExtension
- (void)extensionDidLoad:(NSBundle *)bundle {}
- (void)extensionWillUnload:(NSBundle *)bundle {}
- (const void *)languageFuncForIdentifier:(NSString *)identifier { return NULL; }
- (NSURL *)mainFileOfPackageAtURL:(NSURL *)url {
    if ([url.pathExtension isEqualToString:@"testpkg"]) return [url URLByAppendingPathComponent:@"main.txt"];
    if (![url.pathExtension isEqualToString:@"testpkgs"]) return nil;
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:url.path error:NULL] sortedArrayUsingSelector:@selector(compare:)];
    return names.count ? [[url URLByAppendingPathComponent:names.lastObject] URLByAppendingPathComponent:@"main.txt"] : nil;
}
@end

/// A scheme as a Cappuccino page's: its URL, no arguments, its server a
/// pre-action; what is saved, kept.
@interface UDPageLikeScheme : UDScheme
@property (nonatomic, strong) UDSchemeRunOptions *saved;
@end

@implementation UDPageLikeScheme

- (UDSchemeRunOptions *)runOptions {
    UDSchemeRunOptions *options = [[UDSchemeRunOptions alloc] init];
    options.executableTitle = @"URL";
    options.executable = @"http://localhost:8080/desk/";
    options.executableEditable = YES;
    options.takesArguments = NO;
    options.preActions = [NSMutableArray arrayWithObject:[UDSchemeAction actionWithTitle:@"Serve" script:@"node serve.js 8080 http://127.0.0.1:8081"]];
    options.preActionLimit = 1;
    options.preActionNote = @"Runs while the page is open.";
    return options;
}

- (BOOL)saveRunOptions:(UDSchemeRunOptions *)options error:(NSError **)error {
    _saved = options;
    return YES;
}

@end

/// A build system of a tool whose messages are its own ("<tool>! <file> at
/// <line>: <message>"), where the folder has a Toolfile; and a debugger
/// that runs pages.
@interface UDToolBuildSystem : UDBuildSystem
@end

@implementation UDToolBuildSystem

+ (BOOL)buildsProject:(UDProject *)project {
    return [[NSFileManager defaultManager] fileExistsAtPath:[project.folderURL.path stringByAppendingPathComponent:@"Toolfile"]];
}

- (NSDictionary *)inferredSettings {
    return @{ @"build": @"echo 'tool! main.tool at 7: no such thing'; echo 'other.c:3:2: warning: unused'" };
}

- (BOOL)readLine:(NSString *)line inFolder:(NSString *)folder diagnostic:(UDDiagnosticItem **)diagnostic path:(NSString **)path {
    if (![line hasPrefix:@"tool! "]) return NO;
    NSArray<NSString *> *words = [line componentsSeparatedByString:@" "];
    *path = [folder stringByAppendingPathComponent:words[1]];
    *diagnostic = [[UDDiagnosticItem alloc] initWithLine:[words[3] integerValue] column:0
                                                 message:[line substringFromIndex:[line rangeOfString:@": "].location + 2]
                                                severity:UDDiagnosticSeverityError source:UDDiagnosticSourceBuild];
    return YES;
}

@end

@interface UDPageDebugger : UDDebugger
@end

@implementation UDPageDebugger

+ (NSString *)programAtPath:(NSString *)path {
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? path : nil;
}

@end

/// What an editor's test marks asked for, in order.
@interface UDTestRequests : NSObject <UDCodeEditorTestDelegate>
@property (nonatomic, readonly) NSMutableArray<NSString *> *asked;
@end

@implementation UDTestRequests
- (instancetype)init {
    if ((self = [super init])) _asked = [NSMutableArray array];
    return self;
}
- (void)codeEditor:(UDCodeEditorViewController *)editor runTests:(NSArray<UDTest *> *)tests debugging:(BOOL)debugging {
    [_asked addObject:[NSString stringWithFormat:@"%@ %@", debugging ? @"debug" : @"run",
                       [[tests valueForKey:@"name"] componentsJoinedByString:@" "]]];
}
- (void)codeEditor:(UDCodeEditorViewController *)editor revealTest:(id)item {
}
@end

@implementation UDProjectTests

- (void)setUp {
    [super setUp];
    _folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:[_folder stringByAppendingPathComponent:@"Sources/Model"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    // as the project names it: its real path (macOS's /var is /private/var)
    _folder = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder]].folderURL.path;
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:_folder error:NULL];
    [super tearDown];
}

- (void)write:(NSString *)text to:(NSString *)name {
    NSString *path = [_folder stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

- (UDProject *)project {
    return [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder]];
}

// ---------------------------------------------------------------------------

- (void)testAFolderSaysNothingAndItsBuildSystemIsGuessed {
    XCTAssertNil(self.project.buildCommand, @"an empty folder builds nothing");
    [self write:@"all:\n\tcc -o hello hello.c\n" to:@"Makefile"];
    XCTAssertEqualObjects(self.project.buildCommand, @"make");
    XCTAssertEqualObjects(self.project.cleanCommand, @"make clean");
    XCTAssertNil(self.project.runProgram, @"a Makefile doesn't say what it makes");

    // a GNUstep project: on GNUstep, make, and its application is run
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nAPP_NAME_SUFFIX = x\nAPP_NAME = Hello\n" to:@"GNUmakefile"];
#ifdef GNUSTEP
    XCTAssertEqualObjects(self.project.buildSystem.name, @"GNUstep make");
    XCTAssertEqualObjects(self.project.runProgram, [_folder stringByAppendingPathComponent:@"Hello.app/Hello"],
                          @"the application's executable");
    XCTAssertEqualObjects(self.project.buildCommand, @"make debug=yes", @"unoptimized, for the debugger");
    XCTAssertEqualObjects(self.project.cleanCommand, @"make debug=yes clean");
    XCTAssertNotNil(self.project.buildEnvironment[@"GNUSTEP_MAKEFILES"], @"GNUstep's environment, as GNUstep.sh has it");
    XCTAssertNotNil([self.project pathOfToolOnBuildPath:@"make"], @"its PATH the system's (on Windows, MSYS2's make on it)");
#else
    XCTAssertEqualObjects(self.project.buildSystem.name, @"make", @"a GNUmakefile is GNUstep's: not on macOS");
    [self write:@"all:\n" to:@"Makefile.apple"];
    XCTAssertEqualObjects(self.project.buildCommand, @"make -f Makefile.apple", @"on macOS, Makefile.apple");
#endif
}

/// The shell its commands and terminal run in: its settings' when this
/// machine has it, else the user's (Preferences), else the system's (nil).
- (void)testItsShellIsItsOwnThenTheUsers {
    NSString *program = [NSBundle mainBundle].executablePath;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:UDShellDefaultsKey];
    XCTAssertNil(self.project.shell, @"none chosen: the system's");
    [defaults setObject:program forKey:UDShellDefaultsKey];
    XCTAssertEqualObjects(self.project.shell, program, @"the user's");
    [self write:@"{ \"shell\": \"/no/such/shell\" }" to:@".udcode/settings.json"];
    XCTAssertEqualObjects(self.project.shell, program, @"one this machine hasn't is passed over");
    [defaults removeObjectForKey:UDShellDefaultsKey];
    NSData *own = [NSJSONSerialization dataWithJSONObject:@{ @"shell": program } options:0 error:NULL];
    [self write:[[NSString alloc] initWithData:own encoding:NSUTF8StringEncoding] to:@".udcode/settings.json"];
    XCTAssertEqualObjects(self.project.shell, program, @"its own");
}

/// An Xcode project: its Debug build (as Xcode's Run), and what that makes
/// run, as xcodebuild -showBuildSettings says: the first application or tool.
- (void)testAnXcodeProjectRunsWhatItsDebugBuildMakes {
    NSString *settings = @"Command line invocation:\n    xcodebuild -showBuildSettings\n\n"
                         @"Build settings for action build and target Kit:\n"
                         @"    FULL_PRODUCT_NAME = Kit.framework\n"
                         @"    PRODUCT_TYPE = com.apple.product-type.framework\n"
                         @"    TARGET_BUILD_DIR = /tmp/p/build/Debug\n\n"
                         @"Build settings for action build and target Calculator:\n"
                         @"    ACTION = build\n"
                         @"    FULL_PRODUCT_NAME = Calculator.app\n"
                         @"    PRODUCT_TYPE = com.apple.product-type.application\n"
                         @"    TARGET_BUILD_DIR = /tmp/p/build/Debug\n\n"
                         @"Build settings for action build and target CalculatorTests:\n"
                         @"    FULL_PRODUCT_NAME = CalculatorTests.xctest\n"
                         @"    PRODUCT_TYPE = com.apple.product-type.bundle.unit-test\n";
    XCTAssertEqualObjects([UDPlugin(UDXcodeBuildSystem) productOfBuildSettings:settings target:nil], @"/tmp/p/build/Debug/Calculator.app");
    XCTAssertEqualObjects([UDPlugin(UDXcodeBuildSystem) productOfBuildSettings:settings target:@"Calculator"], @"/tmp/p/build/Debug/Calculator.app",
                          @"the scheme's runnable's");
    XCTAssertNil([UDPlugin(UDXcodeBuildSystem) productOfBuildSettings:settings target:@"Kit"], @"a framework runs nothing");
    XCTAssertNil([UDPlugin(UDXcodeBuildSystem) productOfBuildSettings:@"Build settings for action build and target Kit:\n"
                                                            @"    FULL_PRODUCT_NAME = Kit.framework\n"
                                                   @"    PRODUCT_TYPE = com.apple.product-type.framework\n"
                                                   @"    TARGET_BUILD_DIR = /tmp\n" target:nil], @"nothing to run");
    XCTAssertEqualObjects([UDProject quotedArgument:@"My App.xcodeproj"], @"'My App.xcodeproj'");
    [[NSFileManager defaultManager] createDirectoryAtPath:[_folder stringByAppendingPathComponent:@"Calculator.xcodeproj"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
#if defined(GNUSTEP) && defined(_WIN32)
    XCTAssertNotEqualObjects(self.project.buildSystem.name, @"Xcode", @"buildtool cannot build on Windows");
#else
#ifdef GNUSTEP
    NSString *tool = @"buildtool", *destination = @"";
#else
    NSString *tool = @"xcodebuild";
    NSString *destination = [@" -destination " stringByAppendingString:[UDPlugin(UDXcodeBuildSystem) destination]];
#endif
    XCTAssertEqualObjects(self.project.buildSystem.name, @"Xcode");
    XCTAssertEqualObjects([self.project.schemes valueForKey:@"name"], @[ @"Calculator" ], @"none read: the project");
    XCTAssertEqualObjects(self.project.buildCommand, ([NSString stringWithFormat:@"%@ -configuration Debug%@ build", tool, destination]),
                          @"Debug, as Xcode's Run");
    XCTAssertEqualObjects(self.project.cleanCommand, ([NSString stringWithFormat:@"%@ -configuration Debug%@ clean", tool, destination]));
    [[NSFileManager defaultManager] createDirectoryAtPath:[_folder stringByAppendingPathComponent:@"Other Thing.xcodeproj"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    XCTAssertEqualObjects(self.project.buildCommand,
                          ([NSString stringWithFormat:@"%@ -configuration Debug -project Calculator.xcodeproj%@ build", tool, destination]),
                          @"which, when there are two");
#endif
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\n" to:@"GNUmakefile"];
#ifdef GNUSTEP
    XCTAssertEqualObjects(self.project.buildSystem.name, [UDPluginClass(@"UDGNUstepMakeBuildSystem") name], @"its GNUmakefile first");
#endif
}

/// An Xcode project's schemes, as their files say (libs-xcode's XCScheme),
/// those for this Mac: the one chosen built, cleaned and tested with
/// -scheme, run with its arguments and environment; its targets' settings
/// where the scheme builds them, the other targets' built there too; the
/// products' folder searched as Xcode does.
- (void)testAnXcodeProjectBuildsItsScheme {
    XCTAssertTrue([UDPlugin(UDXcodeBuildSystem) settingsBuildForThisMachine:@{ @"SDKROOT": @"macosx" }]);
    XCTAssertTrue([UDPlugin(UDXcodeBuildSystem) settingsBuildForThisMachine:@{}], @"none said: macOS");
    XCTAssertFalse([UDPlugin(UDXcodeBuildSystem) settingsBuildForThisMachine:@{ @"SDKROOT": @"iphoneos" }], @"iOS's");
    XCTAssertTrue(([UDPlugin(UDXcodeBuildSystem) settingsBuildForThisMachine:@{ @"SDKROOT": @"auto", @"SUPPORTED_PLATFORMS": @"iphoneos macosx" }]));
    XCTAssertFalse(([UDPlugin(UDXcodeBuildSystem) settingsBuildForThisMachine:@{ @"SDKROOT": @"auto", @"SUPPORTED_PLATFORMS": @"iphoneos iphonesimulator" }]));

    NSString *scheme = @"Build settings for action build and target Notes:\n"
                       @"    BUILT_PRODUCTS_DIR = /d/Build/Products/Debug\n"
                       @"    FRAMEWORK_SEARCH_PATHS = /d/Build/Products/Debug\n\n"
                       @"Build settings for action build and target Kit:\n"
                       @"    BUILT_PRODUCTS_DIR = /d/Build/Products/Debug\n\n"
                       @"Build settings for action test and target NotesTests:\n"
                       @"    BUILT_PRODUCTS_DIR = /d/Build/Products/Debug\n";
    NSString *all = @"Build settings for action build and target Notes:\n"
                    @"    BUILT_PRODUCTS_DIR = /p/build/Debug\n"
                    @"    FRAMEWORK_SEARCH_PATHS = /p/build/Debug\n\n"
                    @"Build settings for action build and target Notes-iOS:\n"
                    @"    BUILT_PRODUCTS_DIR = /p/build/Debug-iphoneos\n\n"
                    @"Build settings for action build and target NotesTests:\n"
                    @"    BUILT_PRODUCTS_DIR = /p/build/Debug\n";
    NSArray<NSDictionary *> *targets = [UDPlugin(UDXcodeBuildSystem) targetsOfSchemeSettings:scheme allTargetsSettings:all];
    XCTAssertEqualObjects([targets valueForKey:@"TARGET_NAME"], (@[ @"Notes", @"Kit", @"NotesTests", @"Notes-iOS" ]),
                          @"the scheme's test target where its test action builds it");
    XCTAssertEqualObjects(targets[0][@"FRAMEWORK_SEARCH_PATHS"], @"/d/Build/Products/Debug", @"the scheme's");
    XCTAssertEqualObjects(targets[3][@"BUILT_PRODUCTS_DIR"], @"/d/Build/Products/Debug", @"built where the scheme builds");
    XCTAssertEqualObjects([[UDPlugin(UDXcodeBuildSystem) targetsOfSchemeSettings:@"" allTargetsSettings:all] valueForKey:@"TARGET_NAME"],
                          (@[ @"Notes", @"Notes-iOS", @"NotesTests" ]), @"no scheme: every target's");

    NSString *products = UDRealPath(_folder);
    NSArray *flags = [UDPlugin(UDXcodeBuildSystem) flagsOfTarget:@{ @"BUILT_PRODUCTS_DIR": products } headerFolders:@[]
                                                       baseFlags:@[] folder:products];
    XCTAssertEqualObjects(flags, (@[ [@"-I" stringByAppendingString:[products stringByAppendingPathComponent:@"include"]],
                                     [@"-F" stringByAppendingString:products] ]), @"as Xcode adds them");
    flags = [UDPlugin(UDXcodeBuildSystem) flagsOfTarget:@{ @"SYSTEM_FRAMEWORK_SEARCH_PATHS": @" /x/Developer/Library/Frameworks" } headerFolders:@[]
                                              baseFlags:@[] folder:products];
    XCTAssertEqualObjects(flags, (@[ @"-iframework", @"/x/Developer/Library/Frameworks" ]), @"a test target's XCTest");
#if !(defined(GNUSTEP) && defined(_WIN32))
    [self writeXcodeProjectOfAppAndTests];
    UDProject *project = self.project;
    UDXcodeBuildSystem *xcode = (UDXcodeBuildSystem *)project.buildSystem;
    XCTAssertEqualObjects([project.schemes valueForKey:@"name"], @[ @"CalcApp" ], @"its shared scheme");
    XCTAssertEqualObjects(xcode.scheme, @"CalcApp");
    XCTAssertEqualObjects(project.runArguments, (@[ @"--mode", @"two words" ]), @"the launch action's enabled arguments");
    XCTAssertEqualObjects(project.runEnvironment[@"CALC_HOME"], [UDRealPath(_folder) stringByAppendingPathComponent:@"App"],
                          @"its variables, the project's folder put in");
    XCTAssertEqualObjects(xcode.currentScheme.xcodeScheme.testTargetNames, (@[ @"CalcTests", @"AppTests" ]));
#endif
#ifdef __APPLE__
    if (![UDToolLocator pathOfTool:@"xcodebuild"]) return;
    NSString *destination = [UDPlugin(UDXcodeBuildSystem) destination];
    XCTAssertEqualObjects(project.buildCommand, ([NSString stringWithFormat:@"xcodebuild -configuration Debug -scheme CalcApp -destination %@ build", destination]));
    XCTAssertEqualObjects(project.cleanCommand, ([NSString stringWithFormat:@"xcodebuild -configuration Debug -scheme CalcApp -destination %@ clean", destination]));
    XCTAssertEqualObjects(project.testCommand, ([NSString stringWithFormat:@"xcodebuild -configuration Debug -scheme CalcApp -destination %@ test", destination]));
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    XCTAssertEqualObjects(controller.schemePopUp.itemTitles, (@[ @"CalcApp", @"", @"Edit Scheme…" ]));
    [controller build:nil];
    UDRunUntil(!controller.buildRunner.running, 300);
    XCTAssertTrue(controller.buildRunner.succeeded, @"%@", controller.buildRunner.output);
    NSString *product = project.scheme.program;
    XCTAssertEqualObjects(product.lastPathComponent, @"CalcApp.app");
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:product], @"where the scheme's build put it: %@", product);
    [controller close];
    [workspace close];
    NSString *derived = product.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent
                               .stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
    if ([derived.lastPathComponent hasPrefix:@"Calc-"]) [[NSFileManager defaultManager] removeItemAtPath:derived error:NULL];
#endif
}

/// A folder two build systems build (SimpleNotes': Makefile.apple and an
/// Xcode project): the toolbar lists the schemes of both, a name both give
/// followed by its build system's; the first that runs something is the
/// one in effect; the one chosen builds, and is kept with the folder.
- (void)testEveryBuildSystemGivesItsSchemes {
#if !(defined(GNUSTEP) && defined(_WIN32))
    [self writeXcodeProjectOfAppAndTests];
#ifdef GNUSTEP
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nAPP_NAME = CalcApp\nCalcApp_OBJC_FILES = App/main.m\n"
                @"include $(GNUSTEP_MAKEFILES)/application.make\n" to:@"GNUmakefile"];
    NSArray *identifiers = @[ @"GNUstep make: CalcApp", @"Xcode: CalcApp" ];
    NSArray *titles = @[ @"CalcApp (GNUstep make)", @"CalcApp (Xcode)" ];
    NSString *other = @"buildtool -configuration Debug -scheme CalcApp build";
    NSUInteger running = 0;
#else
    [self write:@"all:\n" to:@"Makefile.apple"];
    NSArray *identifiers = @[ @"Makefile.apple: Makefile.apple", @"Xcode: CalcApp" ];
    NSArray *titles = @[ @"Makefile.apple", @"CalcApp" ];
    NSString *other = @"make -f Makefile.apple";
    NSUInteger running = 1;
#endif
    XCTAssertEqualObjects([self.project.schemes valueForKey:@"identifier"], identifiers);
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    controller.selectedScheme = nil;
    NSPopUpButton *popUp = controller.schemePopUp;
    XCTAssertEqualObjects(popUp.itemTitles, ([titles arrayByAddingObjectsFromArray:@[ @"", @"Edit Scheme…" ]]), @"the schemes, then Xcode's Edit Scheme…");
    XCTAssertEqualObjects(controller.project.scheme.identifier, identifiers[running], @"the first that runs something");
    XCTAssertEqual(popUp.indexOfSelectedItem, (NSInteger)running);
    [popUp selectItemAtIndex:1 - running];
    [controller selectScheme:popUp];
    XCTAssertEqualObjects(controller.project.scheme.identifier, identifiers[1 - running]);
    XCTAssertEqualObjects(controller.project.buildCommand, other, @"its build system builds");
    // Product › Scheme › Select Next Scheme and Select Previous Scheme, round
    [controller selectNextScheme:nil];
    XCTAssertEqualObjects(controller.project.scheme.identifier, identifiers[running]);
    XCTAssertEqual(popUp.indexOfSelectedItem, (NSInteger)running);
    [controller selectPreviousScheme:nil];
    XCTAssertEqualObjects(controller.project.scheme.identifier, identifiers[1 - running]);
    [controller close];
    [workspace close];
    controller = [self openProject:&workspace];
    XCTAssertEqualObjects(controller.project.scheme.identifier, identifiers[1 - running], @"kept with the folder");
    XCTAssertEqualObjects(controller.schemePopUp.titleOfSelectedItem, titles[1 - running]);
    controller.selectedScheme = nil;
    [controller close];
    [workspace close];
#endif
}

/// A Makefile and a CMakeLists.txt: the build this machine has the tool
/// for; CMake with Ninja where there is no make, unless already configured.
- (void)testMakeOrCMakeAsTheMachineHasThem {
    [self write:@"all:\n" to:@"Makefile"];
    [self write:@"project(x)\n" to:@"CMakeLists.txt"];
    UDProjectWithTools *project = [[UDProjectWithTools alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder]];
    project.tools = [NSSet setWithObjects:@"make", @"cmake", nil];
    XCTAssertEqualObjects(project.buildCommand, @"make", @"make, when there is one");
    project.tools = [NSSet setWithObjects:@"cmake", @"ninja", nil];
    XCTAssertEqualObjects(project.buildSystem.name, @"CMake");
    XCTAssertEqualObjects(project.buildCommand, @"cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -G Ninja && cmake --build build");
    XCTAssertEqualObjects(project.cleanCommand, @"cmake --build build --target clean");
    [self write:@"CMAKE_GENERATOR:INTERNAL=Unix Makefiles\n" to:@"build/CMakeCache.txt"];
    XCTAssertEqualObjects(project.buildCommand, @"cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON && cmake --build build", @"configured: its own generator");
    project.tools = [NSSet set];
    XCTAssertEqualObjects(project.buildSystem.name, @"make", @"neither: the Makefile, as before");
}

/// Run from an AppImage, what UDCode starts (a build, a shell, a debugger, a
/// language server) gets the machine's environment back, not the image's.
- (void)testWhatItStartsGetsTheMachinesEnvironment {
    NSDictionary *image = @{ @"PATH": @"/tmp/.mount_UDCode/usr/bin:/usr/bin:/bin",
                             @"LD_LIBRARY_PATH": @"/tmp/.mount_UDCode/usr/lib",
                             @"APPIMAGE_HOST_PATH": @"/usr/bin:/bin:/opt/gnustep/System/Tools",
                             @"APPIMAGE_HOST_LD_LIBRARY_PATH": @"",
                             @"GNUSTEP_CONFIG_FILE": @"/tmp/GNUstep-UDCode-1.conf",
                             @"GNUSTEP_SYSTEM_ROOT": @"/tmp/.mount_UDCode/usr/System",
                             @"FONTCONFIG_FILE": @"/tmp/fonts-udcode-1.conf",
                             @"APPDIR": @"/tmp/.mount_UDCode", @"APPIMAGE": @"/home/me/UDCode.AppImage",
                             @"HOME": @"/home/me", @"LANG": @"en_US.UTF-8" };
    NSDictionary *host = [LSPTransport hostEnvironmentOf:image];
    XCTAssertEqualObjects(host, (@{ @"PATH": @"/usr/bin:/bin:/opt/gnustep/System/Tools", @"HOME": @"/home/me",
                                    @"LANG": @"en_US.UTF-8" }));
    NSMutableDictionary *withLibraries = [image mutableCopy];
    withLibraries[@"APPIMAGE_HOST_LD_LIBRARY_PATH"] = @"/opt/gnustep/Local/Library/Libraries";
    XCTAssertEqualObjects([LSPTransport hostEnvironmentOf:withLibraries][@"LD_LIBRARY_PATH"], @"/opt/gnustep/Local/Library/Libraries");
    // not from an AppImage: as it is
    NSDictionary *plain = @{ @"PATH": @"/usr/bin", @"GNUSTEP_MAKEFILES": @"/opt/gnustep/System/Library/Makefiles" };
    XCTAssertEqualObjects([LSPTransport hostEnvironmentOf:plain], plain);
    // started from Windows' Start menu: its "Path" is PATH
    NSDictionary *windows = @{ @"Path": @"C:\\Windows\\system32;C:\\Windows", @"COMSPEC": @"C:\\Windows\\system32\\cmd.exe" };
    XCTAssertEqualObjects([LSPTransport hostEnvironmentOf:windows],
                          (@{ @"PATH": @"C:\\Windows\\system32;C:\\Windows", @"COMSPEC": @"C:\\Windows\\system32\\cmd.exe" }));
}

/// A GNUstep project whose GNUmakefile is in a folder of its own, beside an
/// Xcode project (ProjectCenter's, as UDCalc's): its application's folder.
- (void)testAGNUmakefileInAFolderOfItsOwn {
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nTOOL_NAME = CalculatorTests\n" to:@"CalculatorTests/GNUmakefile"];
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nAPP_NAME = Calculator\n" to:@"Calculator/GNUmakefile"];
#ifdef GNUSTEP
    XCTAssertEqualObjects(self.project.buildSystem.name, @"GNUstep make");
    XCTAssertEqualObjects(self.project.buildCommand, @"make -C Calculator debug=yes", @"the application's, not the tests'");
    XCTAssertEqualObjects(self.project.runProgram, [_folder stringByAppendingPathComponent:@"Calculator/Calculator.app/Calculator"]);
    XCTAssertEqualObjects(self.project.inferredProgram, @"Calculator/Calculator.app");
#else
    XCTAssertNil(self.project.buildSystem, @"GNUstep's, not macOS's");
#endif
}

/// A GNUstep project of several (UDQuakeTools'): what its SUBPROJECTS build
/// that runs, applications first, each a scheme in the toolbar; the one
/// chosen is run, and kept.
- (void)testAProjectOfSeveralProgramsHasASchemeForEach {
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nSUBPROJECTS = Sources/Libraries Tools/paktool Sources/Launcher \\\n"
                @"              Sources/Quarry\ninclude $(GNUSTEP_MAKEFILES)/aggregate.make\n" to:@"GNUmakefile"];
    [self write:@"LIBRARY_NAME = libquake\n" to:@"Sources/Libraries/GNUmakefile"];
    [self write:@"TOOL_NAME = paktool\n" to:@"Tools/paktool/GNUmakefile"];
    [self write:@"APP_NAME = Launcher\n" to:@"Sources/Launcher/GNUmakefile"];
    [self write:@"APP_NAME = Quarry # the editor\n" to:@"Sources/Quarry/GNUmakefile"];
#ifdef GNUSTEP
    XCTAssertEqualObjects([self.project.schemes valueForKey:@"program"], (@[ @"Sources/Launcher/Launcher.app", @"Sources/Quarry/Quarry.app",
                                                                           @"Tools/paktool/obj/paktool" ]));
    XCTAssertEqualObjects(self.project.inferredProgram, @"Sources/Launcher/Launcher.app", @"the first application");
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    controller.selectedScheme = nil;
    NSPopUpButton *scheme = controller.schemePopUp;
    XCTAssertEqualObjects(scheme.itemTitles, (@[ @"Launcher", @"Quarry", @"paktool", @"", @"Edit Scheme…" ]));
    [scheme selectItemAtIndex:1];
    [controller selectScheme:scheme];
    XCTAssertEqualObjects(controller.project.runProgram,
                          [_folder stringByAppendingPathComponent:@"Sources/Quarry/Quarry.app/Quarry"], @"the scheme chosen");
    XCTAssertEqualObjects(scheme.titleOfSelectedItem, @"Quarry");
    [controller close];
    [workspace close];
    // kept with the project
    controller = [self openProject:&workspace];
    XCTAssertEqualObjects(controller.project.inferredProgram, @"Sources/Quarry/Quarry.app");
    controller.selectedScheme = nil;
    [controller close];
    [workspace close];
#else
    XCTAssertEqualObjects(self.project.schemes, @[], @"GNUstep's, not macOS's");
#endif
}

- (void)testOneFolderForBothSystems {
    [self write:@"all:\n" to:@"Makefile"];
    [self write:@"{ \"build\": \"make all\", \"run\": { \"program\": \"bin/hello\", \"arguments\": \"-v \\\"two words\\\"\" },"
                @"  \"macos\":   { \"build\": \"make -f Makefile.apple\", \"run\": { \"program\": \"build/hello\" } },"
                @"  \"gnustep\": { \"build\": \"make messages=yes\", \"debugger\": \"gdb\" } }"
             to:@".udcode/settings.json"];
    UDProject *project = self.project;
#ifdef GNUSTEP
    XCTAssertEqualObjects(project.buildCommand, @"make messages=yes", @"GNUstep's section");
    XCTAssertEqualObjects(project.runProgram, [_folder stringByAppendingPathComponent:@"bin/hello"]);
    XCTAssertEqualObjects(project.debugger, @"gdb");
#else
    XCTAssertEqualObjects(project.buildCommand, @"make -f Makefile.apple", @"macOS's section");
    XCTAssertEqualObjects(project.runProgram, [_folder stringByAppendingPathComponent:@"build/hello"], @"run, key by key");
    XCTAssertNil(project.debugger);
#endif
    XCTAssertEqualObjects(project.runArguments, (@[ @"-v", @"two words" ]), @"run's other keys kept");
    XCTAssertEqualObjects(project.cleanCommand, @"make clean", @"what the folder doesn't say, guessed");
    XCTAssertEqualObjects(project.runDirectory, _folder);

    // written back as set
    NSMutableDictionary *settings = [project.settings mutableCopy];
    settings[@"languageServers"] = @{ @"c": @"clangd --background-index" };
    XCTAssertTrue([project setSettings:settings error:NULL]);
    XCTAssertEqualObjects([self.project languageServerCommandForIdentifier:@"c"], (@[ @"clangd", @"--background-index" ]));
}

- (void)testTheDebuggersAreAskedAsEachTakesIt {
    // CFamily's, the extensions': lldb's first, then gdb's
    NSArray *names = [[UDDebugger classes] valueForKey:@"name"];
    XCTAssertEqualObjects(names, (@[ @"lldb", @"gdb" ]));
    NSDictionary *lldb = [[UDDebugger classNamed:@"lldb"] launchArgumentsForProgram:@"/p" arguments:@[ @"a" ]
                                                                         directory:@"/d" environment:@{ @"K": @"v" }];
    XCTAssertEqualObjects(lldb[@"env"], @[ @"K=v" ], @"lldb-dap: NAME=value");
    XCTAssertEqualObjects(lldb[@"initCommands"], @[ @"settings set target.display-runtime-support-values true" ], @"self among the locals");
    NSDictionary *gdb = [[UDDebugger classNamed:@"gdb"] launchArgumentsForProgram:@"/p" arguments:@[ @"a" ]
                                                                       directory:@"/d" environment:@{ @"K": @"v" }];
    XCTAssertEqualObjects(gdb[@"env"], @{ @"K": @"v" });
    XCTAssertEqualObjects(gdb[@"program"], @"/p");
    XCTAssertEqualObjects(gdb[@"args"], @[ @"a" ]);
    XCTAssertEqualObjects(gdb[@"cwd"], @"/d");
    XCTAssertEqualObjects([[UDDebugger classOfAdapterCommand:@[ @"/usr/bin/lldb-dap-18" ]] name], @"lldb");
    XCTAssertEqualObjects([[UDDebugger classOfAdapterCommand:(@[ @"/usr/bin/gdb", @"-i", @"dap" ])] name], @"gdb");
    XCTAssertEqualObjects([[UDDebugger classNamed:@"gdb"] adapterCommandWithExecutable:@"/opt/gdb"], (@[ @"/opt/gdb", @"-i", @"dap" ]),
                          @"launch.json's miDebuggerPath");
    XCTAssertEqualObjects([UDDebugger adapterCommandForDebugger:@[ @"my-adapter" ]], @[ @"my-adapter" ],
                          @"an adapter the project names, as it is");
    XCTAssertNotNil([UDToolLocator pathOfTool:@"sh"], @"found on PATH");
}

- (void)testAFilePackageIsOneFileThatOpensAsItsMainFile {
    static BOOL registered;
    if (!registered) [[UDLanguageModeRegistry sharedRegistry] registerExtension:[[UDPackagesTestExtension alloc] init]];
    registered = YES;
    [self write:@"one\n" to:@"Model.testpkg/main.txt"];
    [self write:@"two\n" to:@"Model.testpkg/more.txt"];
    [self write:@"first\n" to:@"Set.testpkgs/First.testpkg/main.txt"];
    [self write:@"second\n" to:@"Set.testpkgs/Second.testpkg/main.txt"];
    [self write:@"plain\n" to:@"Plain/file.txt"];
    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    UDDocumentWindowController *controller = workspace.windowControllers.firstObject;
    UDFileNavigatorViewController *navigator = controller.fileNavigator;
    NSOutlineView *outline = navigator.outlineView;
    id (^item)(NSString *) = ^id(NSString *name) {
        for (NSInteger row = 0; row < outline.numberOfRows; row++) {
            if ([[navigator URLOfRow:row].lastPathComponent isEqualToString:name]) return [outline itemAtRow:row];
        }
        return nil;
    };

    XCTAssertFalse([outline isExpandable:item(@"Model.testpkg")], @"one file");
    XCTAssertTrue([outline isExpandable:item(@"Plain")]);
    XCTAssertTrue([outline isExpandable:item(@"Set.testpkgs")], @"it has packages in it");

    // chosen: its main file, in a tab with the package's name
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:item(@"Model.testpkg")]] byExtendingSelection:NO];
    UDCodeDocument *opened = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(opened.fileURL.lastPathComponent, @"main.txt");
    XCTAssertEqualObjects(opened.displayName, @"Model.testpkg");
    XCTAssertEqualObjects(controller.editorTabs.selectedItem.title, @"Model.testpkg");

    // a package with packages: the one it stands for; and it expands to them
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:item(@"Set.testpkgs")]] byExtendingSelection:NO];
    opened = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(opened.fileURL.path.stringByDeletingLastPathComponent.lastPathComponent, @"Second.testpkg");
    XCTAssertEqualObjects(opened.displayName, @"Second.testpkg");
    [outline expandItem:item(@"Set.testpkgs")];
    XCTAssertNotNil(item(@"First.testpkg"));
    XCTAssertFalse([outline isExpandable:item(@"First.testpkg")]);

    // a plain folder opens nothing
    NSUInteger tabs = controller.editorTabs.items.count;
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)[outline rowForItem:item(@"Plain")]] byExtendingSelection:NO];
    XCTAssertEqual(controller.editorTabs.items.count, tabs);

    // revealed: the file's package is what is selected
    NSString *inner = [_folder stringByAppendingPathComponent:@"Model.testpkg/main.txt"];
    [navigator revealURL:[NSURL fileURLWithPath:inner]];
    XCTAssertEqualObjects([navigator URLOfRow:outline.selectedRow].lastPathComponent, @"Model.testpkg");

    // opened by its folder's URL, a tab for the file, not a project; the other
    // file in it has its own name
    NSString *more = [_folder stringByAppendingPathComponent:@"Model.testpkg/more.txt"];
    tabs = controller.editorTabs.items.count;
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Model.testpkg"] isDirectory:YES]];
    XCTAssertEqual(controller.editorTabs.items.count, tabs + 1);
    [controller openURLInNewTab:[NSURL fileURLWithPath:more]];
    opened = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(opened.displayName, @"more.txt", @"not what the package stands for");

    [controller close];
    [workspace close];

    // as a document, as from the command line: the file, under the package's
    // name, and what a save writes is not the folder
    NSError *error = nil;
    NSURL *package = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Model.testpkg"] isDirectory:YES];
    UDWorkspace *document = [[UDWorkspace alloc] initWithContentsOfURL:package ofType:@"public.folder" error:&error];
    XCTAssertNotNil(document, @"%@", error);
    XCTAssertEqualObjects(document.fileURL.lastPathComponent, @"main.txt");
    XCTAssertEqualObjects(document.displayName, @"Model.testpkg");
    XCTAssertNil(document.project, @"not a project");
    [document close];
}

- (void)testOpenFolderShowsItsFilesAndOpensOneInATab {
    [self write:@"int main(void) { return 0; }\n" to:@"main.c"];
    [self write:@"{}\n" to:@"Sources/Model/model.json"];
    [self write:@"x" to:@".hidden"];
    [[NSFileManager defaultManager] createDirectoryAtPath:[_folder stringByAppendingPathComponent:@".git"]
                              withIntermediateDirectories:YES attributes:nil error:NULL];

    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    XCTAssertNotNil(workspace.project);
    UDDocumentWindowController *controller = workspace.windowControllers.firstObject;
    XCTAssertNotNil(controller.fileNavigator, @"the project's files in the navigator");
    XCTAssertFalse([controller.projectHost isHidden]);
    XCTAssertTrue([controller.filesTable.enclosingScrollView isHidden], @"instead of the open files");
    XCTAssertEqualObjects(controller.window.title, _folder.lastPathComponent);
    XCTAssertEqual(controller.editorTabs.items.count, 0u, @"no untitled tab in a project");

    NSOutlineView *outline = controller.fileNavigator.outlineView;
    NSMutableArray *names = [NSMutableArray array];
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        [names addObject:[controller.fileNavigator URLOfRow:row].lastPathComponent];
    }
    XCTAssertEqualObjects(names, (@[ @"Sources", @"main.c" ]), @"folders first; hidden files and .git left out");

    // a file deep in it, revealed, and chosen: its tab
    NSURL *model = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Sources/Model/model.json"]];
    [controller.fileNavigator revealURL:model];
    XCTAssertEqualObjects([controller.fileNavigator URLOfRow:outline.selectedRow].path, model.path);
    XCTAssertEqual(controller.editorTabs.items.count, 1u, @"a file selected is opened, as VS Code's Explorer does");
    UDCodeDocument *opened = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(opened.fileURL.lastPathComponent, @"model.json");

    // a new file, listed after a reload, what was expanded kept so
    [self write:@"[]\n" to:@"Sources/Model/more.json"];
    [controller.fileNavigator reload];
    BOOL listed = NO;
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        listed = listed || [[controller.fileNavigator URLOfRow:row].lastPathComponent isEqualToString:@"more.json"];
    }
    XCTAssertTrue(listed, @"Sources/Model still expanded, with the new file in it");

    // the same folder again: the window it has
    XCTAssertEqual([delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]], workspace);
    [controller close];
    [workspace close];
}

/// File › Open… chooses a folder as well as a file: the folder opens as a
/// project (its window, the one it has once it is open), noted among the
/// recent documents for Open Recent; a file is a document's.
- (void)testOpenOpensAFolderAsAProject {
    [self write:@"int main(void) { return 0; }\n" to:@"main.c"];
    UDRecentsNotingController *documents = (UDRecentsNotingController *)[UDDocumentController sharedController];
    object_setClass(documents, [UDRecentsNotingController class]);
    NSURL *folder = [NSURL fileURLWithPath:_folder];
    NSURL *file = [folder URLByAppendingPathComponent:@"main.c"];
    XCTAssertNil([documents documentURLForURL:folder], @"a project");
    XCTAssertEqualObjects([documents documentURLForURL:file], file);

    __block NSDocument *opened = nil;
    __block BOOL wasOpen = YES;
    [documents openDocumentWithContentsOfURL:folder display:YES completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        opened = document;
        wasOpen = alreadyOpen;
    }];
    XCTAssertTrue([opened isKindOfClass:[UDWorkspace class]], @"%@", opened);
    XCTAssertFalse(wasOpen);
    NSURL *projectFolder = ((UDWorkspace *)opened).project.folderURL;
    XCTAssertEqualObjects(projectFolder.path, [[UDProject alloc] initWithFolderURL:folder].folderURL.path);
    XCTAssertEqualObjects(documents.noted, @[ projectFolder ], @"for Open Recent");
    XCTAssertEqual([documents workspaceOfFolderURL:folder], opened);

    [documents openDocumentWithContentsOfURL:folder display:YES completionHandler:^(NSDocument *document, BOOL alreadyOpen, NSError *error) {
        XCTAssertEqual(document, opened, @"the window it has");
        XCTAssertTrue(alreadyOpen);
    }];
    [opened close];
    XCTAssertNil([documents workspaceOfFolderURL:folder]);
    objc_setAssociatedObject(documents, @selector(noted), nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    object_setClass(documents, [UDDocumentController class]);
}

/// File › Close Other Tabs: every tab but the selected one. Show in Finder
/// and Open with External Editor are for a tab's file.
- (void)testCloseOtherTabsKeepsTheSelectedOne {
    [self write:@"{}\n" to:@"a.json"];
    [self write:@"[]\n" to:@"b.json"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    NSMenuItem *closeOthers = [[NSMenuItem alloc] initWithTitle:@"Close Other Tabs" action:NSSelectorFromString(@"closeOtherEditorTabs:") keyEquivalent:@""];
    NSMenuItem *finder = [[NSMenuItem alloc] initWithTitle:@"Show in Finder" action:NSSelectorFromString(@"showInFinder:") keyEquivalent:@""];
    XCTAssertFalse([controller validateMenuItem:closeOthers], @"no tabs");
    XCTAssertFalse([controller validateMenuItem:finder], @"no file");
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"a.json"]]];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"b.json"]]];
    XCTAssertEqual(controller.editorTabs.items.count, 2u);
    XCTAssertTrue([controller validateMenuItem:closeOthers]);
    XCTAssertTrue([controller validateMenuItem:finder]);
    UDCodeDocument *kept = controller.editorTabs.selectedItem.representedObject;
    [controller closeOtherEditorTabs:nil];
    XCTAssertEqual(controller.editorTabs.items.count, 1u);
    XCTAssertEqual(controller.editorTabs.selectedItem.representedObject, kept);
    XCTAssertEqualObjects(kept.fileURL.lastPathComponent, @"b.json");
    XCTAssertFalse([controller validateMenuItem:closeOthers], @"no other tab");
    [controller close];
    [workspace close];
}

/// A file from outside (Finder's Open Documents event, `open -a`) opens as VS Code opens it: in a
/// tab of the project window whose folder holds it, the innermost, else of
/// the frontmost window.
- (void)testAFileFromOutsideOpensInTheWindowOfItsFolder {
    [self write:@"{}\n" to:@"outer.json"];
    [self write:@"{}\n" to:@"Inner/inner.json"];
    NSString *elsewhere = UDRealPath([NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString]);
    [[NSFileManager defaultManager] createDirectoryAtPath:elsewhere withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *loose = [elsewhere stringByAppendingPathComponent:@"loose.json"];
    [@"{}\n" writeToFile:loose atomically:YES encoding:NSUTF8StringEncoding error:NULL];

    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *outerProject = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    UDWorkspace *innerProject = [delegate openFolderAtURL:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Inner"]]];
    UDDocumentWindowController *outer = outerProject.windowControllers.firstObject;
    UDDocumentWindowController *inner = innerProject.windowControllers.firstObject;
    [inner.window orderFront:nil];
    [outer.window orderFront:nil];
    NSUInteger documents = [[[NSDocumentController sharedDocumentController] documents] count];

    XCTAssertTrue([delegate application:NSApp openFile:[_folder stringByAppendingPathComponent:@"Inner/inner.json"]]);
    XCTAssertEqualObjects([inner.editorTabs.selectedItem.representedObject fileURL].lastPathComponent, @"inner.json",
                          @"the innermost folder's window, though the other is in front");
    XCTAssertEqual(outer.editorTabs.items.count, 0u);

    [outer.window orderFront:nil];
    UDDocumentWindowController *frontmost = nil;
    for (NSWindow *window in NSApp.orderedWindows) {
        if ([window.windowController isKindOfClass:[UDDocumentWindowController class]]) {
            frontmost = window.windowController;
            break;
        }
    }
    XCTAssertNotNil(frontmost);
#if defined(__APPLE__)
    NSAppleEventDescriptor *files = [NSAppleEventDescriptor listDescriptor];
    [files insertDescriptor:[NSAppleEventDescriptor descriptorWithDescriptorType:typeFileURL
                                                                            data:[[NSURL fileURLWithPath:loose].absoluteString dataUsingEncoding:NSUTF8StringEncoding]]
                    atIndex:1];
    NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass:kCoreEventClass eventID:kAEOpenDocuments
                                                                    targetDescriptor:nil returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
    [event setParamDescriptor:files forKeyword:keyDirectObject];
    [delegate _openDocuments:event withReplyEvent:[NSAppleEventDescriptor nullDescriptor]];
#else
    XCTAssertTrue([delegate application:NSApp openFile:loose]);
#endif
    XCTAssertEqualObjects([frontmost.editorTabs.selectedItem.representedObject fileURL].lastPathComponent, @"loose.json",
                          @"no folder holds it: the frontmost window (as the window server orders them)");
    XCTAssertEqual([[[NSDocumentController sharedDocumentController] documents] count], documents, @"no window of its own");

    [inner close];
    [innerProject close];
    [outer close];
    [outerProject close];
    [[NSFileManager defaultManager] removeItemAtPath:elsewhere error:NULL];
}

/// The diagnostics' messages of @a document.
- (NSString *)messagesOf:(UDCodeDocument *)document {
    return [[document.diagnosticStore.allDiagnostics valueForKey:@"message"] componentsJoinedByString:@" | "];
}

/// clangd, the existing language server, for the project's C and
/// Objective-C: one process for the project, its errors in the editor, a
/// GNUstep or Cocoa header found without compile commands (its fallback flags).
- (void)testClangdIsTheProjectsLanguageServer {
    if (![UDToolLocator pathOfLLVMTool:@"clangd"]) {
        NSLog(@"UDProjectTests: no clangd here; its case checks nothing");
        return;
    }
    [self write:@"int main(void) {\n    return undefined_name;\n}\n" to:@"main.c"];
    [self write:@"#import <Foundation/Foundation.h>\n\nint twice(int n) {\n    NSString *s = @\"x\";\n    return n * 2 + (int)s.length + undefined_in_m;\n}\n"
             to:@"Sources/twice.m"];
    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    UDDocumentWindowController *controller = workspace.windowControllers.firstObject;

    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"main.c"]]];
    UDCodeDocument *c = controller.editorTabs.selectedItem.representedObject;
    UDRunUntil([[self messagesOf:c] containsString:@"undefined_name"], 30);
    XCTAssertTrue([[self messagesOf:c] containsString:@"undefined_name"], @"clangd's error: %@", [self messagesOf:c]);

    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Sources/twice.m"]]];
    UDCodeDocument *m = controller.editorTabs.selectedItem.representedObject;
    // its own error said: clangd has parsed it, with Foundation found
    UDRunUntil([[self messagesOf:m] containsString:@"undefined_in_m"], 30);
    XCTAssertTrue([[self messagesOf:m] containsString:@"undefined_in_m"], @"clangd's error: %@", [self messagesOf:m]);
    XCTAssertFalse([[self messagesOf:m] containsString:@"not found"], @"Foundation found: %@", [self messagesOf:m]);
    XCTAssertEqual([[controller valueForKey:@"projectServers"] count], 1u, @"one clangd for the project");

    [controller close];
    [workspace close];
}

/// A file reached by another path to it (a link to the project's folder;
/// on Windows a short name, C:/Users/ARTYOM~1) is opened by its real path:
/// the project's, as its folder is known, and its language server's.
- (void)testAFileReachedByAnotherPathIsTheProjects {
    [self write:@"notes\n" to:@"notes.txt"];
    NSString *link = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    if (![[NSFileManager defaultManager] createSymbolicLinkAtPath:link withDestinationPath:_folder error:NULL]) {
        NSLog(@"UDProjectTests: no symbolic link here; its case checks nothing");
        return;
    }
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[link stringByAppendingPathComponent:@"notes.txt"]]];
    UDCodeDocument *document = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(document.fileURL.path, [controller.project.folderURL.path stringByAppendingPathComponent:@"notes.txt"]);
    [controller close];
    [workspace close];
    [[NSFileManager defaultManager] removeItemAtPath:link error:NULL];
}

// ---------------------------------------------------------------------------
// MARK: - Building, running, debugging
// ---------------------------------------------------------------------------

/// A C project make builds: hello.c, its program "hello".
- (void)writeCProjectWith:(NSString *)source {
    [self write:@"hello: hello.c\n\tcc -g -O0 -o hello hello.c\n\nclean:\n\trm -f hello\n" to:@"Makefile"];
    [self write:source to:@"hello.c"];
    NSString *debugger = NSProcessInfo.processInfo.environment[@"UD_TEST_DEBUGGER"];
    // a debugger by name ("gdb", "lldb"), or an adapter's path
    NSString *named = !debugger.length ? @""
                    : [@[ @"gdb", @"lldb" ] containsObject:debugger] ? [NSString stringWithFormat:@", \"debugger\": \"%@\"", debugger]
                    : [NSString stringWithFormat:@", \"debugger\": [\"%@\"]", debugger];
    [self write:[NSString stringWithFormat:@"{ \"run\": { \"program\": \"hello\", \"arguments\": \"one \\\"two words\\\"\" }%@ }", named]
             to:@".udcode/settings.json"];
}

- (UDDocumentWindowController *)openProject:(UDWorkspace * __strong *)workspace {
    AppDelegate *delegate = [[AppDelegate alloc] init];
    *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    UDDocumentWindowController *controller = (*workspace).windowControllers.firstObject;
    [controller.breakpoints removeAllBreakpoints];
    return controller;
}

/// The Issues navigator, as Xcode's: an error's red mark, a warning's
/// yellow one, a file's issues counted by kind; not edited by a double-click;
/// a file with none not listed; a long message wrapped, whole, its tool tip
/// too.
- (void)testIssuesAreErrorsOrWarningsAsTheyAre {
    UDDiagnosticStore *store = [[UDDiagnosticStore alloc] init];
    [store setDiagnostics:@[ [[UDDiagnosticItem alloc] initWithLine:3 column:1 message:@"unused variable 'x'"
                                                          severity:UDDiagnosticSeverityWarning source:UDDiagnosticSourceBuild],
                             [[UDDiagnosticItem alloc] initWithLine:7 column:1 message:@"undeclared identifier"
                                                          severity:UDDiagnosticSeverityError source:UDDiagnosticSourceBuild],
                             [[UDDiagnosticItem alloc] initWithLine:9 column:1 message:@"unused function"
                                                          severity:UDDiagnosticSeverityWarning source:UDDiagnosticSourceBuild] ]
                forSource:UDDiagnosticSourceBuild];
    UDErrorsViewController *issues = [[UDErrorsViewController alloc] init];
    (void)issues.view;
    [issues setStores:@[ [[UDDiagnosticStore alloc] init], store ] displayNames:@[ @"Clean.m", @"UDVM.m" ]];
    NSOutlineView *outline = [issues valueForKey:@"outlineView"];
    NSTableColumn *column = outline.tableColumns.firstObject;
    id file = [outline itemAtRow:0];
    XCTAssertEqualObjects([issues outlineView:outline objectValueForTableColumn:column byItem:file], @"UDVM.m (1 error, 2 warnings)");
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    for (NSInteger row = 1; row < outline.numberOfRows; row++) {
        id value = [issues outlineView:outline objectValueForTableColumn:column byItem:[outline itemAtRow:row]];
        [rows addObject:[value isKindOfClass:[NSAttributedString class]] ? [value string] : value];
    }
    XCTAssertEqual(rows.count, 3u);
    for (NSString *row in rows) {
        BOOL warning = [row containsString:@"unused"];
        XCTAssertTrue([row hasPrefix:warning ? @"\u25B2 Line" : @"\u25CF Line"], @"%@", row);
    }
    XCTAssertFalse([issues outlineView:outline shouldEditTableColumn:column item:[outline itemAtRow:1]], @"a double-click goes to it");
    XCTAssertFalse(column.isEditable);
    XCTAssertEqual(outline.numberOfRows, 4, @"no row for a file with no issues");

    NSString *message = @"Call to undeclared function 'RELEASE'; ISO C99 and later do not support implicit function declarations";
    UDDiagnosticItem *longOne = [[UDDiagnosticItem alloc] initWithLine:2 column:1 message:message
                                                              severity:UDDiagnosticSeverityError source:UDDiagnosticSourceBuild];
    [store setDiagnostics:@[ longOne ] forSource:UDDiagnosticSourceBuild];
    column.width = 200;
    id issue = [outline itemAtRow:1];
    XCTAssertEqualObjects(issue, longOne);
    XCTAssertGreaterThan([issues outlineView:outline heightOfRowByItem:issue], 1.5 * [issues outlineView:outline heightOfRowByItem:[outline itemAtRow:0]],
                         @"wrapped over lines, not cut");
    NSRect rect = NSZeroRect;
    XCTAssertEqualObjects([issues outlineView:outline toolTipForCell:[column dataCellForRow:1] rect:&rect tableColumn:column
                                         item:issue mouseLocation:NSZeroPoint], message);
}

/// A document's issues marked by the scroller as what they are: an error
/// red, a warning orange, a note not at all.
- (void)testAnIssuesMarkIsOfItsKind {
    [self write:@"int a;\nint b;\nint c;\nint d;\n" to:@"main.c"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"main.c"]]];
    UDCodeDocument *document = controller.editorTabs.selectedItem.representedObject;
    [document.diagnosticStore setDiagnostics:@[ [[UDDiagnosticItem alloc] initWithLine:1 column:1 message:@"unused variable 'a'"
                                                                             severity:UDDiagnosticSeverityWarning source:UDDiagnosticSourceBuild],
                                                [[UDDiagnosticItem alloc] initWithLine:2 column:1 message:@"note: declared here"
                                                                             severity:UDDiagnosticSeverityInfo source:UDDiagnosticSourceBuild] ]
                                   forSource:UDDiagnosticSourceBuild];
    UDCodeEditorViewController *editor = [(id<UDWorkbench>)controller selectedEditor];
    [editor placeMarks];
    XCTAssertEqual(editor.gutterView.errorFractions.count, 0u, @"no error's red mark for a warning");
    XCTAssertEqual(editor.gutterView.warningFractions.count, 1u);
    [controller close];
    [workspace close];
}

- (void)testABuildsErrorsAreIssuesOfTheirFiles {
    NSString *path = nil;
    UDDiagnosticItem *item = [UDBuildRunner diagnosticOfLine:@"src/a.c:12:5: error: use of undeclared identifier 'x'"
                                                    inFolder:@"/p" path:&path];
    XCTAssertEqualObjects(path, @"/p/src/a.c");
    XCTAssertEqual(item.line, 12);
    XCTAssertEqual(item.column, 4);
    XCTAssertEqual(item.severity, UDDiagnosticSeverityError);
    XCTAssertEqualObjects(item.message, @"use of undeclared identifier 'x'");
    XCTAssertEqual([UDBuildRunner diagnosticOfLine:@"b.m:3: warning: unused" inFolder:@"/p" path:&path].severity,
                   UDDiagnosticSeverityWarning);
    XCTAssertNil([UDBuildRunner diagnosticOfLine:@"make: *** [all] Error 1" inFolder:@"/p" path:&path]);

    [self writeCProjectWith:@"int main(void) {\n    return undefined_here;\n}\n"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller build:nil];
    XCTAssertTrue(controller.buildRunner.running || controller.buildRunner.command != nil);
    UDRunUntil(!controller.buildRunner.running, 60);
    XCTAssertFalse(controller.buildRunner.succeeded, @"%@", controller.buildRunner.output);
    XCTAssertEqual(controller.buildRunner.errorCount, 1u, @"%@", controller.buildRunner.output);
    UDDiagnosticStore *store = controller.buildRunner.diagnostics[[_folder stringByAppendingPathComponent:@"hello.c"].stringByStandardizingPath];
    XCTAssertEqual(store.allDiagnostics.firstObject.line, 2, @"the error, in hello.c's store: %@", controller.buildRunner.diagnostics);

    // opened, the file has it as its own
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"hello.c"]]];
    [controller build:nil];
    UDRunUntil(!controller.buildRunner.running, 60);
    UDCodeDocument *hello = controller.editorTabs.selectedItem.representedObject;
    BOOL built = NO;
    for (UDDiagnosticItem *issue in hello.diagnosticStore.allDiagnostics) built = built || [issue.source isEqual:UDDiagnosticSourceBuild];
    XCTAssertTrue(built, @"the build's error in the editor's store: %@", hello.diagnosticStore.allDiagnostics);
    [controller close];
    [workspace close];
}

- (void)testABuildSystemReadsItsToolsOwnLines {
    [UDBuildSystem registerClass:[UDToolBuildSystem class]];
    [self write:@"" to:@"Toolfile"];
    UDProject *project = self.project;
    XCTAssertTrue([project.buildSystem isKindOfClass:[UDToolBuildSystem class]]);
    UDBuildRunner *runner = [[UDBuildRunner alloc] initWithProject:project];
    XCTAssertTrue([runner runCommand:project.buildCommand]);
    UDRunUntil(!runner.running, 60);
    XCTAssertEqual(runner.errorCount, 1u, @"%@", runner.output);
    XCTAssertEqual(runner.warningCount, 1u, @"a compiler's line is read as ever: %@", runner.output);
    UDDiagnosticItem *issue = runner.diagnostics[[_folder stringByAppendingPathComponent:@"main.tool"]].allDiagnostics.firstObject;
    XCTAssertEqual(issue.line, 7);
    XCTAssertEqualObjects(issue.message, @"no such thing");
    XCTAssertNotNil(runner.diagnostics[[_folder stringByAppendingPathComponent:@"other.c"]]);
}

- (void)testADebuggerSaysWhatItRunsOfAProgram {
    [self write:@"<html></html>" to:@"index.html"];
    NSString *page = [_folder stringByAppendingPathComponent:@"index.html"];
    XCTAssertNil([UDDebugger programAtPath:page], @"no executable");
    XCTAssertEqualObjects([UDPageDebugger programAtPath:page], page);
    XCTAssertNil([UDPageDebugger programAtPath:[_folder stringByAppendingPathComponent:@"none.html"]]);
}

- (void)testRunBuildsThenDebugsTheProgramStoppingAtABreakpoint {
    if (![UDDebugger adapterCommandForDebugger:nil]) {
        NSLog(@"UDProjectTests: neither lldb-dap nor gdb here; the debugging case checks nothing");
        return;
    }
    [self writeCProjectWith:@"#include <stdio.h>\n"
                            @"int main(int argc, char **argv) {\n"
                            @"    int count = argc;\n"
                            @"    printf(\"hello %d\\n\", count);\n"
                            @"    return 0;\n"
                            @"}\n"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    NSString *hello = [_folder stringByAppendingPathComponent:@"hello.c"];
    [controller.breakpoints addBreakpointAtLine:4 inFile:hello];

    [controller startDebugging:nil];
    UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped && controller.debugSession.scopes.count > 0, 90);
    XCTAssertTrue(controller.buildRunner.succeeded, @"built first: %@", controller.buildRunner.output);
    UDDebugSession *session = controller.debugSession;
    UDBreakpoint *set = [controller.breakpoints breakpointAtLine:4 inFile:hello];
    XCTAssertEqual(session.state, UDDebugSessionStateStopped, @"stopped at the breakpoint (%@, verified %d: %@): %@",
                   set.path, set.verified, set.message, session.consoleText);
    XCTAssertEqual(session.selectedFrame.line, 4);
    // in whichever scope the debugger has it (lldb: Locals first; gdb: Arguments, then Locals)
    UDDebugVariable *count = nil;
    for (UDDebugVariable *scope in session.scopes) {
        if (scope.expensive) continue;
        [session loadChildrenOfVariable:scope];
        UDRunUntil(scope.children != nil, 20);
        for (UDDebugVariable *variable in scope.children) if ([variable.name isEqualToString:@"count"]) count = variable;
    }
    XCTAssertEqualObjects(count.value, @"3", @"the program and its two arguments: %@", [session.scopes valueForKey:@"children"]);

    [session continueExecution];
    UDRunUntil(session.state == UDDebugSessionStateEnded, 30);
    XCTAssertEqual(session.state, UDDebugSessionStateEnded);
    XCTAssertTrue([session.consoleText containsString:@"hello 3"], @"its output in the console: %@", session.consoleText);
    [controller.breakpoints removeAllBreakpoints];
    [controller close];
    [workspace close];
}

/// An Objective-C object's ivars, stopped in one of its methods, as its
/// runtime laid them out: clang's debug information puts a non-fragile
/// ivar at offset 0, and only a debugger that asks the runtime (lldb)
/// reads the ivar itself rather than the object's class pointer.
- (void)testAnObjectsIvarsAreReadWhereTheRuntimePutThem {
#ifdef GNUSTEP
    NSArray<NSString *> *adapter = [UDDebugger adapterCommandForDebugger:nil];
    if (![adapter.firstObject.lastPathComponent hasPrefix:@"lldb"]) {
        NSLog(@"UDProjectTests: no lldb-dap first here; the ivars case checks nothing");
        return;
    }
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nTOOL_NAME = counter\ncounter_OBJC_FILES = main.m\n"
                @"include $(GNUSTEP_MAKEFILES)/tool.make\n" to:@"GNUmakefile"];
    [self write:@"#import <Foundation/Foundation.h>\n"
                @"@interface Counter : NSObject {\n    int _count;\n    long _total;\n}\n- (void)bump;\n@end\n"
                @"@implementation Counter\n"
                @"- (void)bump {\n"
                @"    _count = 42;\n"
                @"    _total = 7;\n"
                @"    NSLog(@\"bumped %d\", _count);\n"
                @"}\n"
                @"@end\n"
                @"int main(void) {\n    Counter *counter = [Counter new];\n    [counter bump];\n    return 0;\n}\n" to:@"main.m"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    NSString *main = [_folder stringByAppendingPathComponent:@"main.m"];
    [controller.breakpoints addBreakpointAtLine:12 inFile:main];
    [controller startDebugging:nil];
    UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped && controller.debugSession.scopes.count > 0, 120);
    UDDebugSession *session = controller.debugSession;
    XCTAssertEqual(session.state, UDDebugSessionStateStopped, @"%@ %@", controller.buildRunner.output, session.consoleText);
    UDDebugVariable *me = nil;
    for (UDDebugVariable *scope in session.scopes) {
        if (scope.expensive) continue;
        [session loadChildrenOfVariable:scope];
        UDRunUntil(scope.children != nil, 20);
        for (UDDebugVariable *variable in scope.children) if ([variable.name isEqualToString:@"self"]) me = variable;
    }
    XCTAssertNotNil(me, @"stopped at %@:%ld (%@): %@ %@", session.selectedFrame.name, (long)session.selectedFrame.line,
                    session.selectedThread.stopReason, [session.scopes valueForKey:@"name"], session.consoleText);
    [session loadChildrenOfVariable:me];
    UDRunUntil(me.children != nil, 20);
    NSMutableDictionary *ivars = [NSMutableDictionary dictionary];
    for (UDDebugVariable *ivar in me.children) if (ivar.value) ivars[ivar.name] = ivar.value;
    XCTAssertEqualObjects(ivars[@"_count"], @"42", @"%@", ivars);
    XCTAssertEqualObjects(ivars[@"_total"], @"7", @"%@", ivars);

    [session continueExecution];
    UDRunUntil(session.state == UDDebugSessionStateEnded, 30);
    [controller.breakpoints removeAllBreakpoints];
    [controller close];
    [workspace close];
#endif
}

- (void)testRunWithoutDebuggingRunsItItsOutputInTheConsole {
    if (![UDDebugger adapterCommandForDebugger:nil]) return;
    [self writeCProjectWith:@"#include <stdio.h>\nint main(int argc, char **argv) {\n    printf(\"plain %d\\n\", argc);\n    return 0;\n}\n"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller.breakpoints addBreakpointAtLine:3 inFile:[_folder stringByAppendingPathComponent:@"hello.c"]];
    [controller runWithoutDebugging:nil];
    UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 90);
    XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateEnded, @"ran to its end, its breakpoint not stopping it");
    XCTAssertTrue([controller.debugSession.consoleText containsString:@"plain 3"], @"%@", controller.debugSession.consoleText);
    [controller.breakpoints removeAllBreakpoints];

    // Product › Perform Action › Run Without Building: the program as it is, no build first
    [controller runWithoutBuilding:nil];
    XCTAssertFalse(controller.buildRunner.running, @"not built");
    UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded && [controller.debugSession.consoleText containsString:@"plain"], 90);
    XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateEnded);
    [controller close];
    [workspace close];
}

/// The settings sheet, once it shows: what it shows noted, the program
/// named, OK. Until then, asked again.
- (void)answerSettingsSheet {
    UDProjectSettingsController *sheet = _sheetController.projectSettings;
    if (!sheet) {
        [self performSelector:@selector(answerSettingsSheet) withObject:nil afterDelay:0.2
                      inModes:@[ NSDefaultRunLoopMode, NSModalPanelRunLoopMode ]];
        return;
    }
    _sheetBuild = sheet.buildField.stringValue;
    _sheetPlaceholder = [sheet.buildField.cell placeholderString] ?: @"";
    sheet.programField.stringValue = @"hello";
    [sheet.debuggerPopUp selectItemWithTag:0];
    [sheet ok:nil];
}

/// Project Settings: what is guessed shown, this system's section written
/// (the other's kept); a Run with nothing to run asks there, then runs.
- (void)testProjectSettingsAskWhatToRunForThisSystem {
    [self writeCProjectWith:@"#include <stdio.h>\nint main(void) {\n    printf(\"settled\\n\");\n    return 0;\n}\n"];
    // no program said, and the other system's section to keep
    NSString *other = [UDProjectPlatformKey isEqualToString:@"macos"] ? @"gnustep" : @"macos";
    [self write:[NSString stringWithFormat:@"{ \"%@\": { \"build\": \"make other\" } }", other] to:@".udcode/settings.json"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];

    // the sheet answered when it shows (on GNUstep it runs a modal loop of its own)
    _sheetController = controller;
    [self performSelector:@selector(answerSettingsSheet) withObject:nil afterDelay:0.2
                  inModes:@[ NSDefaultRunLoopMode, NSModalPanelRunLoopMode ]];
    [controller runWithoutDebugging:nil];
    UDRunUntil(_sheetPlaceholder != nil && controller.projectSettings == nil, 60);
    XCTAssertEqualObjects(_sheetBuild, @"", @"nothing set here");
    XCTAssertEqualObjects(_sheetPlaceholder, @"make", @"what is guessed, shown");

    NSDictionary *saved = controller.project.settings;
    XCTAssertEqualObjects(saved[UDProjectPlatformKey][@"run"][@"program"], @"hello", @"this system's section");
    XCTAssertEqualObjects(saved[other][@"build"], @"make other", @"the other's kept");
    XCTAssertEqualObjects(controller.project.runProgram, [_folder stringByAppendingPathComponent:@"hello"].stringByStandardizingPath);

    // and the Run that asked goes on
    if ([UDDebugger adapterCommandForDebugger:nil]) {
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 60);
        XCTAssertTrue([controller.debugSession.consoleText containsString:@"settled"], @"%@", controller.debugSession.consoleText);
    }
    [controller close];
    [workspace close];
}

/// Xcode's Code Review, in the file's tab: its editor (the same one) on the
/// left, the file as saved on the right, read-only, following the file; and
/// back. Two files: the file navigator's Select for Compare, then Compare
/// with “…”, a tab of its own (VS Code's), both sides editable.
- (void)testCodeReviewAndComparingTwoFiles {
    [self write:@"one\ntwo\n" to:@"a.txt"];
    [self write:@"one\n2\n" to:@"b.txt"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    NSURL *a = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"a.txt"]];
    NSURL *b = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"b.txt"]];
    [controller openURLInNewTab:a];
    UDTabBarItem *item = controller.editorTabs.selectedItem;
    UDCodeEditorViewController *editor = (UDCodeEditorViewController *)[controller.editorTabs viewControllerForItem:item];
    UDCodeDocument *document = item.representedObject;
    [document.textModel applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:PTRangeMake(3, 1, 3, 1) text:@"three\n"] ]];

    [controller toggleCodeReview:nil];
    XCTAssertEqual(controller.editorTabs.selectedItem, item, @"in its tab");
    XCTAssertEqualObjects(item.title, @"a.txt");
    UDDiffEditorViewController *review = (UDDiffEditorViewController *)[controller.editorTabs viewControllerForItem:item];
    XCTAssertTrue([review isKindOfClass:[UDDiffEditorViewController class]]);
    XCTAssertEqual(review.modifiedEditor, editor, @"the tab's own editor");
    XCTAssertEqual(review.view.subviews.firstObject, editor.view, @"on the left (Xcode's)");
    XCTAssertFalse(review.originalEditor.textView.isEditable);
    XCTAssertEqual(review.diff.changes.count, 1u, @"the line typed");

    [controller saveDocument:nil];
    UDRunUntil(review.diff.changes.count == 0, 2.0);
    XCTAssertEqual(review.diff.changes.count, 0u, @"saved: the right side follows the file");

    [controller toggleCodeReview:nil];
    XCTAssertEqual([controller.editorTabs viewControllerForItem:item], editor, @"the editor alone again");
    XCTAssertEqualObjects(editor.textView.viewZones, @{});
    XCTAssertNotNil(editor.view.window);

    id<UDFileNavigatorDelegate> navigator = (id<UDFileNavigatorDelegate>)controller;
    NSArray<NSMenuItem *> *menu = [navigator fileNavigator:controller.fileNavigator menuItemsForURL:a];
    XCTAssertEqualObjects([menu valueForKey:@"title"], @[ @"Select for Compare" ]);
    [NSApp sendAction:menu[0].action to:menu[0].target from:menu[0]];
    menu = [navigator fileNavigator:controller.fileNavigator menuItemsForURL:b];
    XCTAssertEqualObjects([menu valueForKey:@"title"], (@[ @"Select for Compare", @"Compare with “a.txt”" ]));
    [NSApp sendAction:menu[1].action to:menu[1].target from:menu[1]];
    UDTabBarItem *compared = controller.editorTabs.selectedItem;
    XCTAssertEqualObjects(compared.title, @"a.txt ↔ b.txt");
    UDDiffEditorViewController *both = (UDDiffEditorViewController *)[controller.editorTabs viewControllerForItem:compared];
    XCTAssertTrue(both.originalEditor.textView.isEditable);
    XCTAssertEqual(both.diff.changes.count, 1u);

    // closing the comparison leaves a.txt's tab; b.txt, shown only by it, goes
    XCTAssertTrue([controller.editorTabs closeItem:compared]);
    XCTAssertEqualObjects([controller.editorTabs.items valueForKey:@"title"], @[ @"a.txt" ]);
    [controller close];
    [workspace close];
}

/// Files changed by another program: an open file with no edits of its own
/// takes the new text (only what differs replaced); one with edits keeps them;
/// a new file is listed.
- (void)testChangesMadeElsewhereShow {
    [self write:@"first line\nsecond line\n" to:@"notes.txt"];
    [self write:@"mine\n" to:@"edited.txt"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    XCTAssertTrue([[controller valueForKey:@"fileWatcher"] isWatching], @"the system's watching started");

    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"notes.txt"]]];
    UDCodeDocument *notes = controller.editorTabs.selectedItem.representedObject;
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"edited.txt"]]];
    UDCodeDocument *edited = controller.editorTabs.selectedItem.representedObject;
    UDPosition end = [edited.textModel getPositionAt:[edited.textModel getLength]];
    [edited.textModel applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:PTRangeMake(end.line, end.column, end.line, end.column)
                                                                      text:@"typed\n"] ]];
    XCTAssertTrue(edited.isModified);

    // another program writes
    [self write:@"first line\nchanged line\n" to:@"notes.txt"];
    [self write:@"theirs\n" to:@"edited.txt"];
    [self write:@"new\n" to:@"Sources/added.txt"];
    UDRunUntil([[notes.textModel getValue] isEqualToString:@"first line\nchanged line\n"], 10);
    XCTAssertEqualObjects([notes.textModel getValue], @"first line\nchanged line\n", @"read again");
    XCTAssertFalse(notes.isModified, @"as on disk");
    XCTAssertEqualObjects([edited.textModel getValue], @"mine\ntyped\n", @"its own edits kept");

    NSOutlineView *outline = controller.fileNavigator.outlineView;
    [controller.fileNavigator revealURL:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"Sources/added.txt"]]];
    XCTAssertEqualObjects([controller.fileNavigator URLOfRow:outline.selectedRow].lastPathComponent, @"added.txt", @"listed");
    [controller close];
    [workspace close];
}

// ---------------------------------------------------------------------------
// MARK: - VS Code's tasks.json and launch.json
// ---------------------------------------------------------------------------

- (void)testTasksAndLaunchJSONAreReadAsVSCodeReadsThem {
    [self write:@"// VS Code's own comments\n"
                @"{ \"version\": \"2.0.0\",\n"
                @"  \"tasks\": [\n"
                @"    { \"label\": \"prepare\", \"type\": \"shell\", \"command\": \"echo prep\", },  /* a trailing comma */\n"
                @"    { \"label\": \"build\", \"type\": \"shell\", \"command\": \"make\", \"args\": [\"-j4\", \"two words\"],\n"
                @"      \"group\": { \"kind\": \"build\", \"isDefault\": true }, \"dependsOn\": \"prepare\",\n"
                @"      \"options\": { \"cwd\": \"${workspaceFolder}/sub\", \"env\": { \"FLAVOR\": \"${env:HOME}\" } },\n"
                @"      \"osx\": { \"args\": [\"-j8\"] }, \"linux\": { \"args\": [\"-j2\"] } },\n"
                @"    { \"label\": \"test\", \"type\": \"process\", \"command\": \"./run tests\", \"group\": \"test\" }\n"
                @"  ]\n"
                @"}\n" to:@".vscode/tasks.json"];
    [self write:@"{ \"configurations\": [\n"
                @"  { \"name\": \"Hello (lldb)\", \"type\": \"lldb\", \"request\": \"launch\", \"program\": \"${workspaceFolder}/hello\",\n"
                @"    \"args\": [\"${fileBasenameNoExtension}\"], \"cwd\": \"${workspaceFolder}\", \"env\": { \"A\": \"1\" }, \"preLaunchTask\": \"build\" },\n"
                @"  { \"name\": \"Hello (gdb)\", \"type\": \"cppdbg\", \"request\": \"launch\", \"MIMode\": \"gdb\", \"program\": \"hello\",\n"
                @"    \"environment\": [ { \"name\": \"B\", \"value\": \"2\" } ] },\n"
                @"  { \"name\": \"Attach\", \"type\": \"lldb-dap\", \"request\": \"attach\", \"pid\": 42 },\n"
                @"  { \"name\": \"Node\", \"type\": \"node\", \"request\": \"attach\", \"port\": 9229 },\n"
                @"]}\n" to:@".vscode/launch.json"];
    UDTasks *tasks = [[UDTasks alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder]
                                         currentFileURL:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"main.c"]]];
    XCTAssertEqualObjects([tasks.tasks valueForKey:@"label"], (@[ @"prepare", @"build", @"test" ]), @"comments, trailing commas");
    UDTask *build = tasks.buildTask;
    XCTAssertEqualObjects(build.label, @"build", @"the default build task");
#ifdef __APPLE__
    XCTAssertEqualObjects(build.commandLine, @"make -j8", @"osx's args over the rest");
#else
    XCTAssertEqualObjects(build.commandLine, @"make -j2", @"linux's args over the rest");
#endif
    XCTAssertEqualObjects(build.directory, [_folder stringByAppendingPathComponent:@"sub"], @"${workspaceFolder}");
    // unset (Windows' Start menu sets no HOME), "" as VS Code has it
    XCTAssertEqualObjects(build.environment[@"FLAVOR"], NSProcessInfo.processInfo.environment[@"HOME"] ?: @"", @"${env:HOME}");
    NSString *line = [tasks commandLineRunning:build];
    XCTAssertTrue([line rangeOfString:@"echo prep"].location < [line rangeOfString:@"make -j"].location, @"dependsOn first: %@", line);
    XCTAssertEqualObjects([tasks taskLabelled:@"test"].commandLine, @"'./run tests'", @"a process's program, quoted");

    NSArray<UDLaunchConfiguration *> *configurations = tasks.configurations;
    XCTAssertEqual(configurations.count, 4u);
    XCTAssertEqualObjects(configurations[0].debugger, @"lldb");
    XCTAssertEqualObjects(configurations[0].program, [_folder stringByAppendingPathComponent:@"hello"]);
    XCTAssertEqualObjects(configurations[0].arguments, @[ @"main" ], @"${fileBasenameNoExtension}");
    XCTAssertEqualObjects(configurations[0].preLaunchTask, @"build");
    XCTAssertEqualObjects(configurations[1].debugger, @"gdb", @"cppdbg with gdb");
    XCTAssertEqualObjects(configurations[1].program, [_folder stringByAppendingPathComponent:@"hello"], @"relative: in the folder");
    XCTAssertEqualObjects(configurations[1].environment, @{ @"B": @"2" }, @"the C/C++ extension's environment");
    XCTAssertEqualObjects(configurations[2].request, @"attach");
    XCTAssertEqual(configurations[2].processID, 42);
    XCTAssertEqual(configurations[3].port, 9229, @"node's attach, to its inspector");
    XCTAssertEqual(configurations[3].processID, 0);
}

/// A project set up for VS Code alone: its launch configuration chosen, its
/// preLaunchTask builds, it runs; the Debug menu lists both files' entries.
- (void)testAProjectSetUpForVSCodeRunsAsItIs {
    // the debugger its launch.json names: lldb on macOS, gdb (14 or later, for its DAP) on Linux
#ifdef __APPLE__
    NSString *debugger = @"lldb";
#else
    NSString *debugger = @"gdb";
#endif
    if (![UDDebugger adapterCommandForDebugger:debugger]) {
        NSLog(@"UDProjectTests: no %@ that speaks DAP here; its case checks nothing", debugger);
        return;
    }
    [self write:@"#include <stdio.h>\nint main(int argc, char **argv) {\n    printf(\"vscode %s\\n\", argv[1]);\n    return 0;\n}\n" to:@"hello.c"];
    [self write:@"{ \"version\": \"2.0.0\", \"tasks\": [\n"
                @"  { \"label\": \"compile\", \"type\": \"shell\", \"command\": \"cc\", \"args\": [\"-g\", \"-o\", \"hello\", \"hello.c\"],\n"
                @"    \"group\": { \"kind\": \"build\", \"isDefault\": true } } ] }\n" to:@".vscode/tasks.json"];
#ifdef __APPLE__
    NSString *type = @"\"type\": \"lldb\"";
#else
    NSString *type = @"\"type\": \"cppdbg\", \"MIMode\": \"gdb\"";
#endif
    [self write:[NSString stringWithFormat:@"{ \"configurations\": [\n"
                 @"  { \"name\": \"First\", %@, \"request\": \"launch\", \"program\": \"${workspaceFolder}/hello\", \"args\": [\"first\"] },\n"
                 @"  { \"name\": \"Second\", %@, \"request\": \"launch\", \"program\": \"${workspaceFolder}/hello\", \"args\": [\"second\"],\n"
                 @"    \"preLaunchTask\": \"compile\" } ] }\n", type, type] to:@".vscode/launch.json"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];

    // the Debug menu's entries
    AppDelegate *delegate = [[AppDelegate alloc] init];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Launch Configuration"];
    [controller.window makeKeyAndOrderFront:nil];
    [delegate menuNeedsUpdate:menu];
    XCTAssertEqualObjects([menu.itemArray valueForKey:@"title"], (@[ @"First", @"Second" ]));
    XCTAssertEqualObjects(controller.selectedLaunchConfiguration, @"First", @"launch.json's first, until one is chosen");
    [controller selectLaunchConfiguration:menu.itemArray[1]];
    XCTAssertEqualObjects(controller.selectedLaunchConfiguration, @"Second");

    [controller runWithoutDebugging:nil];
    UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 90);
    XCTAssertTrue(controller.buildRunner.succeeded, @"its preLaunchTask built it: %@", controller.buildRunner.output);
    XCTAssertTrue([controller.debugSession.consoleText containsString:@"vscode second"], @"the configuration's args: %@",
                  controller.debugSession.consoleText);
    controller.selectedLaunchConfiguration = nil;
    [controller close];
    [workspace close];
}


// ---------------------------------------------------------------------------
// MARK: - The language's: search, Open Quickly, and clangd's navigation and edits
// ---------------------------------------------------------------------------

/// A WorkspaceEdit's two shapes: an open file's model edited, a closed one's
/// file rewritten, the edits of one file applied together.
- (void)testAWorkspaceEditChangesOpenAndClosedFiles {
    [self write:@"alpha beta\ngamma alpha\n" to:@"closed.txt"];
    NSString *closed = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"closed.txt"]].absoluteString;
    NSDictionary *range00 = @{ @"start": @{ @"line": @0, @"character": @0 }, @"end": @{ @"line": @0, @"character": @5 } };
    NSDictionary *range16 = @{ @"start": @{ @"line": @1, @"character": @6 }, @"end": @{ @"line": @1, @"character": @11 } };
    NSDictionary *edit = @{ @"changes": @{ closed: @[ @{ @"range": range00, @"newText": @"omega" },
                                                      @{ @"range": range16, @"newText": @"omega" } ] } };
    NSArray *changed = [UDWorkspaceEdit applyEdit:edit documents:nil error:NULL];
    XCTAssertEqual(changed.count, 1u);
    NSString *text = [NSString stringWithContentsOfFile:[_folder stringByAppendingPathComponent:@"closed.txt"]
                                               encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertEqualObjects(text, @"omega beta\ngamma omega\n");

    // a rename's edit to a stand-in name, given the real one, the file being typed in left out
    NSString *other = [NSURL fileURLWithPath:@"/tmp/elsewhere.c"].absoluteString;
    NSDictionary *standIn = @{ @"changes": @{ closed: @[ @{ @"range": range00, @"newText": @"x_udcode_rename" } ],
                                              other: @[ @{ @"range": range16, @"newText": @"x_udcode_rename" } ] } };
    NSDictionary *renamed = [UDWorkspaceEdit edit:standIn withNewText:@"better"
                                 excludingFileURL:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"closed.txt"]]];
    XCTAssertEqualObjects([renamed[@"changes"] allKeys], @[ other ]);
    XCTAssertEqualObjects(renamed[@"changes"][other][0][@"newText"], @"better");
    XCTAssertEqualObjects(renamed[@"changes"][other][0][@"range"], range16);
    XCTAssertEqual([UDWorkspaceEdit textEditsOfFileURL:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"closed.txt"]]
                                                inEdit:standIn].count, 1u);

    UDTextModel *model = [[UDTextModel alloc] initWithText:@"one two\nthree\n"];
    [UDWorkspaceEdit applyTextEdits:@[ @{ @"range": @{ @"start": @{ @"line": @1, @"character": @0 }, @"end": @{ @"line": @1, @"character": @5 } },
                                          @"newText": @"3" },
                                       @{ @"range": @{ @"start": @{ @"line": @0, @"character": @4 }, @"end": @{ @"line": @0, @"character": @7 } },
                                          @"newText": @"2" } ]
                        toTextModel:model];
    XCTAssertEqualObjects([model getValue], @"one 2\n3\n");
}

/// Find > Find in Workspace: the folder's files searched, the
/// matches by file in the Find navigator; one chosen, its place shown.
- (void)testFindInWorkspaceShowsWhereTheTextIs {
    [self write:@"nothing here\nthe Needle is here\n" to:@"Sources/one.txt"];
    [self write:@"needle first\nand a needle again\n" to:@"Sources/Model/two.txt"];
    [self write:@"no match\n" to:@"three.txt"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller.searchResults searchFor:@"needle"];
    UDRunUntil(!controller.searchResults.searching, 20);
    NSArray<UDSearchResult *> *results = controller.searchResults.results;
    XCTAssertEqual(results.count, 3u, @"%@", [results valueForKey:@"lineText"]);
    NSArray *files = [[results valueForKeyPath:@"url.lastPathComponent"] valueForKeyPath:@"@distinctUnionOfObjects.self"];
    XCTAssertEqualObjects([files sortedArrayUsingSelector:@selector(compare:)], (@[ @"one.txt", @"two.txt" ]));

    UDSearchResult *needle = nil;
    for (UDSearchResult *result in results) {
        if ([result.url.lastPathComponent isEqual:@"one.txt"]) needle = result;
    }
    XCTAssertEqual(needle.line, 2);
    XCTAssertEqual(needle.column, 4);
    [controller searchResults:controller.searchResults showResult:needle];
    UDCodeDocument *shown = controller.editorTabs.selectedItem.representedObject;
    XCTAssertEqualObjects(shown.fileURL.lastPathComponent, @"one.txt");
    NSTextView *textView = [(UDCodeEditorViewController *)[controller.editorTabs viewControllerForItem:controller.editorTabs.selectedItem] textView];
    XCTAssertEqualObjects([textView.string substringWithRange:textView.selectedRange], @"Needle");
    [controller close];
    [workspace close];
}

/// Open Quickly: the files whose names have the letters typed, in order,
/// best first.
- (void)testOpenQuicklyFindsFilesByTheirLetters {
    [self write:@"" to:@"Sources/Model/UDThing.m"];
    [self write:@"" to:@"Sources/Model/UDThing.h"];
    [self write:@"" to:@"Sources/OtherThing.m"];
    [self write:@"" to:@".hidden/UDThing.m"];
    UDOpenQuicklyController *open = [[UDOpenQuicklyController alloc] init];
    open.folderURL = [NSURL fileURLWithPath:_folder];
    XCTAssertEqual(open.files.count, 3u, @"%@", open.files);
    XCTAssertFalse([open.files containsObject:@".hidden/UDThing.m"], @"%@", open.files);
    open.query = @"udthing.m";
    XCTAssertEqualObjects([open.results.firstObject.url.path substringFromIndex:_folder.length + 1], @"Sources/Model/UDThing.m");
    open.query = @"othm";
    XCTAssertEqualObjects([open.results valueForKeyPath:@"url.lastPathComponent"], (@[ @"OtherThing.m" ]), @"letters apart");
    open.query = @"zzz";
    XCTAssertEqual(open.results.count, 0u);
}

- (NSTextView *)textViewOf:(UDDocumentWindowController *)controller {
    return [(UDCodeEditorViewController *)[controller.editorTabs viewControllerForItem:controller.editorTabs.selectedItem] textView];
}

/// The caret in @a textView, @a offset characters into the @a nth (0-based) @a text.
- (void)put:(NSTextView *)textView at:(NSString *)text nth:(NSUInteger)nth offset:(NSUInteger)offset {
    NSRange found = NSMakeRange(0, 0);
    NSUInteger from = 0;
    for (NSUInteger i = 0; i <= nth; i++) {
        found = [textView.string rangeOfString:text options:0 range:NSMakeRange(from, textView.string.length - from)];
        from = NSMaxRange(found);
    }
    textView.selectedRange = NSMakeRange(found.location + offset, 0);
}

/// clangd, through the Navigate and Editor menus: the caret's symbol
/// highlighted where it occurs; Fix Issue's fix; Jump to Definition; Find
/// References; Rename Symbol; Format Document; a call's signature as it is typed.
- (void)testClangdNavigatesAndEditsTheCode {
    if (![UDToolLocator pathOfLLVMTool:@"clangd"]) {
        NSLog(@"UDProjectTests: no clangd here; its case checks nothing");
        return;
    }
    [self write:@"static int counter;\n"
                @"static int bump(int by) {\n"
                @"    counter = counter + by;\n"
                @"    return counter;\n"
                @"}\n"
                @"int main(void) {\n"
                @"    int   x=bump(1);\n"
                @"    return x + bump(2)\n"
                @"}\n" to:@"main.c"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller.window makeKeyAndOrderFront:nil];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"main.c"]]];
    UDCodeDocument *document = controller.editorTabs.selectedItem.representedObject;
    NSTextView *textView = [self textViewOf:controller];
    UDLSPCoordinator *lsp = ((UDEditorSession *)[[controller valueForKey:@"sessions"] objectForKey:document]).lspCoordinator;
    UDRunUntil([[self messagesOf:document] containsString:@"after return statement"], 30);
    XCTAssertTrue([[self messagesOf:document] containsString:@"after return statement"], @"%@", [self messagesOf:document]);

    // the occurrences of counter: its declaration, two writes' and reads'
    [self put:textView at:@"counter" nth:1 offset:2];
    [controller textViewDidChangeSelection:[NSNotification notificationWithName:NSTextViewDidChangeSelectionNotification object:textView]];
    UDRunUntil(lsp.occurrenceRanges.count == 4, 10);
    XCTAssertEqual(lsp.occurrenceRanges.count, 4u);

    // Fix Issue: clangd's fix, the missing semicolon, in a Fix-its panel; Return applies it
    [self put:textView at:@"bump(2)" nth:0 offset:7];
    [controller fixIssue:nil];
    UDRunUntil(controller.issuePopup != nil, 10);
    XCTAssertNotNil(controller.issuePopup, @"the Fix-its are up");
    XCTAssertTrue([controller.issuePopup.messageLabel.stringValue containsString:@"after return statement"],
                  @"the issue's message: %@", controller.issuePopup.messageLabel.stringValue);
    XCTAssertTrue(controller.issuePopup.fixes.count > 0);
    [textView doCommandBySelector:@selector(insertNewline:)];
    XCTAssertNil(controller.issuePopup, @"away once applied");
    XCTAssertTrue([[document.textModel getValue] containsString:@"bump(2);"], @"%@", [document.textModel getValue]);
    XCTAssertFalse([[document.textModel getValue] containsString:@"bump(2)\n\n"], @"Return went to the panel, not the text");

    // Jump to Definition, from a call
    [self put:textView at:@"bump" nth:1 offset:1];
    [controller jumpToDefinition:nil];
    UDRunUntil(textView.selectedRange.location < 40, 10);
    XCTAssertEqualObjects([textView.string substringWithRange:textView.selectedRange], @"bump", @"its declaration");
    XCTAssertEqual(textView.selectedRange.location, [textView.string rangeOfString:@"bump"].location);

    // Find References: the declaration and both calls
    [controller findReferences:nil];
    UDRunUntil(controller.searchResults.results.count == 3, 10);
    XCTAssertEqualObjects([controller.searchResults.results valueForKey:@"line"], (@[ @2, @7, @8 ]));

    // Rename Symbol, as Xcode's: typed where it stands, the file's other places following
    [self put:textView at:@"bump" nth:2 offset:2];
    [controller renameSymbol:nil];
    UDRunUntil(controller.renaming != nil, 10);
    XCTAssertEqual(controller.renaming.ranges.count, 3u, @"its declaration and both calls");
    XCTAssertEqualObjects([textView.string substringWithRange:textView.selectedRange], @"bump", @"the one at the caret selected");
    [textView insertText:@"incr"];
    UDRunUntil([[document.textModel getValue] componentsSeparatedByString:@"incr("].count == 4, 5);
    XCTAssertEqual([[document.textModel getValue] componentsSeparatedByString:@"incr("].count, 4u, @"%@", [document.textModel getValue]);
    [textView insertText:@"ease"];
    [textView doCommandBySelector:@selector(insertNewline:)];
    XCTAssertNil(controller.renaming, @"Return ends it");
    XCTAssertFalse([[document.textModel getValue] containsString:@"bump"], @"%@", [document.textModel getValue]);
    XCTAssertEqual([[document.textModel getValue] componentsSeparatedByString:@"increase("].count, 4u, @"%@", [document.textModel getValue]);
    XCTAssertFalse([[document.textModel getValue] containsString:@"\n\n"], @"Return made no line: %@", [document.textModel getValue]);

    // Escape puts it back
    [self put:textView at:@"increase" nth:1 offset:0];
    [controller renameSymbol:nil];
    UDRunUntil(controller.renaming != nil, 10);
    [textView insertText:@"oops"];
    UDRunUntil([[document.textModel getValue] componentsSeparatedByString:@"oops"].count == 4, 5);
    [textView doCommandBySelector:@selector(cancelOperation:)];
    XCTAssertFalse([[document.textModel getValue] containsString:@"oops"], @"%@", [document.textModel getValue]);
    XCTAssertEqual([[document.textModel getValue] componentsSeparatedByString:@"increase("].count, 4u);

    // Format Document: clangd's style
    [controller formatDocument:nil];
    UDRunUntil([[document.textModel getValue] containsString:@"int x = increase(1);"], 10);
    XCTAssertTrue([[document.textModel getValue] containsString:@"int x = increase(1);"], @"%@", [document.textModel getValue]);

    // a call typed: its signature, the parameter
    [self put:textView at:@"return x" nth:0 offset:0];
    [textView insertText:@"increase("];
    UDRunUntil([controller.signatureHelpText containsString:@"int by"], 10);
    XCTAssertTrue([controller.signatureHelpText containsString:@"increase(int by)"], @"%@", controller.signatureHelpText);

    [controller close];
    [workspace close];
}


// ---------------------------------------------------------------------------
// MARK: - Xcode's window: its toolbar
// ---------------------------------------------------------------------------

/// The toolbar, as Xcode's: the navigator's button, Run and Stop, the scheme
/// (launch.json's configurations), the activity view saying what goes on,
/// the inspector's button; Run and Stop enabled as their menu items are.
- (void)testTheToolbarIsXcodes {
    [self writeCProjectWith:@"#include <stdio.h>\nint main(void) {\n    return 0;\n}\n"];
    [self write:@"{ \"configurations\": [\n"
                @"  { \"name\": \"First\", \"type\": \"lldb\", \"request\": \"launch\", \"program\": \"${workspaceFolder}/hello\" },\n"
                @"  { \"name\": \"Second\", \"type\": \"lldb\", \"request\": \"launch\", \"program\": \"${workspaceFolder}/hello\" } ] }\n"
             to:@".vscode/launch.json"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    controller.selectedLaunchConfiguration = nil;
    NSToolbar *toolbar = controller.window.toolbar;
    XCTAssertNotNil(toolbar);
    NSArray *labels = [[toolbar.items valueForKey:@"label"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    XCTAssertEqualObjects(labels, (@[ @"Navigator", @"Run", @"Stop", @"Scheme", @"Activity", @"Inspector" ]));

    NSPopUpButton *scheme = controller.schemePopUp;
    XCTAssertEqualObjects(scheme.itemTitles, (@[ @"First", @"Second" ]));
    XCTAssertEqualObjects(scheme.titleOfSelectedItem, @"First");
    [scheme selectItemAtIndex:1];
    [controller selectLaunchConfiguration:scheme];
    XCTAssertEqualObjects(controller.selectedLaunchConfiguration, @"Second", @"chosen in the toolbar");
    XCTAssertEqualObjects(scheme.titleOfSelectedItem, @"Second");

    NSString *name = controller.project.name;
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Ready", name]));
    NSToolbarItem *stop = nil, *run = nil;
    for (NSToolbarItem *item in toolbar.items) {
        if ([item.label isEqual:@"Stop"]) stop = item;
        if ([item.label isEqual:@"Run"]) run = item;
    }
    XCTAssertTrue([controller validateToolbarItem:run]);
    XCTAssertFalse([controller validateToolbarItem:stop], @"nothing to stop");

    [controller build:nil];
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Building %@…", name, name]));
    XCTAssertTrue([controller validateToolbarItem:stop], @"the build can be stopped");
    UDRunUntil(!controller.buildRunner.running, 60);
    UDRunUntil(NO, 0.1);
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Build Succeeded", name]));
    controller.selectedLaunchConfiguration = nil;
    [controller close];
    [workspace close];
}


/// View > Debug Area > Terminal: a shell in the bottom area, in the project's folder.
- (void)testTheTerminalOpensInTheProjectsFolder {
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller showTerminal:nil];
    UDTerminalViewController *terminal = controller.terminal;
    XCTAssertTrue(terminal.running);
    XCTAssertFalse(terminal.view.superview.isHidden, @"the terminal shown");
    XCTAssertEqual(controller.window.firstResponder, terminal.terminalView);
    // MSYS2's bash says its folder as Windows has it with pwd -W (/tmp/x is
    // C:/msys64/tmp/x); other shells have no -W
    [terminal.pseudoTerminal writeData:[@"echo \"at:$( (pwd -W || pwd -P) 2>/dev/null)\"\r" dataUsingEncoding:NSUTF8StringEncoding]];
    // its rows joined: a folder longer than the terminal is wide (macOS's
    // /private/var/folders/...) goes on to the next row
    NSString *expected = [@"at:" stringByAppendingString:_folder];
    UDRunUntil([[terminal.terminalView.screenText stringByReplacingOccurrencesOfString:@"\n" withString:@""] containsString:expected], 30);
    XCTAssertTrue([[terminal.terminalView.screenText stringByReplacingOccurrencesOfString:@"\n" withString:@""] containsString:expected],
                  @"%@", terminal.terminalView.screenText);

    // the switch back to the debugger's area, and the terminal's again
    [controller.window makeFirstResponder:nil];
    [controller showTerminal:nil];
    XCTAssertTrue(terminal.running, @"the same shell");
    [controller close];
    UDRunUntil(!terminal.running, 10);
    XCTAssertFalse(terminal.running, @"hung up on with its window");
    [workspace close];
}


/// clangd's semantic tokens, coloured over tree-sitter's: a macro, a
/// parameter, a field, a typedef's name, code an #if leaves out.
- (void)testClangdColoursWhatOnlyTheCompilerKnows {
    if (![UDToolLocator pathOfLLVMTool:@"clangd"]) {
        NSLog(@"UDProjectTests: no clangd here; its case checks nothing");
        return;
    }
    [self write:@"#define SQUARE(x) ((x) * (x))\n"
                @"struct point { int x; int y; };\n"
                @"typedef struct point point_t;\n"
                @"static int area(point_t p, int scale) {\n"
                @"    return SQUARE(p.x) * scale;\n"
                @"}\n"
                @"#if 0\n"
                @"int left_out;\n"
                @"#endif\n"
                @"int main(void) { point_t q = { 1, 2 }; return area(q, 3); }\n" to:@"shapes.c"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"shapes.c"]]];
    UDCodeDocument *document = controller.editorTabs.selectedItem.representedObject;
    UDEditorSession *session = [[controller valueForKey:@"sessions"] objectForKey:document];
    UDLSPCoordinator *lsp = session.lspCoordinator;
    UDRunUntil(lsp.semanticTokenCount > 0, 30);
    XCTAssertGreaterThan(lsp.semanticTokenCount, 0u, @"clangd's tokens");

    NSString *text = [document.textModel getValue];
    NSUInteger (^at)(NSString *, NSUInteger) = ^NSUInteger(NSString *word, NSUInteger nth) {
        NSRange found = NSMakeRange(0, 0);
        NSUInteger from = 0;
        for (NSUInteger i = 0; i <= nth; i++) {
            found = [text rangeOfString:word options:0 range:NSMakeRange(from, text.length - from)];
            from = NSMaxRange(found);
        }
        return found.location;
    };
    XCTAssertEqualObjects([lsp semanticTokenAtIndex:at(@"SQUARE", 1)], @"constant.macro", @"the macro, where it is used");
    XCTAssertEqualObjects([lsp semanticTokenAtIndex:at(@"scale", 1)], @"variable.parameter");
    XCTAssertEqualObjects([lsp semanticTokenAtIndex:at(@"p.x", 0) + 2], @"property", @"the field");
    XCTAssertEqualObjects([lsp semanticTokenAtIndex:at(@"point_t", 2)], @"type", @"the typedef's name");
    XCTAssertEqualObjects([lsp semanticTokenAtIndex:at(@"left_out", 0)], @"comment", @"what #if 0 leaves out");

    // drawn in the theme's colour for it
    TreeSitterTheme *theme = [controller valueForKey:@"currentTheme"];
    NSColor *parameter = [theme styleAttributesForName:@"variable.parameter"][NSForegroundColorAttributeName];
    NSColor *drawn = [session.textStorage attribute:NSForegroundColorAttributeName atIndex:at(@"scale", 1) effectiveRange:NULL];
    XCTAssertEqualObjects(drawn, parameter);
    [controller close];
    [workspace close];
}


// ---------------------------------------------------------------------------
// MARK: - Tests: found, run, marked, debugged
// ---------------------------------------------------------------------------

/// A catalog of the tests in these sources (path → text), as CFamily
/// finds them, a run's output read as its runners read it.
- (UDTestCatalog *)catalogOfSources:(NSDictionary<NSString *, NSString *> *)sources {
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    [UDPlugin(UDXCTestSources) addTestsOfSources:sources toCatalog:catalog];
    catalog.runners = @[ [[UDPlugin(UDCFamilyTestRunner) alloc] initWithProject:self.project] ];
    return catalog;
}

/// The tests in a project's sources: XCTestCase's subclasses (a class of the
/// project's between, too), their test methods with where each is; not a
/// test's helper, nor a class that isn't one.
- (void)testTheTestsAreFoundInTheSources {
    NSDictionary *sources = @{
        @"/p/Tests/Base.h": @"@interface BaseCase : XCTestCase\n@end\n",
        @"/p/Tests/Base.m": @"@implementation BaseCase\n- (void)setUp {}\n- (void)helper {}\n@end\n",
        @"/p/Tests/CalcTests.m": @"#import \"Base.h\"\n@interface CalcTests : BaseCase\n@end\n\n@implementation CalcTests\n\n"
                               @"- (void)testAdds {\n}\n\n- (void) testDivides\n{\n}\n- (void)testWith:(int)x {}\n- (int)testValue { return 0; }\n@end\n",
        @"/p/Tests/Other.m": @"@interface Other : NSObject\n@end\n@implementation Other\n- (void)testNothing {}\n@end\n" };
    UDTestCatalog *catalog = [self catalogOfSources:sources];
    XCTAssertEqualObjects([catalog.suites valueForKey:@"name"], @[ @"CalcTests" ], @"BaseCase has no tests; Other is no test case");
    UDTestSuite *calc = [catalog suiteNamed:@"CalcTests"];
    XCTAssertEqualObjects([calc.tests valueForKey:@"name"], (@[ @"testAdds", @"testDivides" ]));
    XCTAssertEqualObjects(calc.path, @"/p/Tests/CalcTests.m");
    XCTAssertEqual(calc.line, 5);
    XCTAssertEqual([catalog testNamed:@"testDivides" inSuite:@"CalcTests"].line, 10);
    XCTAssertEqualObjects([catalog testNamed:@"testAdds" inSuite:@"CalcTests"].identifier, @"CalcTests.testAdds", @"xctest's filter");
    XCTAssertEqualObjects([catalog pathOfFile:@"CalcTests.m"], @"/p/Tests/CalcTests.m");
    XCTAssertEqualObjects([catalog pathOfFile:@"Tests/CalcTests.m"], @"/p/Tests/CalcTests.m");
    XCTAssertNil([catalog pathOfFile:@"Missing.m"]);
}

/// A project's files: a test case whose superclass (XCTestCase's) is
/// declared in a header is a test case too.
- (void)testATestCasesSuperclassInAHeaderIsRead {
    [self write:@"#import <XCTest/XCTest.h>\n@interface BaseCase : XCTestCase\n@end\n" to:@"Tests/Support.h"];
    [self write:@"#import \"Support.h\"\n@implementation BaseCase\n@end\n" to:@"Tests/Support.m"];
    [self write:@"#import \"Support.h\"\n@interface CanvasTests : BaseCase\n@end\n@implementation CanvasTests\n- (void)testDraws {\n}\n@end\n"
             to:@"Tests/CanvasTests.m"];
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    [UDPlugin(UDXCTestSources) addTestsOfProject:self.project toCatalog:catalog];
    UDTest *draws = [catalog testNamed:@"testDraws" inSuite:@"CanvasTests"];
    XCTAssertNotNil(draws, @"%@", [catalog.allTests valueForKey:@"name"]);
    XCTAssertEqualObjects(draws.path.lastPathComponent, @"CanvasTests.m");
    XCTAssertEqual(draws.line, 5);
}

/// A run's output, GNUstep's xctest's and Apple's: each test marked as it
/// went, a failure where it was said.
- (void)testARunsOutputMarksTheTests {
    UDTestCatalog *catalog = [self catalogOfSources:@{
        @"/p/T.m": @"@interface CalcTests : XCTestCase\n@end\n@implementation CalcTests\n- (void)testAdds {}\n- (void)testDivides {}\n@end\n" }];
    UDTest *adds = [catalog testNamed:@"testAdds" inSuite:@"CalcTests"];
    UDTest *divides = [catalog testNamed:@"testDivides" inSuite:@"CalcTests"];
    XCTAssertNil([catalog readLine:@"2026-10-19 12:00:00.000 xctest[1:1] XCTest:   Running CalcTests"]);
    XCTAssertEqual(adds.status, UDTestStatusRunning);
    [catalog readLine:@"2026-10-19 12:00:00.001 xctest[1:1] XCTest:     -[CalcTests testAdds] PASSED"];
    UDTestFailure *failure = [catalog readLine:@"2026-10-19 12:00:00.002 xctest[1:1] XCTest: T.m:5: -[CalcTests testDivides]: "
                                               @"((1/2) equal to (0.5)) failed: (\"0\") is not equal to (\"0.5\")"];
    [catalog readLine:@"2026-10-19 12:00:00.003 xctest[1:1] XCTest:     -[CalcTests testDivides] FAILED"];
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertEqual(divides.status, UDTestStatusFailed);
    XCTAssertEqual(failure.test, divides);
    XCTAssertEqualObjects(failure.file, @"T.m");
    XCTAssertEqual(failure.line, 5);
    XCTAssertTrue([failure.message hasPrefix:@"((1/2) equal to (0.5)) failed"], @"%@", failure.message);
    XCTAssertFalse(failure.compilerStyle);
    XCTAssertEqual(catalog.passedCount, 1u);
    XCTAssertEqual(catalog.failedCount, 1u);
    XCTAssertEqual([catalog suiteNamed:@"CalcTests"].status, UDTestStatusFailed);

    // Apple's (xcodebuild test, Xcode's xctest); a test the sources didn't have, added
    [catalog resetTests:nil];
    XCTAssertEqual(adds.status, UDTestStatusNotRun);
    [catalog readLine:@"Test Case '-[CalcTests testAdds]' started."];
    XCTAssertEqual(adds.status, UDTestStatusRunning);
    [catalog readLine:@"Test Case '-[CalcTests testAdds]' passed (0.001 seconds)."];
    failure = [catalog readLine:@"/p/T.m:5: error: -[CalcTests testDivides] : XCTAssertEqual failed: (\"0\") is not equal to (\"1\")"];
    [catalog readLine:@"Test Case '-[CalcTests testDivides]' failed (0.002 seconds)."];
    [catalog readLine:@"Test Case '-[Calc.MoreTests testNew]' passed (0.001 seconds)."];
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertEqual(divides.status, UDTestStatusFailed);
    XCTAssertTrue(failure.compilerStyle, @"the build's issues have it already");
    XCTAssertEqualObjects(failure.file, @"/p/T.m");
    XCTAssertEqualObjects(failure.message, @"XCTAssertEqual failed: (\"0\") is not equal to (\"1\")");
    XCTAssertEqual([catalog testNamed:@"testNew" inSuite:@"MoreTests"].status, UDTestStatusPassed, @"Swift's Module.Suite");

    // xcodebuild's since Xcode 16: "Test case", and where it ran
    [catalog resetTests:nil];
    [catalog readLine:@"Test case '-[CalcTests testAdds]' passed on 'My Mac - Calculator (88892)' (0.001 seconds)"];
    [catalog readLine:@"Test case '-[CalcTests testDivides]' failed on 'My Mac - Calculator (88892)' (0.002 seconds)"];
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertEqual(divides.status, UDTestStatusFailed);
}

/// A run of tests of several kinds: each runner runs its own, filtered to
/// those asked for; a suite no runner listed, the first that runs its kind;
/// the project's command only when no runner runs anything.
- (void)testEachRunnerRunsItsOwnTests {
    [self write:@"all:\n\ncheck:\n\t./run-tests\n" to:@"Makefile"];
    UDTestCatalog *catalog = self.project.testCatalog;
    XCTAssertEqualObjects([catalog commandRunningTests:nil], @"make check", @"nothing else runs them");
    XCTAssertNil([catalog commandRunningTests:@[]], @"none asked for");

    // a CTest runner's and a GoogleTest runner's, made by hand
    UDCTestRunner *ctest = [[UDPlugin(UDCTestRunner) alloc] initWithProject:self.project directory:[_folder stringByAppendingPathComponent:@"build"]];
    UDGoogleTestRunner *google = [[UDPlugin(UDGoogleTestRunner) alloc] initWithProject:self.project];
    UDTestSuite *calc = [catalog addSuiteNamed:@"Calc"];
    calc.kind = @"gtest";
    calc.executable = [_folder stringByAppendingPathComponent:@"build/calc_test"];
    UDTest *adds = [catalog addTest:@"Adds" toSuite:calc];
    UDTest *divides = [catalog addTest:@"Divides" toSuite:calc];
    catalog.runners = [@[ ctest, google ] arrayByAddingObjectsFromArray:catalog.runners];
    XCTAssertEqual([catalog runnerOfSuite:calc], google, @"its kind's runner");
    NSString *command = [catalog commandRunningTests:@[ divides ]];
    XCTAssertTrue([command hasSuffix:@"calc_test --gtest_filter=Calc.Divides )"], @"%@", command);
    XCTAssertFalse([command containsString:@"make check"], @"%@", command);
    UDTestDebugPlan *plan = [catalog debugPlanForTests:@[ adds, divides ] reason:NULL];
    XCTAssertEqualObjects(plan.configuration.arguments, @[ @"--gtest_filter=Calc.Adds:Calc.Divides" ]);
    XCTAssertEqualObjects(plan.buildCommand, @"make");
    NSString *reason = nil;
    XCTAssertNil([[catalog runners].lastObject debugPlanForTests:nil reason:&reason], @"the command's: not one by one");
    XCTAssertNotNil(reason);
    XCTAssertEqualObjects([UDTestRunner commandOfSteps:(@[ @"a", @"b" ])], @"( failed=0; a || failed=1; b || failed=1; exit $failed )");
}

/// How a project's tests run, as it says: a GNUstep XCTest bundle (by
/// xctest), a Makefile's check target, CMake's ctest, the settings' own.
- (void)testTheProjectSaysHowItsTestsRun {
    XCTAssertNil(self.project.testCommand, @"nothing says");
    [self write:@"all:\n\tcc -o hello hello.c\n\ncheck: all\n\t./hello --test\n" to:@"Makefile"];
    XCTAssertEqualObjects(self.project.testCommand, @"make check");
    [self write:@"{ \"test\": \"./run-tests.sh\" }" to:@".udcode/settings.json"];
    XCTAssertEqualObjects(self.project.testCommand, @"./run-tests.sh", @"the settings' own");
    [[NSFileManager defaultManager] removeItemAtPath:[_folder stringByAppendingPathComponent:@".udcode"] error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:[_folder stringByAppendingPathComponent:@"Makefile"] error:NULL];
    [self write:@"project(x)\n" to:@"CMakeLists.txt"];
    XCTAssertEqualObjects(self.project.testCommand, @"ctest --test-dir build --output-on-failure");
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nAPP_NAME = Calc\n" to:@"Calc/GNUmakefile"];
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nBUNDLE_NAME = CalcTests\nADDITIONAL_LDFLAGS += -lXCTest\n"
             to:@"CalcTests/GNUmakefile"];
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nBUNDLE_NAME = Plugin\n" to:@"Plugin/GNUmakefile"];
#ifdef GNUSTEP
    UDProject *project = self.project;      // its build system's, kept
    UDGNUstepMakeBuildSystem *gnustep = (UDGNUstepMakeBuildSystem *)project.buildSystem;
    XCTAssertEqualObjects(gnustep.name, @"GNUstep make");
    XCTAssertEqualObjects(gnustep.testBundles, @[ @"CalcTests/CalcTests.bundle" ], @"an XCTest bundle; not another bundle");
    XCTAssertTrue([[project.testCatalog.runners.firstObject class] isEqual:UDPluginClass(@"UDXCTestBundleRunner")], @"run by xctest");
#else
    XCTAssertEqualObjects(self.project.buildSystem.name, @"CMake", @"a GNUmakefile is GNUstep's");
#endif
}

/// clangd's fallbackFlags, where a project says nothing of its own
/// (compile_commands.json): GNUstep's headers, as the system has their
/// folders (on Windows not MSYS2's /c/GNUstep), so Foundation.h is found.
- (void)testClangdFindsGNUstepsHeaders {
#ifdef GNUSTEP
    NSArray<NSString *> *flags = [UDPluginClass(@"UDCFamilyPlugin") fallbackCompileFlagsForProject:self.project];
    BOOL found = NO;
    for (NSString *flag in flags) {
        if (![flag hasPrefix:@"-I"]) continue;
        NSString *folder = [flag substringFromIndex:2];
        found = found || [[NSFileManager defaultManager] fileExistsAtPath:[folder stringByAppendingPathComponent:@"Foundation/Foundation.h"]];
    }
    XCTAssertTrue(found, @"%@", flags);
    XCTAssertFalse([flags containsObject:@"-MMD"], @"make's, not an index's");
#endif
}

/// A GNUstep project's compile commands, as make's dry run says them: each
/// file's own folder and flags (continued lines joined, the folders make
/// enters followed), a file compiled again for a test bundle the first
/// time's, what makes dependency files left out.
- (void)testMakesDryRunIsEachFilesCompileCommand {
#ifdef GNUSTEP
    // the folders as the system has them, which every shell's are too
    NSString *calc = self.project.folderURL.path;
    NSString *app = [calc stringByAppendingPathComponent:@"App"], *tests = [calc stringByAppendingPathComponent:@"Tests"];
    NSString *output = [NSString stringWithFormat:
                        @"make: Entering directory '%@'\n"
                        @"make[1]: Entering directory '%@'\n"
                        @"clang main.m -c \\\n"
                        @"      -MMD -MP -Iinclude -fobjc-arc -include Compat.h \\\n"
                        @"       -o obj/App.obj/main.m.o\n"
                        @"clang -Wl,--enable-auto-import -o obj/App obj/App.obj/main.m.o\n"
                        @"make[1]: Leaving directory '%@'\n"
                        @"make[1]: Entering directory '%@'\n"
                        @"clang ../App/main.m -c -DTESTING -o obj/Tests.obj/main.m.o\n"
                        @"clang Tests.m -c -fblocks -o obj/Tests.obj/Tests.m.o\n"
                        @"make[1]: Leaving directory '%@'\n", calc, app, app, tests, tests];
    Class gnustep = UDPluginClass(@"UDGNUstepMakeBuildSystem");
    NSDictionary *commands = [gnustep compileCommandsInDryRun:output folder:calc shell:nil];
    NSString *main = [app stringByAppendingPathComponent:@"main.m"], *testsFile = [tests stringByAppendingPathComponent:@"Tests.m"];
    XCTAssertEqualObjects([NSSet setWithArray:commands.allKeys], ([NSSet setWithObjects:main, testsFile, nil]));
    XCTAssertEqualObjects(commands[main][@"workingDirectory"], app);
    NSArray *expected = [@[ @"clang", @"main.m", @"-c", @"-Iinclude", @"-fobjc-arc", @"-include", @"Compat.h", @"-o", @"obj/App.obj/main.m.o" ]
                         arrayByAddingObjectsFromArray:UDShellCompilerFlags(nil)];
    XCTAssertEqualObjects(commands[main][@"compilationCommand"], expected, @"the first, without -MMD -MP");
    XCTAssertEqualObjects(commands[testsFile][@"workingDirectory"], tests);
#endif
}

/// clangd told how make compiles each file of a GNUstep project (its
/// -fobjc-arc, which no fallback flag knows), from make's own dry run.
- (void)testClangdIsToldHowMakeCompilesEachFile {
#ifdef GNUSTEP
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nTOOL_NAME = calc\ncalc_OBJC_FILES = main.m\n"
                @"ADDITIONAL_OBJCFLAGS += -fobjc-arc\ninclude $(GNUSTEP_MAKEFILES)/tool.make\n" to:@"GNUmakefile"];
    [self write:@"int main(void) { return 0; }\n" to:@"main.m"];
    UDProject *project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:self.folder]];
    NSDictionary *options = [project initializationOptionsForLanguageServer:@[ @"clangd" ]];
    NSString *main = [project.folderURL.path stringByAppendingPathComponent:@"main.m"].stringByStandardizingPath;
    NSDictionary *command = options[@"compilationDatabaseChanges"][main];
    XCTAssertEqualObjects(command[@"workingDirectory"], project.folderURL.path.stringByStandardizingPath, @"%@", options);
    XCTAssertTrue([command[@"compilationCommand"] containsObject:@"-fobjc-arc"], @"%@", command);
    XCTAssertNotNil(options[@"fallbackFlags"], @"for the files make does not compile (headers)");
#endif
}

/// A GNUstep project's tests, written as UDCalc's are (an XCTest bundle in a
/// folder of its own): Product › Test builds and runs them, the Test navigator
/// marks each, a failure is an issue at its line; one test runs alone.
- (void)testTestsRunFromTheWindow {
#ifdef GNUSTEP
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nTOOL_NAME = calc\ncalc_OBJC_FILES = main.m\n"
                @"include $(GNUSTEP_MAKEFILES)/tool.make\n" to:@"Calc/GNUmakefile"];
    [self write:@"int main(void) { return 0; }\n" to:@"Calc/main.m"];
    [self write:@"include $(GNUSTEP_MAKEFILES)/common.make\nBUNDLE_NAME = CalcTests\nCalcTests_OBJC_FILES = CalcTests.m\n"
                @"CalcTests_BUNDLE_LIBS += -lXCTest\ninclude $(GNUSTEP_MAKEFILES)/bundle.make\n" to:@"CalcTests/GNUmakefile"];
    [self write:@"#import <XCTest/XCTest.h>\n"
                @"@interface CalcTests : XCTestCase\n@end\n\n"
                @"@implementation CalcTests\n\n"
                @"- (void)testAdds {\n    XCTAssertEqual(1 + 1, 2);\n}\n\n"
                @"- (void)testDivides {\n    XCTAssertEqual(1 / 2, 1, @\"integers\");\n}\n\n"
                @"@end\n" to:@"CalcTests/CalcTests.m"];
#else
    // Apple's XCTest's output, from a Makefile's check target
    [self write:@"all:\n\ncheck:\n"
                @"\t@echo \"Test Case '-[CalcTests testAdds]' started.\"\n"
                @"\t@echo \"Test Case '-[CalcTests testAdds]' passed (0.001 seconds).\"\n"
                @"\t@echo \"$(CURDIR)/CalcTests/CalcTests.m:12: error: -[CalcTests testDivides] : integers\"\n"
                @"\t@echo \"Test Case '-[CalcTests testDivides]' failed (0.001 seconds).\"\n"
                @"\t@false\n" to:@"Makefile"];
    [self write:@"#import <XCTest/XCTest.h>\n@interface CalcTests : XCTestCase\n@end\n\n@implementation CalcTests\n\n"
                @"- (void)testAdds {\n    XCTAssertEqual(1 + 1, 2);\n}\n\n- (void)testDivides {\n    XCTAssertEqual(1 / 2, 1, @\"integers\");\n}\n\n@end\n"
             to:@"CalcTests/CalcTests.m"];
#endif
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller showTestNavigator:nil];
    UDTestCatalog *catalog = controller.testCatalog;
    XCTAssertEqualObjects([catalog.allTests valueForKey:@"name"], (@[ @"testAdds", @"testDivides" ]), @"found before any run");
    XCTAssertEqualObjects(controller.testNavigator.summaryLabel.stringValue, @"2 tests");

    [controller test:nil];
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Testing…", controller.project.name]));
    UDRunUntil(!controller.buildRunner.running, 120);
    UDRunUntil(NO, 0.3);
    UDTest *adds = [catalog testNamed:@"testAdds" inSuite:@"CalcTests"];
    UDTest *divides = [catalog testNamed:@"testDivides" inSuite:@"CalcTests"];
    XCTAssertEqual(adds.status, UDTestStatusPassed, @"%@", controller.buildRunner.output);
    XCTAssertEqual(divides.status, UDTestStatusFailed, @"%@", controller.buildRunner.output);
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Tests Failed | 1 failed, 1 passed", controller.project.name]));
    XCTAssertEqualObjects([controller.testNavigator textOfRow:1], @"✓ testAdds");
    XCTAssertEqualObjects([controller.testNavigator textOfRow:2], @"✗ testDivides");
    XCTAssertEqualObjects(controller.testNavigator.summaryLabel.stringValue, @"1 passed, 1 failed, of 2");
    // the failure, an issue of the test's file at its line
    NSString *file = [[_folder stringByAppendingPathComponent:@"CalcTests/CalcTests.m"] stringByStandardizingPath];
    UDDiagnosticItem *issue = controller.buildRunner.diagnostics[file].allDiagnostics.firstObject;
    XCTAssertEqual(issue.line, 12, @"%@", controller.buildRunner.diagnostics);
    XCTAssertEqual(issue.severity, UDDiagnosticSeverityError);
    XCTAssertTrue([issue.message containsString:@"integers"], @"%@", issue.message);

    // Product › Clear Test Results, then Test Again: the same run, marked again
    NSMenuItem *clear = [[NSMenuItem alloc] initWithTitle:@"Clear Test Results" action:NSSelectorFromString(@"clearTestResults:") keyEquivalent:@""];
    XCTAssertTrue([controller validateMenuItem:clear]);
    [controller clearTestResults:nil];
    XCTAssertEqual(adds.status, UDTestStatusNotRun);
    XCTAssertEqual(divides.status, UDTestStatusNotRun);
    XCTAssertEqualObjects(controller.testNavigator.summaryLabel.stringValue, @"2 tests");
    [controller testAgain:nil];
    UDRunUntil(!controller.buildRunner.running, 120);
    UDRunUntil(NO, 0.3);
    XCTAssertEqual(adds.status, UDTestStatusPassed, @"%@", controller.buildRunner.output);
    XCTAssertEqual(divides.status, UDTestStatusFailed, @"%@", controller.buildRunner.output);

#ifdef GNUSTEP
    // one test, alone
    [controller runTests:@[ adds ] debugging:NO];
    UDRunUntil(!controller.buildRunner.running, 120);
    UDRunUntil(NO, 0.3);
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertEqual(divides.status, UDTestStatusFailed, @"not run again: as the last run left it");
    XCTAssertFalse([controller.buildRunner.output containsString:@"testDivides"], @"%@", controller.buildRunner.output);
    XCTAssertEqualObjects(controller.activityText, ([NSString stringWithFormat:@"%@ | Tests Failed | 1 failed, 1 passed", controller.project.name]));

    // debugged: stopped at a breakpoint in the test
    if ([UDDebugger adapterCommandForDebugger:nil]) {
        [controller.breakpoints addBreakpointAtLine:12 inFile:file];
        [controller runTests:@[ divides ] debugging:YES];
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped && controller.debugSession.selectedFrame, 120);
        XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateStopped, @"%@ %@", controller.buildRunner.output,
                       controller.debugSession.consoleText);
        XCTAssertEqual(controller.debugSession.selectedFrame.line, 12);
        [controller.debugSession continueExecution];
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 60);
        [controller.breakpoints removeAllBreakpoints];
    }
#endif
    [controller close];
    [workspace close];
}


/// The tests in the editor's gutter, as Xcode's diamonds (VS Code's
/// glyphs): the class's and each test's, not run, then as the run left
/// them; a click on one runs it; its menu runs, debugs or reveals it.
- (void)testTheEditorsGutterMarksAndRunsTests {
    [self write:@"all:\n\ncheck:\n"
                @"\t@echo \"Test Case '-[CalcTests testAdds]' started.\"\n"
                @"\t@echo \"Test Case '-[CalcTests testAdds]' passed (0.001 seconds).\"\n"
                @"\t@echo \"Test Case '-[CalcTests testDivides]' failed (0.001 seconds).\"\n"
                @"\t@false\n" to:@"Makefile"];
    [self write:@"#import <XCTest/XCTest.h>\n@interface CalcTests : XCTestCase\n@end\n\n@implementation CalcTests\n\n"
                @"- (void)testAdds {\n    XCTAssertEqual(1 + 1, 2);\n}\n\n- (void)testDivides {\n    XCTAssertEqual(1 / 2, 1);\n}\n\n@end\n"
             to:@"CalcTests/CalcTests.m"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller openURLInNewTab:[NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"CalcTests/CalcTests.m"]]];
    UDCodeEditorViewController *editor = [(id<UDWorkbench>)controller selectedEditor];
    UDLineNumberGutterView *gutter = [editor valueForKey:@"lineNumberGutterView"];
    id<UDLineNumberGutterViewDelegate> marks = (id<UDLineNumberGutterViewDelegate>)editor;
    NSRange all = NSMakeRange(1, 20);
    NSDictionary *notRun = @{ @5: @(UDGutterTestNotRun), @7: @(UDGutterTestNotRun), @11: @(UDGutterTestNotRun) };
    UDRunUntil([gutter.testSource testsInLines:all].count == 3, 30);
    XCTAssertEqualObjects([gutter.testSource testsInLines:all], notRun, @"the class's line and each test's, once found");


    // the menus: a test's, a class's
    NSMenu *menu = [marks lineNumberGutterView:gutter menuForLine:7];
    XCTAssertNotNil(menu, @"TE-test-menu is connected in UDCodeEditorViewController.xib");
    [menu update];
    XCTAssertEqualObjects([[menu.itemArray filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"separatorItem == NO"]] valueForKey:@"title"],
                          (@[ @"Run Test", @"Debug Test", @"Reveal in Test Navigator" ]));
    for (NSMenuItem *item in menu.itemArray) XCTAssertTrue(item.isSeparatorItem || item.isEnabled, @"%@", item.title);
    menu = [marks lineNumberGutterView:gutter menuForLine:5];
    [menu update];
    XCTAssertEqualObjects(menu.itemArray.firstObject.title, @"Run All Tests");
    XCTAssertEqual([marks lineNumberGutterView:gutter menuForLine:8], [editor valueForKey:@"lineMenu"], @"a line in a test: a line's");

    // a click on the class's mark runs its tests; Debug Test, the test's
    UDTestRequests *requests = [[UDTestRequests alloc] init];
    editor.testDelegate = requests;
    [marks lineNumberGutterView:gutter didClickTestAtLine:5];
    [marks lineNumberGutterView:gutter menuForLine:7];
    [NSApp sendAction:@selector(debugTestsOfLine:) to:editor from:nil];
    XCTAssertEqualObjects(requests.asked, (@[ @"run testAdds testDivides", @"debug testAdds" ]));
    editor.testDelegate = (id<UDCodeEditorTestDelegate>)controller;

    // the marks follow a run
    [controller test:nil];
    UDRunUntil(!controller.buildRunner.running, 120);
    UDRunUntil(NO, 0.3);
    NSDictionary *ran = @{ @5: @(UDGutterTestFailed), @7: @(UDGutterTestPassed), @11: @(UDGutterTestFailed) };
    XCTAssertEqualObjects([gutter.testSource testsInLines:all], ran, @"%@", controller.buildRunner.output);

    // a source changed: the results outdated, marked so, until the next run
    NSString *source = [_folder stringByAppendingPathComponent:@"Calc.m"];
    [self write:@"int calc(void) { return 2; }\n" to:@"Calc.m"];
    [controller performSelector:@selector(fileWatcher:didSeeChangesAtPaths:) withObject:nil withObject:[NSSet setWithObject:source]];
    NSDictionary *outdated = @{ @5: @(UDGutterTestFailed | UDGutterTestOutdated), @7: @(UDGutterTestPassed | UDGutterTestOutdated),
                                @11: @(UDGutterTestFailed | UDGutterTestOutdated) };
    XCTAssertEqualObjects([gutter.testSource testsInLines:all], outdated);
    UDTest *adds = [controller.testCatalog testNamed:@"testAdds" inSuite:@"CalcTests"];
    XCTAssertTrue(adds.outdated, @"found again, still outdated");
    NSOutlineView *navigator = controller.testNavigator.outlineView;
    NSString *tip = [controller.testNavigator outlineView:navigator toolTipForCell:[[NSCell alloc] init] rect:NULL tableColumn:nil
                                                     item:adds mouseLocation:NSZeroPoint];
    XCTAssertTrue([tip hasPrefix:@"Outdated:"], @"%@", tip);
    [controller test:nil];
    UDRunUntil(!controller.buildRunner.running, 120);
    UDRunUntil(NO, 0.3);
    XCTAssertFalse(adds.outdated, @"run again");
    XCTAssertEqualObjects([gutter.testSource testsInLines:all], ran, @"run again: current");



    // revealed in the Test navigator
    [marks lineNumberGutterView:gutter menuForLine:11];
    [NSApp sendAction:@selector(revealTestOfLine:) to:editor from:nil];
    NSOutlineView *outline = controller.testNavigator.outlineView;
    XCTAssertEqualObjects([controller.testNavigator textOfRow:outline.selectedRow], @"✗ testDivides");
    [controller close];
    [workspace close];
}

/// The tests are found as the window opens, without the Test navigator
/// asked, shown as each runner finds them; a new test file's are found again.
- (void)testTheTestsAreFoundAsTheWindowOpens {
    [self write:@"all:\n\ncheck:\n\t@true\n" to:@"Makefile"];
    [self write:@"#import <XCTest/XCTest.h>\n@interface CalcTests : XCTestCase\n@end\n\n@implementation CalcTests\n\n"
                @"- (void)testAdds {\n}\n\n@end\n" to:@"CalcTests/CalcTests.m"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    UDRunUntil(controller.testNavigator.catalog.allTests.count == 1, 30);
    XCTAssertEqualObjects([controller.testNavigator.catalog.allTests valueForKey:@"name"], @[ @"testAdds" ]);
    XCTAssertEqualObjects(controller.testNavigator.summaryLabel.stringValue, @"1 test");
    [controller.testNavigator revealItem:controller.testNavigator.catalog.allTests.firstObject];

    NSString *more = [_folder stringByAppendingPathComponent:@"CalcTests/MoreTests.m"];
    [self write:@"#import <XCTest/XCTest.h>\n@interface MoreTests : XCTestCase\n@end\n\n@implementation MoreTests\n\n"
                @"- (void)testMore {\n}\n\n@end\n" to:@"CalcTests/MoreTests.m"];
    [controller performSelector:@selector(fileWatcher:didSeeChangesAtPaths:) withObject:nil withObject:[NSSet setWithObject:more]];
    UDRunUntil(controller.testNavigator.catalog.allTests.count == 2, 30);
    XCTAssertEqualObjects([[controller.testNavigator.catalog.allTests valueForKey:@"name"] sortedArrayUsingSelector:@selector(compare:)],
                          (@[ @"testAdds", @"testMore" ]));
    NSOutlineView *outline = controller.testNavigator.outlineView;
    XCTAssertEqualObjects([controller.testNavigator textOfRow:outline.selectedRow], @"◇ testAdds", @"still chosen");
    [controller close];
    [workspace close];
}

/// A catalog's results: copied with it, taken by the catalog found again;
/// outdated by a change to their file, once they ran; run again, current.
- (void)testATestsResultIsOutdatedByAChangeToWhatItTests {
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    UDTestRunner *runner = [[UDCommandTestRunner alloc] initWithProject:self.project];
    catalog.runners = @[ runner ];
    UDTestSuite *suite = [catalog addSuiteNamed:@"CalcTests"];
    suite.runner = runner;
    NSString *file = [_folder stringByAppendingPathComponent:@"CalcTests.m"];
    [self write:@"" to:@"CalcTests.m"];
    UDRunUntil(NO, 0.01);
    UDTest *adds = [catalog addTest:@"testAdds" toSuite:suite];
    UDTest *divides = [catalog addTest:@"testDivides" toSuite:suite];
    UDTest *elsewhere = [catalog addTest:@"testElsewhere" toSuite:suite];
    adds.path = divides.path = suite.path = file;
    elsewhere.path = [_folder stringByAppendingPathComponent:@"Other.m"];
    adds.status = elsewhere.status = UDTestStatusPassed;
    XCTAssertEqualObjects([catalog markResultsOutdatedByChangesAtPaths:[NSSet setWithObject:file]], @[],
                          @"a change before they ran (seen late): none");
    UDRunUntil(NO, 0.01);
    [self write:@"// changed\n" to:@"CalcTests.m"];

    XCTAssertTrue([catalog testsMayChangeWithPaths:[NSSet setWithObject:file]], @"a test's file");
    XCTAssertFalse([catalog testsMayChangeWithPaths:[NSSet setWithObject:[_folder stringByAppendingPathComponent:@"README"]]]);
    XCTAssertEqualObjects([catalog markResultsOutdatedByChangesAtPaths:[NSSet setWithObject:file]], @[ adds ],
                          @"its file's tests that ran");
    XCTAssertTrue(adds.outdated);
    XCTAssertTrue(suite.outdated);
    XCTAssertFalse(divides.outdated, @"not run: nothing to outdate");
    XCTAssertFalse(elsewhere.outdated);

    UDTestCatalog *copy = [catalog copy];
    XCTAssertTrue([copy testNamed:@"testAdds" inSuite:@"CalcTests"].outdated);
    XCTAssertEqual([copy testNamed:@"testElsewhere" inSuite:@"CalcTests"].status, UDTestStatusPassed);
    XCTAssertEqualObjects(copy.runners, catalog.runners);
    XCTAssertNotEqual([copy testNamed:@"testAdds" inSuite:@"CalcTests"], adds, @"its own tests");

    UDTestCatalog *again = [[UDTestCatalog alloc] init];
    [again addTest:@"testAdds" toSuite:[again addSuiteNamed:@"CalcTests"]];
    [again takeResultsOfCatalog:catalog];
    XCTAssertTrue([again testNamed:@"testAdds" inSuite:@"CalcTests"].outdated, @"found again, still outdated");

    adds.status = UDTestStatusFailed;
    XCTAssertFalse(adds.outdated, @"run again");
    XCTAssertFalse(suite.outdated);
}

/// The Test navigator's rows in a narrow pane: a long test's name cut short
/// at its end, beside its mark, not wrapped out of the row.
- (void)testATestsLongNameIsCutShortInItsRow {
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    UDTestSuite *suite = [catalog addSuiteNamed:@"RDLCanvasTests"];
    UDTest *test = [catalog addTest:@"testACellsContentsAreNotArrangedLikeItemsOnThePage" toSuite:suite];
    test.status = UDTestStatusPassed;
    UDTestNavigatorViewController *navigator = [[UDTestNavigatorViewController alloc] init];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 220, 200) styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    navigator.view.frame = window.contentView.bounds;
    [window.contentView addSubview:navigator.view];
    navigator.catalog = catalog;
    NSOutlineView *outline = navigator.outlineView;
    NSAttributedString *row = [outline.dataSource outlineView:outline objectValueForTableColumn:outline.tableColumns.firstObject byItem:test];
    NSParagraphStyle *style = [row attribute:NSParagraphStyleAttributeName atIndex:row.length - 1 effectiveRange:NULL];
    XCTAssertEqual(style.lineBreakMode, NSLineBreakByTruncatingTail, @"the name, cut short, not wrapped");
    XCTAssertEqual([row attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL], style, @"the mark's too: one paragraph");
    [window close];
}

/// CTest's and GoogleTest's output, as their runs print it.
- (void)testCTestsAndGoogleTestsOutputMarksTheirTests {
    UDTestCatalog *catalog = [self catalogOfSources:@{}];
    UDTestSuite *ctest = [catalog addSuiteNamed:@"CTest"];
    ctest.kind = @"ctest";
    UDTest *adds = [catalog addTest:@"adds" toSuite:ctest];
    UDTest *divides = [catalog addTest:@"divides" toSuite:ctest];
    XCTAssertEqualObjects(adds.identifier, @"adds", @"CTest's test, by its name");
    [catalog readLine:@"    Start 1: adds"];
    XCTAssertEqual(adds.status, UDTestStatusRunning);
    [catalog readLine:@"1/2 Test #1: adds .............................   Passed    0.00 sec"];
    [catalog readLine:@"2/2 Test #2: divides ..........................***Failed    0.01 sec"];
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertEqual(divides.status, UDTestStatusFailed);

    UDTestSuite *calc = [catalog addSuiteNamed:@"Calc"];
    calc.kind = @"gtest";
    UDTest *gadds = [catalog addTest:@"Adds" toSuite:calc];
    UDTest *gdivides = [catalog addTest:@"Divides" toSuite:calc];
    XCTAssertEqualObjects(gadds.identifier, @"Calc.Adds", @"--gtest_filter's");
    [catalog readLine:@"[ RUN      ] Calc.Adds"];
    XCTAssertEqual(gadds.status, UDTestStatusRunning);
    [catalog readLine:@"[       OK ] Calc.Adds (0 ms)"];
    XCTAssertNil([catalog readLine:@"[ RUN      ] Calc.Divides"]);
    XCTAssertNil([catalog readLine:@"/src/calc_test.cc:12: Failure"]);
    XCTAssertNil([catalog readLine:@"Expected equality of these values:"]);
    XCTAssertNil([catalog readLine:@"  1 / 2"]);
    UDTestFailure *failure = [catalog readLine:@"[  FAILED  ] Calc.Divides (0 ms)"];
    XCTAssertEqual(gadds.status, UDTestStatusPassed);
    XCTAssertEqual(gdivides.status, UDTestStatusFailed);
    XCTAssertEqual(failure.test, gdivides);
    XCTAssertEqualObjects(failure.file, @"/src/calc_test.cc");
    XCTAssertEqual(failure.line, 12);
    XCTAssertEqualObjects(failure.message, @"Expected equality of these values: 1 / 2");
    XCTAssertEqualObjects(gdivides.failures, @[ @"Expected equality of these values: 1 / 2" ]);
    [catalog readLine:@"[  FAILED  ] Calc.Divides"];
    XCTAssertEqual(gdivides.status, UDTestStatusFailed, @"the summary's line, again");
}

/// What the runners and the tools say, as UDCode reads it: TestMate's glob,
/// GoogleTest's listing, CTest's JSON, xcodebuild's build settings, TestMate's
/// debug template.
- (void)testTheRunnersAreReadAsTheySay {
    NSString *glob = @"{build,Build,BUILD,out,Out,OUT}/**/*{test,Test,TEST}*";
    XCTAssertTrue([UDPlugin(UDGoogleTestRunner) path:@"build/calc_test" matchesGlob:glob]);
    XCTAssertTrue([UDPlugin(UDGoogleTestRunner) path:@"out/tests/bin/UnitTests" matchesGlob:glob]);
    XCTAssertFalse([UDPlugin(UDGoogleTestRunner) path:@"src/calc_test.cc" matchesGlob:glob]);
    XCTAssertFalse([UDPlugin(UDGoogleTestRunner) path:@"build/calc" matchesGlob:glob]);
    XCTAssertTrue([UDPlugin(UDGoogleTestRunner) path:@"bin/a.test" matchesGlob:@"bin/*.test"]);

    XCTAssertEqualObjects([UDPlugin(UDGoogleTestRunner) testsOfListing:@"Calc.\n  Adds\n  Divides\nParam/Squares.\n  Of/0  # GetParam() = 1\n"],
                          (@[ @"Calc.Adds", @"Calc.Divides", @"Param/Squares.Of/0" ]));

    NSString *json = @"{ \"kind\": \"ctestInfo\", \"tests\": [ { \"name\": \"adds\", \"command\": [ \"/b/calc_test\", \"adds\" ], "
                     @"\"properties\": [ { \"name\": \"WORKING_DIRECTORY\", \"value\": \"/b\" } ] }, { \"name\": \"divides\" } ] }";
    NSArray *ctests = [UDPlugin(UDCTestRunner) testsOfJSON:json];
    XCTAssertEqual(ctests.count, 2u);
    XCTAssertEqualObjects(ctests[0][@"command"], (@[ @"/b/calc_test", @"adds" ]));
    XCTAssertEqualObjects(ctests[0][@"directory"], @"/b");

    NSArray *targets = [UDPlugin(UDXcodeBuildSystem) targetsOfBuildSettings:@"Build settings for action build and target Calculator:\n"
                                                          @"    PRODUCT_TYPE = com.apple.product-type.application\n\n"
                                                          @"Build settings for action build and target CalculatorTests:\n"
                                                          @"    PRODUCT_TYPE = com.apple.product-type.bundle.unit-test\n"
                                                          @"    TEST_HOST = /b/Calculator.app/Contents/MacOS/Calculator\n"];
    XCTAssertEqualObjects([targets valueForKey:@"TARGET_NAME"], (@[ @"Calculator", @"CalculatorTests" ]));
    XCTAssertEqualObjects(targets[1][@"TEST_HOST"], @"/b/Calculator.app/Contents/MacOS/Calculator");

    // TestMate's debug template, with its placeholders, read as launch.json's are
    [self write:@"{ // TestMate's\n \"testMate.cpp.debug.configTemplate\": { \"type\": \"cppdbg\", \"MIMode\": \"gdb\", "
                @"\"program\": \"${exec}\", \"args\": \"${argsArray}\", \"cwd\": \"${cwd}\" },\n"
                @" \"testMate.cpp.test.executables\": \"bin/*.test\", \"cmake.buildDirectory\": \"${workspaceFolder}/out\" }\n"
             to:@".vscode/settings.json"];
    UDTasks *tasks = [[UDTasks alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder] currentFileURL:nil];
    // an absolute folder as the system writes one (/b is not, on Windows)
    NSString *b = [_folder stringByAppendingPathComponent:@"b"];
    NSString *calcTest = [b stringByAppendingPathComponent:@"calc_test"];
    UDLaunchConfiguration *debug = [tasks testDebugConfigurationForExecutable:calcTest arguments:@[ @"--gtest_filter=Calc.Adds" ]
                                                                    directory:b];
    XCTAssertEqualObjects(debug.program, calcTest);
    XCTAssertEqualObjects(debug.arguments, @[ @"--gtest_filter=Calc.Adds" ]);
    XCTAssertEqualObjects(debug.directory, b);
    XCTAssertEqualObjects(debug.debugger, @"gdb", @"cppdbg with gdb");
    XCTAssertEqualObjects([[[UDPlugin(UDGoogleTestRunner) alloc] initWithProject:self.project] globs], @[ @"bin/*.test" ], @"TestMate's own setting");
    XCTAssertEqualObjects([[[UDPlugin(UDCMakeBuildSystem) alloc] initWithProject:self.project] buildDirectory],
                          [_folder stringByAppendingPathComponent:@"out"], @"CMake Tools' cmake.buildDirectory");
}

/// A CMake project's tests, as CTest has them (add_test): listed, run,
/// one run alone, one debugged to a breakpoint in what it runs.
- (void)testCTestsRunAndDebugFromTheWindow {
    if (![UDToolLocator pathOfTool:@"cmake"] || ![UDToolLocator pathOfTool:@"ctest"]) {
        NSLog(@"UDProjectTests: no cmake here; its case checks nothing");
        return;
    }
    [self write:@"cmake_minimum_required(VERSION 3.14)\nproject(calc C)\nenable_testing()\n"
                @"add_executable(calc_test calc_test.c)\n"
                @"add_test(NAME adds COMMAND calc_test adds)\nadd_test(NAME divides COMMAND calc_test divides)\n" to:@"CMakeLists.txt"];
    [self write:@"#include <stdio.h>\n#include <string.h>\n"
                @"int main(int argc, char **argv) {\n"
                @"    int result = 1 / 2;\n"
                @"    if (argc > 1 && strcmp(argv[1], \"divides\") == 0) {\n"
                @"        printf(\"divides: %d\\n\", result);\n"
                @"        return result == 1 ? 0 : 1;\n"
                @"    }\n"
                @"    return 1 + 1 == 2 ? 0 : 1;\n"
                @"}\n" to:@"calc_test.c"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    [controller build:nil];
    UDRunUntil(!controller.buildRunner.running, 120);
    XCTAssertTrue(controller.buildRunner.succeeded, @"%@", controller.buildRunner.output);
    [controller reloadTests];
    UDTestCatalog *catalog = controller.testCatalog;
    UDTest *adds = [catalog testNamed:@"adds" inSuite:@"CTest"];
    UDTest *divides = [catalog testNamed:@"divides" inSuite:@"CTest"];
    XCTAssertNotNil(adds, @"%@", [catalog.allTests valueForKey:@"identifier"]);
    XCTAssertEqualObjects(divides.command.lastObject, @"divides");

    [controller test:nil];
    UDRunUntil(!controller.buildRunner.running, 120);
    XCTAssertEqual(adds.status, UDTestStatusPassed, @"%@", controller.buildRunner.output);
    XCTAssertEqual(divides.status, UDTestStatusFailed, @"%@", controller.buildRunner.output);

    [controller runTests:@[ adds ] debugging:NO];
    UDRunUntil(!controller.buildRunner.running, 120);
    XCTAssertEqual(adds.status, UDTestStatusPassed);
    XCTAssertFalse([controller.buildRunner.output containsString:@"divides"], @"alone: %@", controller.buildRunner.output);

    if ([UDDebugger adapterCommandForDebugger:nil]) {
        NSString *source = [_folder stringByAppendingPathComponent:@"calc_test.c"];
        [controller.breakpoints addBreakpointAtLine:6 inFile:source];
        [controller runTests:@[ divides ] debugging:YES];
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped && controller.debugSession.selectedFrame, 120);
        XCTAssertEqual(controller.debugSession.selectedFrame.line, 6, @"%@ %@", controller.buildRunner.output,
                       controller.debugSession.consoleText);
        [controller.debugSession continueExecution];
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 60);
        [controller.breakpoints removeAllBreakpoints];
    }
    [controller close];
    [workspace close];
}

/// An Xcode project's tests (UD_TEST_XCODE_PROJECT: a copy of one, as
/// UDCalc's): its scheme's test target, xcodebuild test, one test alone.
- (void)testAnXcodeProjectsTestsRun {
    NSString *folder = NSProcessInfo.processInfo.environment[@"UD_TEST_XCODE_PROJECT"];
#ifdef __APPLE__
    if (!folder.length) {
        NSLog(@"UDProjectTests: no UD_TEST_XCODE_PROJECT; its case checks nothing");
        return;
    }
    NSString *scheme = NSProcessInfo.processInfo.environment[@"UD_TEST_XCODE_SCHEME"];
    UDProject *project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:folder]];
    if (scheme.length) project.preferredSchemeIdentifier = [@"Xcode: " stringByAppendingString:scheme];
    UDXcodeBuildSystem *xcode = (UDXcodeBuildSystem *)project.buildSystem;
    XCTAssertEqualObjects(xcode.name, @"Xcode");
    XCTAssertNotNil(xcode.scheme);
    XCTAssertTrue(xcode.testTargets.count > 0, @"%@", xcode.testTargets);
    XCTAssertTrue([project.testCommand containsString:@" -scheme "], @"%@", project.testCommand);
    [self checkTestsOfXcodeProjectInFolder:folder scheme:scheme];
#else
    (void)folder;
#endif
}

/// An Xcode project's tests from the window: all of them, one alone, one
/// debugged.
- (void)checkTestsOfXcodeProjectInFolder:(NSString *)folder {
    [self checkTestsOfXcodeProjectInFolder:folder scheme:nil];
}

- (void)checkTestsOfXcodeProjectInFolder:(NSString *)folder scheme:(nullable NSString *)scheme {
    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:folder]];
    UDDocumentWindowController *controller = workspace.windowControllers.firstObject;
    if (scheme.length) controller.selectedScheme = [@"Xcode: " stringByAppendingString:scheme];
    UDTestCatalog *catalog = controller.testCatalog;
    XCTAssertTrue(catalog.allTests.count > 0);
    for (UDTest *test in catalog.allTests) XCTAssertNotNil(test.path, @"%@ is found in the sources", test.identifier);
    [controller test:nil];
    UDRunUntil(!controller.buildRunner.running, 600);
    XCTAssertTrue(catalog.passedCount + catalog.failedCount > 0, @"%@", controller.buildRunner.output);
    XCTAssertEqual(catalog.passedCount + catalog.failedCount, catalog.allTests.count, @"each marked: %@", controller.activityText);
#ifdef __APPLE__
    // the editor's flags for a test's file, as clangd gets them, compile it (XCTest, the scheme's products)
    NSDictionary *compile = [(UDXcodeBuildSystem *)controller.project.buildSystem compileCommands][UDRealPath(catalog.allTests.firstObject.path)];
    NSMutableArray<NSString *> *syntax = [compile[@"compilationCommand"] mutableCopy];
    XCTAssertNotNil(syntax, @"%@ has a compile command", catalog.allTests.firstObject.path);
    if (syntax) {
        [syntax replaceObjectAtIndex:[syntax indexOfObject:@"-c"] withObject:@"-fsyntax-only"];
        NSTask *clang = [[NSTask alloc] init];
        clang.launchPath = @"/usr/bin/xcrun";
        clang.arguments = syntax;
        clang.currentDirectoryPath = compile[@"workingDirectory"];
        NSPipe *said = [NSPipe pipe];
        clang.standardError = said;
        clang.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        [clang launch];
        NSData *errors = [said.fileHandleForReading readDataToEndOfFile];
        [clang waitUntilExit];
        XCTAssertEqual(clang.terminationStatus, 0, @"%@", [[NSString alloc] initWithData:errors encoding:NSUTF8StringEncoding]);
    }
#endif
    UDTest *one = catalog.allTests.firstObject;
    UDTest *other = catalog.allTests.lastObject;
    [catalog resetTests:nil];
    [controller runTests:@[ one ] debugging:NO];
    UDRunUntil(!controller.buildRunner.running, 600);
    XCTAssertNotEqual(one.status, UDTestStatusNotRun, @"%@", controller.buildRunner.output);
    XCTAssertEqual(other.status, UDTestStatusNotRun, @"alone");
    for (UDTest *debugged in [NSOrderedSet orderedSetWithObjects:one, other, nil]) {
        if (![UDDebugger adapterCommandForDebugger:@"lldb"] || !debugged.path) continue;
        [controller.breakpoints addBreakpointAtLine:debugged.line + 1 inFile:debugged.path];
        [controller runTests:@[ debugged ] debugging:YES];
        // the breakpoint's stop (not the attach's, in dyld)
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped && controller.debugSession.selectedFrame.path, 300);
        XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateStopped, @"%@: %@ %@", debugged.name,
                       controller.buildRunner.output, controller.debugSession.consoleText);
        XCTAssertEqualObjects(controller.debugSession.selectedFrame.path.lastPathComponent, debugged.path.lastPathComponent,
                              @"%@ in %@", controller.debugSession.selectedFrame.name, controller.debugSession.consoleText);
        // a line may have more than one location (a macro's), each a stop
        for (NSUInteger stops = 0; controller.debugSession.state == UDDebugSessionStateStopped && stops < 10; stops++) {
            [controller.debugSession continueExecution];
            UDRunUntil(controller.debugSession.state == UDDebugSessionStateStopped
                       || (!controller.buildRunner.running && controller.debugSession.state != UDDebugSessionStateStopped), 300);
        }
        XCTAssertFalse(controller.buildRunner.running, @"%@: %@", debugged.name, controller.buildRunner.output);
        UDRunUntil(controller.debugSession.state == UDDebugSessionStateEnded, 60);
        XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateEnded, @"%@: %@", debugged.name, controller.debugSession.consoleText);
        XCTAssertTrue(debugged.status == UDTestStatusPassed || debugged.status == UDTestStatusFailed, @"%@ marked: %ld %@",
                      debugged.name, (long)debugged.status, controller.buildRunner.output);
        [controller.breakpoints removeAllBreakpoints];
    }
    // debugged without a breakpoint: run to its end under the debugger, marked
    if ([UDDebugger adapterCommandForDebugger:@"lldb"]) {
        [catalog resetTests:nil];
        [controller runTests:@[ one ] debugging:YES];
        UDRunUntil(controller.debugSession && controller.debugSession.state == UDDebugSessionStateEnded && !controller.buildRunner.running, 300);
        XCTAssertEqual(controller.debugSession.state, UDDebugSessionStateEnded, @"%@ %@", controller.buildRunner.output,
                       controller.debugSession.consoleText);
        XCTAssertFalse(controller.buildRunner.running, @"%@", controller.buildRunner.output);
        XCTAssertTrue(one.status == UDTestStatusPassed || one.status == UDTestStatusFailed, @"marked: %ld %@ %@",
                      (long)one.status, controller.buildRunner.output, controller.debugSession.consoleText);
        XCTAssertEqual(other.status, UDTestStatusNotRun, @"alone");
    }
    [controller close];
    [workspace close];
}

/// An Xcode project as libs-xcode's buildtool builds it on GNUstep: an
/// application, tests compiled with a source of it, tests run inside it
/// (TEST_HOST); a shared scheme building and running the application with
/// an argument and a variable, testing both.
- (void)writeXcodeProjectOfAppAndTests {
    [self write:@"#import <Foundation/Foundation.h>\nint CalcAdd(int a, int b);\n" to:@"Sources/Calc.h"];
    [self write:@"#import \"Calc.h\"\nint CalcAdd(int a, int b) { return a + b; }\n" to:@"Sources/Calc.m"];
    [self write:@"#import <XCTest/XCTest.h>\n#import \"Calc.h\"\n"
                @"@interface CalcTests : XCTestCase\n@end\n@implementation CalcTests\n"
                @"- (void)testAdds {\n    XCTAssertEqual(CalcAdd(1, 1), 2);\n}\n"
                @"- (void)testSubtracts {\n    XCTAssertEqual(CalcAdd(1, -1), 1, @\"not yet\");\n}\n@end\n" to:@"CalcTests/CalcTests.m"];
    [self write:@"#import <AppKit/AppKit.h>\n@interface AppDelegate : NSObject\n@property BOOL launched;\n@end\n"
                @"@implementation AppDelegate\n"
                @"- (void)applicationDidFinishLaunching:(NSNotification *)notification {\n    self.launched = YES;\n}\n@end\n"
                @"int main(int argc, const char *argv[]) {\n"
                @"    NSApplication *app = [NSApplication sharedApplication];\n"
                @"    [app setDelegate:[[AppDelegate alloc] init]];\n    [app run];\n    return 0;\n}\n" to:@"App/main.m"];
    [self write:@"#import <AppKit/AppKit.h>\n#import <XCTest/XCTest.h>\n"
                @"@interface AppTests : XCTestCase\n@end\n@implementation AppTests\n"
                @"- (void)testRunsInsideTheApp {\n"
                @"    XCTAssertEqualObjects([(NSObject *)NSApp.delegate valueForKey:@\"launched\"], @YES);\n}\n@end\n"
                to:@"AppTests/AppTests.m"];

    NSMutableDictionary *objects = [NSMutableDictionary dictionary];
    __block NSUInteger count = 0;
    NSString *(^add)(NSDictionary *) = ^(NSDictionary *object) {
        NSString *identifier = [NSString stringWithFormat:@"%024lX", (unsigned long)++count];
        objects[identifier] = object;
        return identifier;
    };
    NSString *(^configurations)(NSDictionary *) = ^(NSDictionary *settings) {
        NSMutableArray *each = [NSMutableArray array];
        for (NSString *name in @[ @"Debug", @"Release" ]) {
            [each addObject:add(@{ @"isa": @"XCBuildConfiguration", @"name": name, @"buildSettings": settings })];
        }
        return add(@{ @"isa": @"XCConfigurationList", @"buildConfigurations": each, @"defaultConfigurationName": @"Debug" });
    };
    NSString *(^file)(NSString *, NSString *) = ^(NSString *path, NSString *type) {
        return add(@{ @"isa": @"PBXFileReference", @"lastKnownFileType": type, @"path": path, @"sourceTree": @"<group>" });
    };
    NSString *(^product)(NSString *, NSString *) = ^(NSString *path, NSString *type) {
        return add(@{ @"isa": @"PBXFileReference", @"explicitFileType": type, @"includeInIndex": @"0", @"path": path,
                      @"sourceTree": @"BUILT_PRODUCTS_DIR" });
    };
    NSString *(^phase)(NSString *, NSArray *) = ^(NSString *kind, NSArray *files) {
        NSMutableArray *built = [NSMutableArray array];
        for (NSString *reference in files) [built addObject:add(@{ @"isa": @"PBXBuildFile", @"fileRef": reference })];
        return add(@{ @"isa": kind, @"files": built });
    };
    NSString *(^target)(NSString *, NSString *, NSString *, NSDictionary *, NSArray *) =
        ^(NSString *name, NSString *type, NSString *made, NSDictionary *settings, NSArray *sources) {
            NSMutableDictionary *all = [settings mutableCopy];
            all[@"PRODUCT_NAME"] = name;
            all[@"SDKROOT"] = @"macosx";
            return add(@{ @"isa": @"PBXNativeTarget", @"name": name, @"productName": name, @"productReference": made,
                          @"productType": type, @"buildConfigurationList": configurations(all),
                          @"buildPhases": @[ phase(@"PBXSourcesBuildPhase", sources), phase(@"PBXFrameworksBuildPhase", @[]),
                                             phase(@"PBXResourcesBuildPhase", @[]) ] });
        };
    NSString *calcH = file(@"Sources/Calc.h", @"sourcecode.c.h"), *calcM = file(@"Sources/Calc.m", @"sourcecode.c.objc");
    NSString *testsM = file(@"CalcTests/CalcTests.m", @"sourcecode.c.objc"), *mainM = file(@"App/main.m", @"sourcecode.c.objc");
    NSString *appTestsM = file(@"AppTests/AppTests.m", @"sourcecode.c.objc");
    NSString *app = product(@"CalcApp.app", @"wrapper.application"), *tests = product(@"CalcTests.xctest", @"wrapper.cfbundle");
    NSString *appTests = product(@"AppTests.xctest", @"wrapper.cfbundle");
    NSString *unitTest = @"com.apple.product-type.bundle.unit-test";
    NSArray *targets = @[ target(@"CalcApp", @"com.apple.product-type.application", app, @{ @"GENERATE_INFOPLIST_FILE": @"YES", @"CLANG_ENABLE_MODULES": @"YES" }, @[ calcM, mainM ]),
                          target(@"CalcTests", unitTest, tests, @{ @"HEADER_SEARCH_PATHS": @"Sources" }, @[ calcM, testsM ]),
                          target(@"AppTests", unitTest, appTests,
                                 @{ @"TEST_HOST": @"$(BUILT_PRODUCTS_DIR)/CalcApp.app/Contents/MacOS/CalcApp",
                                    @"BUNDLE_LOADER": @"$(TEST_HOST)" }, @[ appTestsM ]) ];
    NSString *products = add(@{ @"isa": @"PBXGroup", @"name": @"Products", @"children": @[ app, tests, appTests ],
                                @"sourceTree": @"<group>" });
    NSString *main = add(@{ @"isa": @"PBXGroup", @"children": @[ calcH, calcM, testsM, mainM, appTestsM, products ],
                            @"sourceTree": @"<group>" });
    NSString *root = add(@{ @"isa": @"PBXProject", @"buildConfigurationList": configurations(@{ @"SDKROOT": @"macosx" }),
                            @"compatibilityVersion": @"Xcode 15.0", @"developmentRegion": @"en", @"hasScannedForEncodings": @"0",
                            @"mainGroup": main, @"productRefGroup": products, @"projectDirPath": @"", @"projectRoot": @"",
                            @"targets": targets });
    NSDictionary *project = @{ @"archiveVersion": @"1", @"classes": @{}, @"objectVersion": @"56", @"objects": objects,
                               @"rootObject": root };
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:project format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    [self write:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] to:@"Calc.xcodeproj/project.pbxproj"];

    NSXMLElement *(^element)(NSString *, NSDictionary *, NSArray *) = ^(NSString *name, NSDictionary *attributes, NSArray *children) {
        NSXMLElement *made = [NSXMLElement elementWithName:name];
        for (NSString *key in attributes) [made addAttribute:[NSXMLNode attributeWithName:key stringValue:attributes[key]]];
        for (NSXMLNode *child in children) [made addChild:child];
        return made;
    };
    NSXMLElement *(^reference)(NSUInteger) = ^(NSUInteger index) {
        NSString *name = @[ @"CalcApp", @"CalcTests", @"AppTests" ][index];
        return element(@"BuildableReference", @{ @"BuildableIdentifier": @"primary", @"BlueprintIdentifier": targets[index],
                                                 @"BuildableName": @[ @"CalcApp.app", @"CalcTests.xctest", @"AppTests.xctest" ][index],
                                                 @"BlueprintName": name, @"ReferencedContainer": @"container:Calc.xcodeproj" }, @[]);
    };
    NSXMLElement *testable = element(@"TestableReference", @{ @"skipped": @"NO" }, @[ reference(1) ]);
    NSXMLElement *hosted = element(@"TestableReference", @{ @"skipped": @"NO" }, @[ reference(2) ]);
    NSXMLElement *scheme = element(@"Scheme", @{ @"LastUpgradeVersion": @"1500", @"version": @"1.7" }, @[
        element(@"BuildAction", @{ @"parallelizeBuildables": @"YES", @"buildImplicitDependencies": @"YES" }, @[
            element(@"BuildActionEntries", @{}, @[
                element(@"BuildActionEntry", @{ @"buildForTesting": @"YES", @"buildForRunning": @"YES" }, @[ reference(0) ]) ]) ]),
        element(@"TestAction", @{ @"buildConfiguration": @"Debug", @"shouldUseLaunchSchemeArgsEnv": @"YES" }, @[
            element(@"Testables", @{}, @[ testable, hosted ]) ]),
        element(@"LaunchAction", @{ @"buildConfiguration": @"Debug", @"useCustomWorkingDirectory": @"NO" }, @[
            element(@"BuildableProductRunnable", @{ @"runnableDebuggingMode": @"0" }, @[ reference(0) ]),
            element(@"CommandLineArguments", @{}, @[
                element(@"CommandLineArgument", @{ @"argument": @"--mode \"two words\"", @"isEnabled": @"YES" }, @[]),
                element(@"CommandLineArgument", @{ @"argument": @"--off", @"isEnabled": @"NO" }, @[]) ]),
            element(@"EnvironmentVariables", @{}, @[
                element(@"EnvironmentVariable", @{ @"key": @"CALC_HOME", @"value": @"$(PROJECT_DIR)/App", @"isEnabled": @"YES" }, @[]) ]) ]) ]);
    NSXMLDocument *document = [[NSXMLDocument alloc] initWithRootElement:scheme];
    document.characterEncoding = @"UTF-8";
    document.version = @"1.0";
    [self write:[[NSString alloc] initWithData:[document XMLDataWithOptions:NSXMLNodePrettyPrint] encoding:NSUTF8StringEncoding]
             to:@"Calc.xcodeproj/xcshareddata/xcschemes/CalcApp.xcscheme"];
}

/// An Xcode project whose groups are each kind Xcode writes: groups with
/// and without a folder, localized files (a variant group), a file from the
/// project's folder (SOURCE_ROOT), a folder kept in step with the disk
/// (Xcode 16's), a folder reference, a product; @a extra files more in the
/// main group.
- (void)writeXcodeProjectOfGroups:(NSArray<NSString *> *)extra {
    [self write:@"int CalcAdd(int a, int b);\n" to:@"Sources/Calc.h"];
    [self write:@"int CalcAdd(int a, int b) { return a + b; }\n" to:@"Sources/Calc.m"];
    [self write:@"\"Hello\" = \"Hello\";\n" to:@"Res/en.lproj/Localizable.strings"];
    [self write:@"\"Hello\" = \"Hallo\";\n" to:@"Res/de.lproj/Localizable.strings"];
    [self write:@"# Calc\n" to:@"README.md"];
    [self write:@"int main(void) { return 0; }\n" to:@"App/main.m"];
    [self write:@"\n" to:@"App/Views/View.m"];
    [self write:@"\n" to:@"App/.hidden"];
    [self write:@"# Guide\n" to:@"Docs/Guide.md"];

    NSMutableDictionary *objects = [NSMutableDictionary dictionary];
    __block NSUInteger count = 0;
    NSString *(^add)(NSDictionary *) = ^(NSDictionary *object) {
        NSString *identifier = [NSString stringWithFormat:@"%024lX", (unsigned long)++count];
        objects[identifier] = object;
        return identifier;
    };
    NSString *(^file)(NSDictionary *) = ^(NSDictionary *fields) {
        NSMutableDictionary *object = [@{ @"isa": @"PBXFileReference", @"sourceTree": @"<group>" } mutableCopy];
        [object addEntriesFromDictionary:fields];
        return add(object);
    };
    NSString *calcM = file(@{ @"path": @"Calc.m" });
    NSString *sources = add(@{ @"isa": @"PBXGroup", @"path": @"Sources", @"sourceTree": @"<group>",
                               @"children": @[ file(@{ @"path": @"Calc.h" }), calcM ] });
    NSString *strings = add(@{ @"isa": @"PBXVariantGroup", @"name": @"Localizable.strings", @"sourceTree": @"<group>",
                               @"children": @[ file(@{ @"name": @"en", @"path": @"en.lproj/Localizable.strings" }),
                                               file(@{ @"name": @"de", @"path": @"de.lproj/Localizable.strings" }) ] });
    NSString *resources = add(@{ @"isa": @"PBXGroup", @"name": @"Resources", @"path": @"Res", @"sourceTree": @"<group>",
                                 @"children": @[ strings ] });
    NSString *readme = file(@{ @"path": @"README.md", @"sourceTree": @"SOURCE_ROOT" });
    NSString *app = add(@{ @"isa": @"PBXFileSystemSynchronizedRootGroup", @"path": @"App", @"sourceTree": @"<group>" });
    NSString *docs = file(@{ @"path": @"Docs", @"lastKnownFileType": @"folder" });
    NSString *product = file(@{ @"path": @"Calc.app", @"sourceTree": @"BUILT_PRODUCTS_DIR" });
    NSString *products = add(@{ @"isa": @"PBXGroup", @"name": @"Products", @"sourceTree": @"<group>", @"children": @[ product ] });
    NSMutableArray *children = [@[ sources, resources, readme, app, docs, products ] mutableCopy];
    for (NSString *path in extra) {
        [self write:@"\n" to:path];
        [children addObject:file(@{ @"path": path })];
    }
    NSString *main = add(@{ @"isa": @"PBXGroup", @"sourceTree": @"<group>", @"children": children });
    NSString *configuration = add(@{ @"isa": @"XCBuildConfiguration", @"name": @"Debug", @"buildSettings": @{} });
    NSString *list = add(@{ @"isa": @"XCConfigurationList", @"buildConfigurations": @[ configuration ],
                            @"defaultConfigurationName": @"Debug" });
    NSString *targetConfiguration = add(@{ @"isa": @"XCBuildConfiguration", @"name": @"Debug",
                                           @"buildSettings": @{ @"PRODUCT_NAME": @"Calc", @"SDKROOT": @"macosx",
                                                                @"CLANG_ENABLE_OBJC_ARC": @"YES",
                                                                @"GCC_PREPROCESSOR_DEFINITIONS": @[ @"CALC_DEBUG=1", @"$(inherited)" ] } });
    NSString *targetList = add(@{ @"isa": @"XCConfigurationList", @"buildConfigurations": @[ targetConfiguration ],
                                  @"defaultConfigurationName": @"Debug" });
    NSString *built = add(@{ @"isa": @"PBXBuildFile", @"fileRef": calcM, @"settings": @{ @"COMPILER_FLAGS": @"-DONLY_CALC" } });
    NSString *compile = add(@{ @"isa": @"PBXSourcesBuildPhase", @"files": @[ built ] });
    NSString *target = add(@{ @"isa": @"PBXNativeTarget", @"name": @"Calc", @"productName": @"Calc", @"productReference": product,
                              @"productType": @"com.apple.product-type.application", @"buildConfigurationList": targetList,
                              @"buildPhases": @[ compile ], @"fileSystemSynchronizedGroups": @[ app ] });
    NSString *root = add(@{ @"isa": @"PBXProject", @"buildConfigurationList": list, @"compatibilityVersion": @"Xcode 15.0",
                            @"mainGroup": main, @"productRefGroup": products, @"projectDirPath": @"", @"projectRoot": @"",
                            @"targets": @[ target ] });
    NSDictionary *project = @{ @"archiveVersion": @"1", @"classes": @{}, @"objectVersion": @"77", @"objects": objects,
                               @"rootObject": root };
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:project format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    [self write:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] to:@"Calc.xcodeproj/project.pbxproj"];
}

/// What an Xcode project's targets compile, and how, for clangd: each
/// source file's command from its target's settings, the project's header
/// folders searched as Xcode's header map finds headers, the file's own
/// flags; the project's headers as Objective-C headers, and the rest, with
/// the first target's flags.
- (void)testAnXcodeTargetsSourcesCompileAsItsSettingsSay {
    [self writeXcodeProjectOfGroups:@[]];
    [self write:@"#define CALC_CONFIG 1\n" to:@"Include/CalcConfig.h"];
    [self write:@"#import <Foundation/Foundation.h>\n" to:@"Calc-Prefix.pch"];
    NSString *folder = UDRealPath(_folder);
    NSURL *projectURL = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"Calc.xcodeproj"]];
    UDXcodeGroups *groups = [UDPlugin(UDXcodeGroups) groupsOfProjectAtURL:projectURL];
    NSString *calc = [folder stringByAppendingPathComponent:@"Sources/Calc.m"];
    NSString *main = [folder stringByAppendingPathComponent:@"App/main.m"];
    NSString *view = [folder stringByAppendingPathComponent:@"App/Views/View.m"];
    XCTAssertEqualObjects(groups.sourcesOfTargets, (@{ @"Calc": @{ calc: @"-DONLY_CALC", main: @"", view: @"" } }),
                          @"its Sources phase's, and the folder it keeps in step with the disk");
    XCTAssertEqualObjects(groups.headers, @[ [folder stringByAppendingPathComponent:@"Sources/Calc.h"] ]);
    XCTAssertEqualObjects(groups.headerFolders, @[ [folder stringByAppendingPathComponent:@"Sources"] ]);

    NSString *sdk = [folder stringByAppendingPathComponent:@"SDKs/MacOSX.sdk"];
    NSString *vendor = [folder stringByAppendingPathComponent:@"Vendor/include"];
    NSDictionary *settings = @{ @"TARGET_NAME": @"Calc", @"SRCROOT": folder, @"SDKROOT": sdk,
                                @"PLATFORM_NAME": @"macosx", @"MACOSX_DEPLOYMENT_TARGET": @"13.0",
                                @"GCC_C_LANGUAGE_STANDARD": @"gnu11", @"CLANG_ENABLE_OBJC_ARC": @"YES",
                                @"GCC_PREPROCESSOR_DEFINITIONS": @"DEBUG=1 \"NAME=a b\" $(inherited)",
                                @"HEADER_SEARCH_PATHS": [@"Include " stringByAppendingString:[vendor stringByAppendingString:@"/**"]],
                                @"GCC_PREFIX_HEADER": @"Calc-Prefix.pch", @"OTHER_CFLAGS": @"-Wall" };
    NSDictionary *commands = [UDPlugin(UDXcodeBuildSystem) compileCommandsOfSources:groups.sourcesOfTargets
                                                                            targets:@[ settings, @{ @"TARGET_NAME": @"Other" } ]
                                                                      headerFolders:groups.headerFolders
                                                                          baseFlags:@[ @"-base" ]
                                                                             folder:folder];
    NSString *link = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    if ([[NSFileManager defaultManager] createSymbolicLinkAtPath:link withDestinationPath:folder error:NULL]) {
        NSMutableDictionary *linked = [settings mutableCopy];
        linked[@"SRCROOT"] = link;
        linked[@"GCC_PREFIX_HEADER"] = [link stringByAppendingPathComponent:@"Calc-Prefix.pch"];
        NSString *linkedCalc = [link stringByAppendingPathComponent:@"Sources/Calc.m"];
        NSDictionary *throughLink = [UDPlugin(UDXcodeBuildSystem) compileCommandsOfSources:@{ @"Calc": @{ linkedCalc: @"-DONLY_CALC" } }
                                                                                   targets:@[ linked ]
                                                                             headerFolders:@[ [link stringByAppendingPathComponent:@"Sources"] ]
                                                                                 baseFlags:@[ @"-base" ]
                                                                                    folder:link];
        XCTAssertEqualObjects(throughLink[calc], commands[calc], @"a project reached by a link: its files' real paths, as the editor's");
        [[NSFileManager defaultManager] removeItemAtPath:link error:NULL];
    }
    XCTAssertEqual(commands.count, 3u);
    XCTAssertEqualObjects(commands[calc][@"workingDirectory"], folder);
    NSArray *expected = @[ @"clang", @"-base", @"-isysroot", sdk, @"-mmacosx-version-min=13.0", @"-std=gnu11",
                           @"-fobjc-arc", @"-DDEBUG=1", @"-DNAME=a b",
                           [@"-I" stringByAppendingString:[folder stringByAppendingPathComponent:@"Include"]], [@"-I" stringByAppendingString:vendor],
                           @"-include", [folder stringByAppendingPathComponent:@"Calc-Prefix.pch"], @"-Wall",
                           @"-iquote", [folder stringByAppendingPathComponent:@"Sources"], @"-DONLY_CALC", @"-c", calc ];
    XCTAssertEqualObjects(commands[calc][@"compilationCommand"], expected);
    XCTAssertEqualObjects([commands[main][@"compilationCommand"] lastObject], main);
    XCTAssertFalse([commands[main][@"compilationCommand"] containsObject:@"-DONLY_CALC"], @"a file's own flags its own");

#if !(defined(GNUSTEP) && defined(_WIN32))
    UDProject *project = self.project;
    XCTAssertEqualObjects(project.buildSystem.name, @"Xcode");
    NSDictionary *options = [project initializationOptionsForLanguageServer:@[ @"clangd" ]];
    NSString *source = UDRealPath([project.folderURL.path stringByAppendingPathComponent:@"Sources/Calc.m"]);
    NSArray *command = options[@"compilationDatabaseChanges"][source][@"compilationCommand"];
    XCTAssertTrue([command containsObject:@"-DCALC_DEBUG=1"], @"the target's Debug settings, as the tool reads them: %@", options);
    XCTAssertTrue([command containsObject:@"-fobjc-arc"]);
    XCTAssertTrue([command containsObject:@"-DONLY_CALC"]);
    NSArray *header = options[@"compilationDatabaseChanges"][UDRealPath([project.folderURL.path stringByAppendingPathComponent:@"Sources/Calc.h"])][@"compilationCommand"];
    XCTAssertTrue([header containsObject:@"-DCALC_DEBUG=1"], @"a header: as its target compiles its files %@", header);
    NSUInteger language = [header indexOfObject:@"-x"];
    XCTAssertTrue(language != NSNotFound && [header[language + 1] isEqualToString:@"objective-c-header"],
                  @"Objective-C, not clangd's Objective-C++ for a header it has no command for: %@", header);
    XCTAssertNotNil(options[@"compilationDatabaseChanges"][UDRealPath([project.folderURL.path stringByAppendingPathComponent:@"Include/CalcConfig.h"])],
                    @"a header in the folder the project does not name");
    NSArray *fallback = options[@"fallbackFlags"];
    XCTAssertTrue([fallback containsObject:@"-DCALC_DEBUG=1"], @"a header's, and a file's no target compiles: the target's %@", fallback);
    NSUInteger quote = [fallback indexOfObject:@"-iquote"];
    XCTAssertTrue(quote != NSNotFound && [fallback[quote + 1] hasSuffix:@"/Sources"], @"the project's headers found by name");
    XCTAssertFalse([fallback containsObject:@"-DONLY_CALC"]);

    // another build system's scheme chosen (a web application beside it): clangd still told as Xcode builds
    [UDBuildSystem registerClass:[UDToolBuildSystem class]];
    [self write:@"" to:@"Toolfile"];
    UDProject *beside = [[UDProject alloc] initWithFolderURL:project.folderURL];
    for (UDScheme *scheme in beside.schemes) {
        if ([scheme.buildSystem isKindOfClass:[UDToolBuildSystem class]]) beside.preferredSchemeIdentifier = scheme.identifier;
    }
    XCTAssertTrue([beside.buildSystem isKindOfClass:[UDToolBuildSystem class]]);
    NSDictionary *besideOptions = [beside initializationOptionsForLanguageServer:@[ @"clangd" ]];
    XCTAssertTrue([besideOptions[@"compilationDatabaseChanges"][source][@"compilationCommand"] containsObject:@"-DONLY_CALC"], @"%@", besideOptions);
    XCTAssertTrue([besideOptions[@"fallbackFlags"] containsObject:@"-DCALC_DEBUG=1"], @"%@", besideOptions[@"fallbackFlags"]);
    [[NSFileManager defaultManager] removeItemAtPath:[_folder stringByAppendingPathComponent:@"Toolfile"] error:NULL];
#endif
}

/// The names of @a element's children, as the groups give them.
- (NSArray<NSString *> *)namesIn:(UDXcodeGroups *)groups of:(id)element {
    NSMutableArray *names = [NSMutableArray array];
    for (id child in [groups childrenOfElement:element]) [names addObject:[groups nameOfElement:child]];
    return names;
}

- (nullable id)childNamed:(NSString *)name in:(UDXcodeGroups *)groups of:(id)element {
    for (id child in [groups childrenOfElement:element]) {
        if ([[groups nameOfElement:child] isEqualToString:name]) return child;
    }
    return nil;
}

/// An .xcodeproj's groups, read with XCode.framework: each kind's children,
/// and the file each stands for; reading it changes nothing of the process.
- (void)testAnXcodeProjectsGroupsAreRead {
    [self writeXcodeProjectOfGroups:@[]];
#ifdef _WIN32
    _putenv_s("SRCROOT", "unchanged");
#else
    setenv("SRCROOT", "unchanged", 1);
#endif
    NSURL *projectURL = [UDPlugin(UDXcodeBuildSystem) projectURLOfProject:self.project];
    XCTAssertEqualObjects(projectURL.lastPathComponent, @"Calc.xcodeproj");
    UDXcodeGroups *groups = [UDPlugin(UDXcodeGroups) groupsOfProjectAtURL:projectURL];
    XCTAssertNotNil(groups);
    XCTAssertEqualObjects(groups.name, @"Calc");
    XCTAssertEqualObjects(@(getenv("SRCROOT")), @"unchanged", @"read without a build's environment");
    id main = groups.mainGroup;
    XCTAssertEqualObjects([groups nameOfElement:main], @"Calc");
    XCTAssertEqualObjects([groups pathOfElement:main], _folder);
    XCTAssertEqualObjects([self namesIn:groups of:main], (@[ @"Sources", @"Resources", @"README.md", @"App", @"Docs", @"Products" ]));

    id sources = [self childNamed:@"Sources" in:groups of:main];
    XCTAssertTrue([groups isGroup:sources]);
    XCTAssertEqualObjects([self namesIn:groups of:sources], (@[ @"Calc.h", @"Calc.m" ]));
    id calc = [self childNamed:@"Calc.m" in:groups of:sources];
    XCTAssertFalse([groups isGroup:calc]);
    XCTAssertEqualObjects([groups pathOfElement:calc], [_folder stringByAppendingPathComponent:@"Sources/Calc.m"]);
    XCTAssertEqual([groups parentOfElement:calc], sources);
    XCTAssertNil([groups parentOfElement:main]);

    id strings = [self childNamed:@"Localizable.strings" in:groups of:[self childNamed:@"Resources" in:groups of:main]];
    XCTAssertTrue([groups isGroup:strings], @"its languages under it");
    XCTAssertEqualObjects([self namesIn:groups of:strings], (@[ @"en", @"de" ]));
    XCTAssertEqualObjects([groups pathOfElement:[self childNamed:@"de" in:groups of:strings]],
                          [_folder stringByAppendingPathComponent:@"Res/de.lproj/Localizable.strings"], @"in its group's folder");

    XCTAssertEqualObjects([groups pathOfElement:[self childNamed:@"README.md" in:groups of:main]],
                          [_folder stringByAppendingPathComponent:@"README.md"]);

    id app = [self childNamed:@"App" in:groups of:main];
    XCTAssertTrue([groups isGroup:app]);
    XCTAssertEqualObjects([self namesIn:groups of:app], (@[ @"main.m", @"Views" ]), @"the folder's files, hidden ones not");
    id views = [self childNamed:@"Views" in:groups of:app];
    XCTAssertTrue([groups isGroup:views]);
    id view = [self childNamed:@"View.m" in:groups of:views];
    XCTAssertEqualObjects([groups pathOfElement:view], [_folder stringByAppendingPathComponent:@"App/Views/View.m"]);
    XCTAssertEqual([groups parentOfElement:view], views);

    id docs = [self childNamed:@"Docs" in:groups of:main];
    XCTAssertTrue([groups isGroup:docs], @"a folder reference: the folder's files under it");
    XCTAssertEqualObjects([self namesIn:groups of:docs], (@[ @"Guide.md" ]));

    id product = [self childNamed:@"Calc.app" in:groups of:[self childNamed:@"Products" in:groups of:main]];
    XCTAssertNotNil(product);
    XCTAssertNil([groups pathOfElement:product], @"the build's, not the folder's");

    groups = [UDPlugin(UDXcodeGroups) groupsOfProjectAtURL:projectURL];
    id found = [groups elementOfPath:[_folder stringByAppendingPathComponent:@"App/Views/View.m"]];
    XCTAssertEqualObjects([groups nameOfElement:found], @"View.m", @"found in a folder of the disk, read afresh");
    XCTAssertEqualObjects([groups nameOfElement:[groups parentOfElement:found]], @"Views");
    found = [groups elementOfPath:[_folder stringByAppendingPathComponent:@"Res/de.lproj/Localizable.strings"]];
    XCTAssertEqualObjects([groups nameOfElement:found], @"de");
    XCTAssertEqualObjects([groups nameOfElement:[groups elementOfPath:[_folder stringByAppendingPathComponent:@"Docs/Guide.md"]]], @"Guide.md");
    XCTAssertNil([groups elementOfPath:[_folder stringByAppendingPathComponent:@"Calc.xcodeproj/project.pbxproj"]], @"not in the groups");
}

/// The tree view of @a title in @a controller's window (its navigator's
/// tab need not be in front).
- (nullable UDTreeViewController *)treeTitled:(NSString *)title inWindowOf:(UDDocumentWindowController *)controller {
    NSMutableArray<NSView *> *views = [NSMutableArray arrayWithObject:controller.window.contentView];
    while (views.count) {
        NSView *view = views.lastObject;
        [views removeLastObject];
        if ([view isKindOfClass:[NSOutlineView class]]) {
            id source = [(NSOutlineView *)view dataSource];
            if ([source isKindOfClass:[UDTreeViewController class]] && [[source title] isEqualToString:title]) return source;
        }
        [views addObjectsFromArray:view.subviews];
        if ([view isKindOfClass:[NSTabView class]]) {
            for (NSTabViewItem *item in [(NSTabView *)view tabViewItems]) {
                if (item.view) [views addObject:item.view];
            }
        }
    }
    return nil;
}

- (NSInteger)rowLabeled:(NSString *)label in:(UDTreeViewController *)tree {
    NSOutlineView *outline = tree.outlineView;
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        id value = [tree outlineView:outline objectValueForTableColumn:outline.tableColumns[0] byItem:[outline itemAtRow:row]];
        if ([[value description] isEqualToString:label]) return row;
    }
    return -1;
}

/// A window on a folder with an .xcodeproj has its groups as its project
/// navigator, in place of the files, as Xcode has: the project at the top,
/// its groups under it, a file chosen opened in a tab, a folder reference
/// opened in the tree; a file revealed, the selection the Integrate menu's;
/// read again when the project file changes. Without one, the files.
- (void)testAnXcodeProjectsGroupsAreTheProjectNavigator {
    AppDelegate *delegate = [[AppDelegate alloc] init];
    UDWorkspace *workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    UDDocumentWindowController *controller = workspace.windowControllers.firstObject;
    XCTAssertNil([self treeTitled:@"Xcode Groups" inWindowOf:controller], @"no .xcodeproj");
    XCTAssertNotNil(controller.fileNavigator, @"the files");
    [controller close];
    [workspace close];

    [self writeXcodeProjectOfGroups:@[]];
    workspace = [delegate openFolderAtURL:[NSURL fileURLWithPath:_folder]];
    controller = workspace.windowControllers.firstObject;
    UDTreeViewController *tree = [self treeTitled:@"Xcode Groups" inWindowOf:controller];
    XCTAssertNotNil(tree);
    XCTAssertTrue([tree.dataProvider isKindOfClass:UDPluginClass(@"UDXcodeGroupsNavigator")]);
    XCTAssertNil(controller.fileNavigator, @"in place of the files");
    [NSApp sendAction:NSSelectorFromString(@"showFilesNavigator:") to:controller from:nil];
    XCTAssertNotNil(tree.view.window, @"in the first tab");

    XCTAssertEqual([self rowLabeled:@"Calc" in:tree], 0, @"the project at the top");
    XCTAssertEqual([self rowLabeled:@"Sources" in:tree], 1, @"its groups shown under it");
    XCTAssertEqual([self rowLabeled:@"Products" in:tree], 6);
    XCTAssertEqual([self rowLabeled:@"Calc.m" in:tree], -1, @"a group's files once it is opened");
    [tree.outlineView expandItem:[tree.outlineView itemAtRow:1]];
    NSInteger row = [self rowLabeled:@"Calc.m" in:tree];
    XCTAssertEqual(row, 3);
    [tree.outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [tree chooseSelectedElement:nil];
    XCTAssertEqualObjects(((id<UDWorkbench>)controller).selectedDocument.fileURL.path, [_folder stringByAppendingPathComponent:@"Sources/Calc.m"]);

    NSUInteger windows = NSApp.windows.count;
    row = [self rowLabeled:@"Docs" in:tree];
    [tree.outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    [tree chooseSelectedElement:nil];
    XCTAssertTrue([tree.outlineView isItemExpanded:[tree.outlineView itemAtRow:row]], @"a folder reference opened in the tree");
    XCTAssertEqual(NSApp.windows.count, windows, @"not as a project of its own");
    XCTAssertEqual([self rowLabeled:@"Guide.md" in:tree], row + 1);

    NSString *view = [_folder stringByAppendingPathComponent:@"App/Views/View.m"];
    UDSourceControlNavigatorViewController *changes = nil;
    [(id<UDSourceControlNavigatorDelegate>)controller sourceControlNavigator:changes revealInProjectNavigator:view];
    XCTAssertEqual(tree.outlineView.selectedRow, [self rowLabeled:@"View.m" in:tree], @"revealed: what it is in opened");
    XCTAssertNotEqual(tree.outlineView.selectedRow, -1);
    [controller.window makeFirstResponder:tree.outlineView];
    id<UDSourceControl> sourceControl = nil;
    XCTAssertEqualObjects([(id<UDSourceControlHost>)controller selectedPathsForSourceControl:sourceControl], @[ view ],
                          @"the Integrate menu's Selected Files");

    UDXcodeGroupsNavigator *navigator = (UDXcodeGroupsNavigator *)tree.dataProvider;
    XCTAssertFalse([navigator reloadIfChanged], @"unchanged");
    NSImage *icon = [navigator treeView:tree itemForElement:navigator.groups.mainGroup].image;
    XCTAssertNotNil(icon);
    XCTAssertEqual([navigator treeView:tree itemForElement:navigator.groups.mainGroup].image, icon,
                   @"its icon kept, not made again at each refresh");
    [self write:@"\n" to:@"Docs/More.md"];
    [navigator filesDidChange];
    XCTAssertNotEqual([self rowLabeled:@"More.md" in:tree], -1, @"a folder of the disk listed again as files change");
    [self writeXcodeProjectOfGroups:@[ @"Notes.txt" ]];
    NSString *file = [_folder stringByAppendingPathComponent:@"Calc.xcodeproj/project.pbxproj"];
    [[NSFileManager defaultManager] setAttributes:@{ NSFileModificationDate: [NSDate dateWithTimeIntervalSinceNow:60] }
                                     ofItemAtPath:file error:NULL];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSWindowDidBecomeKeyNotification object:controller.window];
    XCTAssertNotEqual([self rowLabeled:@"Notes.txt" in:tree], -1, @"read again as the window becomes key");
    XCTAssertFalse([navigator reloadIfChanged], @"already read");
    XCTAssertNotEqual([self rowLabeled:@"Calc.m" in:tree], -1, @"what was open kept open");
    [controller close];
    [workspace close];
}

/// On GNUstep, an Xcode project with buildtool: no scheme, its test targets
/// (one run inside the application, TEST_HOST), xctest asked for Apple's
/// output; its tests run from the window. Not on Windows, where buildtool
/// can't build.
- (void)testAnXcodeProjectBuildsWithBuildtool {
#if defined(GNUSTEP) && defined(_WIN32)
    [self writeXcodeProjectOfAppAndTests];
    XCTAssertNotEqualObjects(self.project.buildSystem.name, @"Xcode");
#elif defined(GNUSTEP)
    UDProject *project = self.project;
    if (![project pathOfToolOnBuildPath:@"buildtool"]) {
        XCTFail(@"no buildtool on the build's PATH: the stack has libs-xcode's");
        return;
    }
    [self writeXcodeProjectOfAppAndTests];
    project = self.project;
    UDXcodeBuildSystem *xcode = (UDXcodeBuildSystem *)project.buildSystem;
    XCTAssertEqualObjects(xcode.name, @"Xcode");
    XCTAssertEqualObjects(xcode.tool, @"buildtool");
    XCTAssertEqualObjects(xcode.scheme, @"CalcApp", @"its shared scheme");
    XCTAssertEqualObjects(project.testCommand, @"buildtool -configuration Debug -scheme CalcApp test", @"the scheme's test targets");
    XCTAssertEqualObjects([xcode.testTargets valueForKey:@"name"], (@[ @"CalcTests", @"AppTests" ]));
    XCTAssertTrue([xcode.testTargets.lastObject[@"testHost"] hasSuffix:@"/CalcApp.app/CalcApp"], @"%@", xcode.testTargets);
    XCTAssertEqualObjects(project.buildEnvironment[@"XCTEST_FLAGS"], @"-output-format apple", @"the output the catalog reads");
    [self checkTestsOfXcodeProjectInFolder:_folder];
#endif
}


/// A folder with an Xcode project and a Makefile: its XCTests are run by
/// xcodebuild, one alone, whichever scheme is chosen (VS Code's test
/// controllers, there whatever is launched); the Makefile's runner, which
/// only lists them, does not take them.
- (void)testAnXcodeProjectsTestsRunWhicheverSchemeIsChosen {
#if !(defined(GNUSTEP) && defined(_WIN32))
    [self writeXcodeProjectOfAppAndTests];
    [self write:@"all:\n\ttrue\ncheck:\n\ttrue\n" to:@"Makefile"];
    UDProject *project = self.project;
    UDScheme *other = nil;
    for (UDScheme *scheme in project.schemes) {
        if (![scheme.buildSystem isKindOfClass:UDPlugin(UDXcodeBuildSystem)]) other = scheme;
    }
    XCTAssertNotNil(other, @"the Makefile's scheme: %@", [project.schemes valueForKey:@"identifier"]);
    project.preferredSchemeIdentifier = other.identifier;
    XCTAssertFalse([project.buildSystem isKindOfClass:UDPlugin(UDXcodeBuildSystem)]);
    UDTestCatalog *catalog = project.testCatalog;
    UDTest *test = catalog.allTests.firstObject;
    XCTAssertNotNil(test);
    XCTAssertEqualObjects(NSStringFromClass([[catalog runnerOfSuite:test.suite] class]), @"UDXcodeTestRunner");
    NSString *command = [catalog commandRunningTests:@[ test ]];
    XCTAssertTrue([command containsString:@" -scheme CalcApp "] && [command containsString:@" -only-testing:"], @"%@", command);
#endif
}

// ---------------------------------------------------------------------------
// MARK: - Edit Scheme
// ---------------------------------------------------------------------------

/// An Xcode scheme's Run options are its .xcscheme's launch action's, as
/// Xcode's scheme editor shows and writes them: one turned off kept, the
/// rest of the file as it was, and what runs takes them at once.
- (void)testAnXcodeSchemesRunOptionsAreItsFiles {
#if !(defined(GNUSTEP) && defined(_WIN32))
    [self writeXcodeProjectOfAppAndTests];
    UDScheme *scheme = self.project.scheme;
    UDSchemeRunOptions *options = [scheme runOptions];
    XCTAssertTrue(options.keepsDisabledOptions, @"Xcode's checkboxes");
    XCTAssertEqualObjects(options.executable, @"CalcApp.app", @"Info's Executable: the runnable's product");
    XCTAssertFalse(options.executableEditable);
    XCTAssertTrue(options.takesArguments);
    XCTAssertNil(options.preActions, @"its file's are not run here, so not shown");
    XCTAssertEqualObjects(options.arguments, (@[ [UDSchemeOption argument:@"--mode \"two words\"" enabled:YES],
                                                 [UDSchemeOption argument:@"--off" enabled:NO] ]));
    XCTAssertEqualObjects(options.environment, (@[ [UDSchemeOption variable:@"CALC_HOME" value:@"$(PROJECT_DIR)/App" enabled:YES] ]),
                          @"as written, the folder not put in");

    options.arguments[0].value = @"-Port 8082";
    [options.environment addObject:[UDSchemeOption variable:@"CALC_DEBUG" value:@"1" enabled:NO]];
    NSError *error = nil;
    NSString *path = [_folder stringByAppendingPathComponent:@"Calc.xcodeproj/xcshareddata/xcschemes/CalcApp.xcscheme"];
    NSString *original = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([scheme saveRunOptions:options error:&error], @"%@", error);
    NSString *saved = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    NSUInteger listsStart = [original rangeOfString:@"<CommandLineArguments"].location;
    NSUInteger listsEnd = NSMaxRange([original rangeOfString:@"</EnvironmentVariables>"]);
    XCTAssertTrue([saved hasPrefix:[original substringToIndex:listsStart]], @"the file before the lists as it was:\n%@", saved);
    XCTAssertTrue([saved hasSuffix:[original substringFromIndex:listsEnd]], @"and after them:\n%@", saved);
    NSUInteger line = [original lineRangeForRange:NSMakeRange(listsStart, 0)].location;
    NSString *indent = [original substringWithRange:NSMakeRange(line, listsStart - line)];
    NSUInteger launchAt = [original rangeOfString:@"<LaunchAction"].location;
    NSUInteger launchLine = [original lineRangeForRange:NSMakeRange(launchAt, 0)].location;
    NSString *step = [indent substringFromIndex:launchAt - launchLine];
    NSString *argumentLine = [NSString stringWithFormat:@"\n%@%@<CommandLineArgument argument=\"-Port 8082\"", indent, step];
    NSString *variableLine = [NSString stringWithFormat:@"\n%@%@<EnvironmentVariable key=\"CALC_DEBUG\"", indent, step];
    XCTAssertTrue([saved containsString:argumentLine], @"each on a line of its own, indented as its siblings:\n%@", saved);
    XCTAssertTrue([saved containsString:variableLine], @"%@", saved);
    XCScheme *read = [UDPlugin(XCScheme) schemeWithContentsOfFile:path];
    XCTAssertEqualObjects(read.launchArguments, @[ @"-Port 8082" ], @"the enabled ones, as libs-xcode reads them");
    XCTAssertEqualObjects(read.launchEnvironment, @{ @"CALC_HOME": @"$(PROJECT_DIR)/App" });
    XCTAssertEqualObjects(read.runnable.blueprintName, @"CalcApp", @"the rest of the file kept");
    XCTAssertEqualObjects(read.testTargetNames, (@[ @"CalcTests", @"AppTests" ]));

    UDProject *project = self.project;
    XCTAssertEqualObjects([project.scheme runOptions].arguments, options.arguments, @"the one turned off kept");
    XCTAssertEqualObjects([project.scheme runOptions].environment, options.environment);
    XCTAssertEqualObjects(project.runArguments, (@[ @"-Port", @"8082" ]), @"what runs takes them");
    XCTAssertNil(project.settings[UDProjectSchemesKey], @"nothing in the folder's settings");

    [options.arguments removeAllObjects];
    [options.environment removeAllObjects];
    XCTAssertTrue([project.scheme saveRunOptions:options error:&error], @"%@", error);
    read = [UDPlugin(XCScheme) schemeWithContentsOfFile:path];
    XCTAssertEqualObjects(read.launchArguments, @[]);
    NSRegularExpression *lists = [NSRegularExpression regularExpressionWithPattern:
        @"^[ \\t]*<(CommandLineArguments|EnvironmentVariables)>[\\s\\S]*?</\\1>[ \\t]*\\n" options:NSRegularExpressionAnchorsMatchLines error:NULL];
    NSString *without = [lists stringByReplacingMatchesInString:original options:0 range:NSMakeRange(0, original.length) withTemplate:@""];
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL], without,
                          @"none: no list, as Xcode writes it, and their lines gone; the rest as it was");
#endif
}

/// A scheme whose build system keeps no file of its own has a section of
/// the folder's settings, in effect over the folder's own when it is the
/// scheme chosen, and only then.
- (void)testASchemesOwnRunOptionsAreInEffectWhenItIsChosen {
    [UDBuildSystem registerClass:[UDToolBuildSystem class]];
    [self writeCProjectWith:@"int main(void) { return 0; }\n"];
    [self write:@"" to:@"Toolfile"];
    UDProject *project = self.project;
    UDScheme *tool = nil, *other = nil;
    for (UDScheme *scheme in project.schemes) {
        if ([scheme.buildSystem isKindOfClass:[UDToolBuildSystem class]]) tool = scheme;
        else other = scheme;
    }
    XCTAssertNotNil(tool);
    XCTAssertNotNil(other);
    project.preferredSchemeIdentifier = tool.identifier;
    UDSchemeRunOptions *options = [tool runOptions];
    XCTAssertFalse(options.keepsDisabledOptions, @"only those on are written");
    XCTAssertEqual(options.arguments.count, 0u);
    XCTAssertNil(options.executable);
    XCTAssertEqualObjects(options.executablePlaceholder, @"hello", @"the folder's program");
    options.executable = @"hello";

    [options.arguments addObject:[UDSchemeOption argument:@"-Port 8082" enabled:YES]];
    [options.environment addObject:[UDSchemeOption variable:@"PORT" value:@"8082" enabled:YES]];
    NSError *error = nil;
    XCTAssertTrue([tool saveRunOptions:options error:&error], @"%@", error);
    XCTAssertEqualObjects(project.settings[UDProjectSchemesKey][tool.identifier][@"run"][@"arguments"], (@[ @"-Port", @"8082" ]));
    XCTAssertNil(project.settings[UDProjectSchemesKey][tool.identifier][@"run"][@"program"], @"what runs anyway is not repeated");
    NSString *settingsPath = [_folder stringByAppendingPathComponent:@".udcode/settings.json"];
    NSString *text = [NSString stringWithContentsOfFile:settingsPath encoding:NSUTF8StringEncoding error:NULL];
    NSString *mine = [@"{\n  // mine\n  \"zeta\": \"a/b\",\n" stringByAppendingString:[text substringFromIndex:2]];
    [mine writeToFile:settingsPath atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    [project reloadSettings];
    options.environment[0].value = @"8083";
    XCTAssertTrue([tool saveRunOptions:options error:&error], @"%@", error);
    NSString *edited = [NSString stringWithContentsOfFile:settingsPath encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([edited hasPrefix:@"{\n  // mine\n  \"zeta\": \"a/b\",\n"], @"the rest of the file as it was:\n%@", edited);
    XCTAssertEqualObjects(project.runEnvironment[@"PORT"], @"8083");
    options.environment[0].value = @"8082";
    XCTAssertTrue([tool saveRunOptions:options error:&error], @"%@", error);
    XCTAssertEqualObjects(project.runArguments, (@[ @"-Port", @"8082" ]), @"over the folder's own");
    XCTAssertEqualObjects(project.runEnvironment[@"PORT"], @"8082");
    XCTAssertEqualObjects(project.runProgram, [_folder stringByAppendingPathComponent:@"hello"].stringByStandardizingPath,
                          @"the folder's program kept");
    XCTAssertEqualObjects([[tool runOptions].arguments valueForKey:@"value"], (@[ @"-Port", @"8082" ]), @"read back, a word each");

    project.preferredSchemeIdentifier = other.identifier;
    XCTAssertEqualObjects(project.runArguments, (@[ @"one", @"two words" ]), @"another scheme: the folder's own");
    XCTAssertNil(project.runEnvironment[@"PORT"]);

    [options.arguments removeAllObjects];
    [options.environment removeAllObjects];
    XCTAssertTrue([tool saveRunOptions:options error:&error], @"%@", error);
    XCTAssertNil(project.settings[UDProjectSchemesKey], @"nothing said: no section");
    [[NSFileManager defaultManager] removeItemAtPath:[_folder stringByAppendingPathComponent:@"Toolfile"] error:NULL];
}

/// Product › Scheme › Edit Scheme…: the chosen scheme's sheet, its XIB's views
/// connected; an argument and a variable added; Close saves them.
- (void)testEditSchemeEditsTheChosenScheme {
    [self writeCProjectWith:@"int main(void) { return 0; }\n"];
    UDWorkspace *workspace = nil;
    UDDocumentWindowController *controller = [self openProject:&workspace];
    NSMenuItem *edit = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(editScheme:) keyEquivalent:@""];
    XCTAssertTrue([controller validateMenuItem:edit]);
    NSMenuItem *last = controller.schemePopUp.lastItem;
    XCTAssertEqualObjects(last.title, @"Edit Scheme…");
    XCTAssertEqualObjects(NSStringFromSelector(last.action), @"editScheme:", @"the pop-up's, from the XIB's menu");

    [controller editScheme:nil];
    UDSchemeEditorController *sheet = controller.schemeEditor;
    XCTAssertNotNil(sheet);
    XCTAssertFalse([controller validateMenuItem:edit], @"not while it shows");
    XCTAssertEqualObjects(sheet.titleField.stringValue, ([NSString stringWithFormat:@"Run “%@”", controller.project.scheme.name]));
    XCTAssertNotNil(sheet.argumentsTable.dataSource);
    XCTAssertNotNil(sheet.environmentTable.dataSource);
    XCTAssertNotNil(sheet.removeArgumentButton);
    XCTAssertNotNil(sheet.removeVariableButton);
    XCTAssertNotNil([sheet.environmentTable tableColumnWithIdentifier:@"name"]);
    XCTAssertNil([sheet.argumentsTable tableColumnWithIdentifier:@"enabled"], @"only those on are kept here: no checkbox");
    XCTAssertEqual(sheet.actionsTable.numberOfRows, 1, @"Run alone: no pre-actions here");
    XCTAssertEqualObjects([sheet.runTabs.tabViewItems valueForKey:@"identifier"], (@[ @"info", @"arguments" ]));
    XCTAssertEqualObjects(sheet.executableTitleField.stringValue, @"Executable:");
    XCTAssertEqualObjects(sheet.executableField.stringValue, @"", @"the scheme names none of its own");
    XCTAssertEqualObjects([sheet.executableField.cell placeholderString], @"hello", @"what runs otherwise: the folder's");
    XCTAssertTrue(sheet.executableField.isEditable);
    XCTAssertFalse(sheet.addPreActionButton.isEnabled);
    XCTAssertEqual(sheet.argumentsTable.numberOfRows, 0, @"the scheme says none of its own");

    [sheet addArgument:nil];
    [sheet addVariable:nil];
    [sheet.window makeFirstResponder:nil];
    XCTAssertEqual(sheet.argumentsTable.numberOfRows, 1);
    XCTAssertTrue(sheet.removeArgumentButton.isEnabled, @"the one added, selected");
    [sheet tableView:sheet.argumentsTable setObjectValue:@"-Port 8082"
      forTableColumn:[sheet.argumentsTable tableColumnWithIdentifier:@"value"] row:0];
    [sheet tableView:sheet.environmentTable setObjectValue:@"PORT"
      forTableColumn:[sheet.environmentTable tableColumnWithIdentifier:@"name"] row:0];
    [sheet tableView:sheet.environmentTable setObjectValue:@"8082"
      forTableColumn:[sheet.environmentTable tableColumnWithIdentifier:@"value"] row:0];
    [sheet addArgument:nil];
    [sheet.window makeFirstResponder:nil];
    [sheet close:nil];
    UDRunUntil(controller.schemeEditor == nil, 10);
    XCTAssertNil(controller.schemeEditor);
    XCTAssertEqual(sheet.returnCode, NSModalResponseOK);
    XCTAssertEqualObjects(controller.project.runArguments, (@[ @"-Port", @"8082" ]), @"the one left empty dropped");
    XCTAssertEqualObjects(controller.project.runEnvironment[@"PORT"], @"8082");
    XCTAssertTrue([controller validateMenuItem:edit]);
    [controller close];
    [workspace close];
}


/// A scheme as a page's: its URL for what runs, no arguments, one
/// pre-action that runs alongside; what is saved, kept.
- (void)testTheSchemeEditorShowsWhatTheSchemeTakes {
    [self writeCProjectWith:@"int main(void) { return 0; }\n"];
    UDPageLikeScheme *scheme = [[UDPageLikeScheme alloc] initWithName:@"Desk" buildSystem:self.project.buildSystem settings:@{}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 600) styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    UDSchemeEditorController *sheet = [[UDSchemeEditorController alloc] init];
    [sheet beginSheetForWindow:window scheme:scheme target:nil action:NULL];
    XCTAssertEqualObjects([sheet.runTabs.tabViewItems valueForKey:@"identifier"], @[ @"info" ], @"a page takes no arguments");
    XCTAssertEqualObjects(sheet.executableTitleField.stringValue, @"URL:");
    XCTAssertEqualObjects(sheet.executableField.stringValue, @"http://localhost:8080/desk/");
    XCTAssertEqual(sheet.actionsTable.numberOfRows, 2);
    XCTAssertEqualObjects([sheet tableView:sheet.actionsTable objectValueForTableColumn:sheet.actionsTable.tableColumns.firstObject row:1],
                          @"Pre-actions");
    [sheet.actionsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    XCTAssertEqualObjects(sheet.panes.selectedTabViewItem.identifier, @"pre");
    XCTAssertEqualObjects(sheet.preActionNoteField.stringValue, @"Runs while the page is open.");
    XCTAssertEqual(sheet.preActionsTable.numberOfRows, 1);
    XCTAssertFalse(sheet.addPreActionButton.isEnabled, @"one at most");
    NSTableColumn *script = [sheet.preActionsTable tableColumnWithIdentifier:@"script"];
    XCTAssertEqualObjects([sheet tableView:sheet.preActionsTable objectValueForTableColumn:script row:0], @"node serve.js 8080 http://127.0.0.1:8081");
    [sheet tableView:sheet.preActionsTable setObjectValue:@"node serve.js 8080 http://127.0.0.1:8082" forTableColumn:script row:0];
    sheet.executableField.stringValue = @"http://localhost:8080/desk/index.html";
    [sheet close:nil];
    UDRunUntil(window.attachedSheet == nil, 5);
    XCTAssertEqual(sheet.returnCode, NSModalResponseOK);
    XCTAssertEqualObjects(scheme.saved.executable, @"http://localhost:8080/desk/index.html");
    XCTAssertEqualObjects(scheme.saved.preActions, @[ [UDSchemeAction actionWithTitle:@"Serve" script:@"node serve.js 8080 http://127.0.0.1:8082"] ]);
    [window close];
}

@end
