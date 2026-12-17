//
//  UDSettingsFileTests.m
//
//  A VS Code settings.json: where the user's is, and files.associations'
//  entries set by editing its text, its comments and layout kept.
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

@end
