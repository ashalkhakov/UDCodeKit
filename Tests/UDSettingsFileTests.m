//
//  UDSettingsFileTests.m
//
//  A settings.json: where the user's is, and its values (files.associations'
//  entries, any value at a path) set and taken away by editing its text,
//  its comments, layout and order kept.
//

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDSettingsFileTests : UDCodeTestCase
@end

@implementation UDSettingsFileTests

- (NSString *)set:(NSString *)identifier glob:(NSString *)glob in:(NSString *)text {
    return [UDSettingsFile text:text settingFileAssociation:identifier forGlob:glob];
}

- (void)testTheUsersIsInUDCodesUserFolder {
    NSString *path = [UDSettingsFile userSettings].URL.path;
    XCTAssertTrue([path hasSuffix:@"/UDCode/User/settings.json"], @"%@", path);
    NSURL *folder = [NSURL fileURLWithPath:@"/nowhere/project"];
    NSString *folders = [UDSettingsFile settingsOfFolderURL:folder].URL.path;
    XCTAssertTrue([folders hasSuffix:@"/nowhere/project/.vscode/settings.json"], @"%@", folders);
}

- (void)testANewFileHasTheSettingAlone {
    XCTAssertEqualObjects([self set:@"xml" glob:@"*.orm" in:@""],
                          @"{\n    \"files.associations\": {\n        \"*.orm\": \"xml\"\n    }\n}\n");
    XCTAssertEqualObjects([self set:@"xml" glob:@"*.orm" in:@"{}"],
                          @"{\n    \"files.associations\": {\n        \"*.orm\": \"xml\"\n    }\n}");
}

- (void)testAnEntryIsAddedAfterTheLastKeepingCommentsAndLayout {
    NSString *text = @"{\n\t// the editor\n\t\"editor.tabSize\": 4,\n\t\"files.associations\": {\n\t\t\"*.flow\": \"ormflow\" // ORM2's\n\t}\n}\n";
    XCTAssertEqualObjects([self set:@"property-list" glob:@"*-gnustep.plist" in:text],
                          @"{\n\t// the editor\n\t\"editor.tabSize\": 4,\n\t\"files.associations\": {\n"
                          @"\t\t\"*.flow\": \"ormflow\",\n\t\t\"*-gnustep.plist\": \"property-list\" // ORM2's\n\t}\n}\n");
    NSString *object = [self set:@"xml" glob:@"*.orm" in:@"{\n  \"editor.tabSize\": 2 // two\n}\n"];
    XCTAssertEqualObjects(object, @"{\n  \"editor.tabSize\": 2,\n  \"files.associations\": {\n      \"*.orm\": \"xml\"\n  } // two\n}\n");
}

- (void)testAnEntryThereIsGivenItsNewValue {
    NSString *text = @"{\n    \"files.associations\": { \"**/data/*.orm\": \"orm\", \"*.orm\": \"orm\" }\n}\n";
    XCTAssertEqualObjects([self set:@"xml" glob:@"*.orm" in:text],
                          @"{\n    \"files.associations\": { \"**/data/*.orm\": \"orm\", \"*.orm\": \"xml\" }\n}\n");
}

- (void)testATrailingCommaStays {
    NSString *text = @"{\n    \"files.associations\": {\n        \"*.flow\": \"ormflow\",\n    },\n}\n";
    NSString *edited = [self set:@"xml" glob:@"*.orm" in:text];
    XCTAssertEqualObjects(edited, @"{\n    \"files.associations\": {\n        \"*.flow\": \"ormflow\",\n        \"*.orm\": \"xml\",\n    },\n}\n");
    NSDictionary *settings = [UDTasks objectOfJSONC:[edited dataUsingEncoding:NSUTF8StringEncoding]];
    XCTAssertEqualObjects(settings[@"files.associations"], (@{ @"*.flow": @"ormflow", @"*.orm": @"xml" }));
}

- (void)testAValueThatIsNoObjectIsReplacedAndNoSettingsAreLeftAlone {
    XCTAssertEqualObjects([self set:@"xml" glob:@"*.orm" in:@"{\n    \"files.associations\": null\n}\n"],
                          @"{\n    \"files.associations\": {\n        \"*.orm\": \"xml\"\n    }\n}\n");
    XCTAssertNil([self set:@"xml" glob:@"*.orm" in:@"[1, 2]"]);
    XCTAssertNil([self set:@"xml" glob:@"*.orm" in:@"{ \"a\": "]);
}

- (void)testAFileIsWrittenAndReadBack {
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    UDSettingsFile *settings = [UDSettingsFile settingsOfFolderURL:[NSURL fileURLWithPath:folder]];
    XCTAssertEqualObjects(settings.fileAssociations, @{});
    NSError *error = nil;
    XCTAssertTrue([settings setFileAssociation:@"property-list" forGlob:@"*-gnustep.plist" error:&error], @"%@", error);
    XCTAssertTrue([settings setFileAssociation:@"xml" forGlob:@"**/data/*.orm" error:&error], @"%@", error);
    XCTAssertEqualObjects(settings.fileAssociations, (@{ @"*-gnustep.plist": @"property-list", @"**/data/*.orm": @"xml" }));
    [@"[" writeToURL:settings.URL atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertFalse([settings setFileAssociation:@"xml" forGlob:@"*.orm" error:&error]);
    XCTAssertNotNil(error);
    [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
}


/// A value deep in, its objects made as the file's own are indented; an
/// array's items a line each; the rest, its order and comments, as it was.
- (void)testAValueAtAPathIsSetWhereItGoes {
    NSString *text = @"{\n  // mine\n  \"cappuccino\": {\n    \"url\": \"http://localhost:8080/desk/\",\n    \"build\": \"make web\"\n  }\n}\n";
    NSArray *url = @[ @"cappuccino", @"url" ], *serve = @[ @"cappuccino", @"serve" ], *words = @[ @"node", @"serve.js", @"8080" ];
    NSDictionary *section = @{ @"run": @{ @"arguments": @[], @"port": @8082, @"on": @YES } };
    NSArray *scheme = @[ @"schemes", @"Cappuccino: Desk" ];
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:@"http://localhost:8090/desk/" atPath:url],
                          @"{\n  // mine\n  \"cappuccino\": {\n    \"url\": \"http://localhost:8090/desk/\",\n    \"build\": \"make web\"\n  }\n}\n",
                          @"a / as itself");
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:words atPath:serve],
                          @"{\n  // mine\n  \"cappuccino\": {\n    \"url\": \"http://localhost:8080/desk/\",\n    \"build\": \"make web\",\n"
                          @"    \"serve\": [\n        \"node\",\n        \"serve.js\",\n        \"8080\"\n    ]\n  }\n}\n");
    XCTAssertEqualObjects([UDSettingsFile text:@"{\n    \"a\": 1\n}\n" settingValue:section atPath:scheme],
                          @"{\n    \"a\": 1,\n    \"schemes\": {\n        \"Cappuccino: Desk\": {\n            \"run\": {\n"
                          @"                \"arguments\": [],\n                \"on\": true,\n                \"port\": 8082\n"
                          @"            }\n        }\n    }\n}\n", @"the objects it lacks, made; keys in order");
}

/// A value taken away takes its comma with it; the last one leaves "{}".
- (void)testAValueAtAPathIsTakenAway {
    NSString *text = @"{\n    \"a\": 1,\n    \"b\": { \"c\": 2 }, // b's\n    \"d\": 3\n}\n";
    NSArray *a = @[ @"a" ], *b = @[ @"b" ], *c = @[ @"b", @"c" ], *none = @[ @"x", @"y" ];
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:nil atPath:b], @"{\n    \"a\": 1, // b's\n    \"d\": 3\n}\n");
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:nil atPath:a], @"{\n    \"b\": { \"c\": 2 }, // b's\n    \"d\": 3\n}\n");
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:nil atPath:c], @"{\n    \"a\": 1,\n    \"b\": {}, // b's\n    \"d\": 3\n}\n");
    XCTAssertEqualObjects([UDSettingsFile text:text settingValue:nil atPath:none], text, @"nothing there: nothing to take");
}

/// Settings set as a whole: only the values that differ are edited.
- (void)testSettingsSetWholeEditOnlyWhatChanged {
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    UDSettingsFile *settings = [[UDSettingsFile alloc] initWithURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"settings.json"]]];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    [@"{\n  \"z\": [ 1, 2 ], // z\n  \"a\": \"x/y\"\n}\n" writeToURL:settings.URL atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSError *error = nil;
    NSDictionary *wanted = @{ @"z": @[ @1, @2 ], @"a": @"x/z", @"n": @"new" };
    XCTAssertTrue([settings setSettings:wanted error:&error], @"%@", error);
    XCTAssertEqualObjects([NSString stringWithContentsOfURL:settings.URL encoding:NSUTF8StringEncoding error:NULL],
                          @"{\n  \"z\": [ 1, 2 ], // z\n  \"a\": \"x/z\",\n  \"n\": \"new\"\n}\n");
    [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
}

@end
