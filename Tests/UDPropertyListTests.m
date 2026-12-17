//
//  UDPropertyListTests.m
//
//  The property list editor's model: a list read from its text (old-style
//  and XML) with each item's place, changes made as small edits of the text
//  that keep the rest of it, the text document's undo, a binary list as a
//  custom document; and its editor's XIB, loaded and connected.
//

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>
#import "UDPlistItem.h"
#import "UDPlistItem+Reading.h"
#import "UDPlistItem+Editing.h"
#import "UDPlistTextDocument.h"
#import "UDPlistBinaryDocument.h"
#import "UDPlistEditorViewController.h"
#import "UDPlistKeyInfo.h"

/// The PropertyList extension's classes: its bundle (UDCode.app's) loaded, reached by name.
static Class UDPluginClass(NSString *name) {
    (void)[UDLanguageModeRegistry sharedRegistry];
    return NSClassFromString(name);
}
#define UDPlugin(name) ((id)UDPluginClass(@#name))

static NSString *const UDPermissions =
    @"// Who may see what\n"
    @"//\n"
    @"{\n"
    @"  Version = 1;\n"
    @"  Identities = ( sub, email );\n"
    @"\n"
    @"  // The service's roles\n"
    @"  Service = {\n"
    @"    manager = ( { claim = roles; value = manager; } );\n"
    @"    staff   = ( { relation = manager; }, { relation = fulfiller; } );\n"
    @"  };\n"
    @"  Count = <*I5>; Shown = <*BY>;\n"
    @"  Name = \"Order \\\"flow\\\"\";\n"
    @"  Empty = {};\n"
    @"}\n";

static NSString *const UDXMLList =
    @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
    @"<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
    @"<plist version=\"1.0\">\n"
    @"<dict>\n"
    @"\t<!-- the app -->\n"
    @"\t<key>CFBundleName</key>\n"
    @"\t<string>A &amp; B</string>\n"
    @"\t<key>Count</key>\n"
    @"\t<integer>5</integer>\n"
    @"\t<key>Flags</key>\n"
    @"\t<array>\n"
    @"\t\t<true/>\n"
    @"\t\t<real>1.5</real>\n"
    @"\t</array>\n"
    @"</dict>\n"
    @"</plist>\n";

@interface UDPropertyListTests : UDCodeTestCase
@end

@implementation UDPropertyListTests

- (UDPlistItem *)rootOf:(NSString *)text format:(UDPlistFormat)format problem:(NSString **)problem line:(NSInteger *)line {
    UDLanguageMode *mode = [[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:format == UDPlistFormatXML ? @"xml" : @"property-list"];
    UDSyntaxNode *tree = [mode syntaxTreeOfText:text];
    XCTAssertNotNil(tree, @"the grammar bundle did not load");
    return [UDPlugin(UDPlistItem) rootOfText:text tree:tree format:format problem:problem line:line];
}

- (UDPlistItem *)rootOf:(NSString *)text format:(UDPlistFormat)format {
    NSString *problem = nil;
    NSInteger line = 0;
    UDPlistItem *root = [self rootOf:text format:format problem:&problem line:&line];
    XCTAssertNotNil(root, @"line %ld: %@\n%@", (long)line, problem, text);
    return root;
}

static NSString *UDApply(NSString *text, NSArray<UDPlistTextChange *> *changes) {
    NSArray *ordered = [changes sortedArrayUsingComparator:^NSComparisonResult(UDPlistTextChange *a, UDPlistTextChange *b) {
        return a.range.location < b.range.location ? NSOrderedDescending : NSOrderedAscending;
    }];
    NSMutableString *result = [text mutableCopy];
    for (UDPlistTextChange *change in ordered) [result replaceCharactersInRange:change.range withString:change.text];
    return result;
}

- (NSArray<NSString *> *)keysOf:(UDPlistItem *)item {
    return [item.items valueForKey:@"key"];
}

// MARK: - Reading

- (void)testAnOldStyleListReadsWithEachItemsPlace {
    UDPlistItem *root = [self rootOf:UDPermissions format:UDPlistFormatOpenStep];
    XCTAssertEqual(root.type, UDPlistTypeDictionary);
    XCTAssertEqualObjects([self keysOf:root], (@[ @"Version", @"Identities", @"Service", @"Count", @"Shown", @"Name", @"Empty" ]), @"in the text's order");
    XCTAssertEqualObjects([root.items[0] value], @"1", @"a bare word is a string");
    XCTAssertEqualObjects([[root.items[1] items] valueForKey:@"value"], (@[ @"sub", @"email" ]));
    XCTAssertEqual([root.items[3] type], UDPlistTypeNumber);
    XCTAssertEqualObjects([root.items[3] value], @5);
    XCTAssertEqual([root.items[4] type], UDPlistTypeBoolean);
    XCTAssertEqualObjects([root.items[5] value], @"Order \"flow\"");
    UDPlistItem *service = root.items[2];
    XCTAssertEqualObjects([UDPermissions substringWithRange:service.keyRange], @"Service");
    XCTAssertTrue([[UDPermissions substringWithRange:service.entryRange] hasPrefix:@"Service = {"]);
    XCTAssertTrue([[UDPermissions substringWithRange:service.entryRange] hasSuffix:@"};"]);
    XCTAssertEqualObjects([[[service.items[0] items][0] items][0] key], @"claim");
}

- (void)testAnXMLListReadsWithEachItemsPlace {
    UDPlistItem *root = [self rootOf:UDXMLList format:UDPlistFormatXML];
    XCTAssertEqualObjects([self keysOf:root], (@[ @"CFBundleName", @"Count", @"Flags" ]));
    XCTAssertEqualObjects([root.items[0] value], @"A & B");
    XCTAssertEqualObjects([root.items[1] value], @5);
    XCTAssertEqualObjects([[root.items[2] items][0] value], @YES);
    XCTAssertEqualObjects([[root.items[2] items][1] value], @1.5);
    XCTAssertEqualObjects([UDXMLList substringWithRange:[root.items[1] keyRange]], @"<key>Count</key>");
    XCTAssertEqualObjects([UDXMLList substringWithRange:[root.items[1] range]], @"<integer>5</integer>");
}

- (void)testAStringsFileIsItsEntries {
    NSString *text = @"/* Menu */\n\"Open\" = \"Ouvrir\";\nClose = \"Fermer\";\n";
    UDPlistItem *root = [self rootOf:text format:UDPlistFormatOpenStep];
    XCTAssertTrue(root.isBraceless);
    XCTAssertEqualObjects([self keysOf:root], (@[ @"Open", @"Close" ]));
    XCTAssertEqualObjects([root.items[0] value], @"Ouvrir");
}

- (void)testAKeyTwiceIsKeptAndTheIgnoredOneSaidSo {
    NSString *text = @"\"Do the work\" = \"Выполнить работу\";\n\"Save\" = \"Сохранить\";\n\"Do the work\" = \"Выполните работу\";\n";
    UDPlistItem *root = [self rootOf:text format:UDPlistFormatOpenStep];
    XCTAssertEqualObjects([self keysOf:root], (@[ @"Do the work", @"Save", @"Do the work" ]), @"as Apple's parser reads it");
    NSArray<UDPlistIssue *> *issues = [UDPlugin(UDPlistKeyInfo) issuesOfItem:root.items[0]];
    XCTAssertEqual(issues.count, 1u);
    XCTAssertTrue([issues.firstObject.text containsString:@"set again later"], @"%@", issues.firstObject.text);
    XCTAssertEqualObjects(issues.firstObject.fixTitle, @"Remove This One");
    XCTAssertFalse([UDPlugin(UDPlistKeyInfo) itemHasWarning:root.items[2]], @"the later one is the one read");
    XCTAssertFalse([UDPlugin(UDPlistKeyInfo) itemHasWarning:root.items[1]]);
}

- (void)testWhatIsWrongIsSaidWithItsLine {
    NSString *problem = nil;
    NSInteger line = 0;
    XCTAssertNil([self rootOf:@"{\n  a = 1;\n  b = 2\n}\n" format:UDPlistFormatOpenStep problem:&problem line:&line]);
    XCTAssertEqual(line, 3, @"%@", problem);
    XCTAssertNil([self rootOf:@"<?xml version=\"1.0\"?>\n<plist>\n<dict>\n<string>x</string>\n</dict>\n</plist>\n" format:UDPlistFormatXML problem:&problem line:&line]);
    XCTAssertEqual(line, 4, @"%@", problem);
}

// MARK: - Edits: old-style

- (void)testAKeyAndAValueChangeAloneInTheText {
    UDPlistItem *root = [self rootOf:UDPermissions format:UDPlistFormatOpenStep];
    NSString *text = UDApply(UDPermissions, [root.items[0] changesSettingKey:@"Schema version" inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  \"Schema version\" = 1;\n"], @"%@", text);
    XCTAssertTrue([text hasPrefix:@"// Who may see what\n//\n{\n"], @"the rest as it was");
    UDPlistItem *value = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeNumber value:@7 key:nil];
    text = UDApply(UDPermissions, [root.items[3] changesSettingValue:value inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  Count = <*I7>; Shown = <*BY>;\n"], @"%@", text);
}

- (void)testAnItemAddedIsLaidOutAsItsNeighbours {
    UDPlistItem *root = [self rootOf:UDPermissions format:UDPlistFormatOpenStep];
    UDPlistItem *added = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeString value:@"x y" key:@"New item"];
    NSString *text = UDApply(UDPermissions, [root changesInsertingItem:added atIndex:root.items.count inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text hasSuffix:@"  Empty = {};\n  \"New item\" = \"x y\";\n}\n"], @"one to a line, as the others: %@", text);

    text = UDApply(UDPermissions, [root changesInsertingItem:added atIndex:1 inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  Version = 1;\n  \"New item\" = \"x y\";\n  Identities"], @"%@", text);

    UDPlistItem *identities = root.items[1];
    UDPlistItem *word = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeString value:@"name" key:nil];
    text = UDApply(UDPermissions, [identities changesInsertingItem:word atIndex:2 inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"Identities = ( sub, email, name );"], @"on one line, as the others: %@", text);

    UDPlistItem *claim = [[root.items[2] items][0] items][0];
    UDPlistItem *entry = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeString value:@"x" key:@"on"];
    text = UDApply(UDPermissions, [claim changesInsertingItem:entry atIndex:claim.items.count inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"{ claim = roles; value = manager; on = x; }"], @"%@", text);

    UDPlistItem *empty = root.items[6];
    text = UDApply(UDPermissions, [empty changesInsertingItem:added atIndex:0 inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  Empty = {\n    \"New item\" = \"x y\";\n  };\n"], @"%@", text);
    XCTAssertNotNil([self rootOf:text format:UDPlistFormatOpenStep]);
}

- (void)testAnItemRemovedTakesItsLineAndAComma {
    UDPlistItem *root = [self rootOf:UDPermissions format:UDPlistFormatOpenStep];
    NSString *text = UDApply(UDPermissions, [root.items[1] changesRemovingInText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  Version = 1;\n\n  // The service's roles\n"], @"its line gone: %@", text);
    UDPlistItem *email = [root.items[1] items][1], *sub = [root.items[1] items][0];
    text = UDApply(UDPermissions, [email changesRemovingInText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"Identities = ( sub );"], @"%@", text);
    text = UDApply(UDPermissions, [sub changesRemovingInText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"Identities = ( email );"], @"%@", text);
    UDPlistItem *shown = root.items[4];
    text = UDApply(UDPermissions, [shown changesRemovingInText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  Count = <*I5>; \n"] || [text containsString:@"  Count = <*I5>;\n"], @"%@", text);
    XCTAssertNotNil([self rootOf:text format:UDPlistFormatOpenStep]);
}

- (void)testADuplicateIsTheTextAsWritten {
    UDPlistItem *root = [self rootOf:UDPermissions format:UDPlistFormatOpenStep];
    UDPlistItem *service = root.items[2];
    NSString *text = UDApply(UDPermissions, [service changesDuplicatingWithKey:@"Service 2" inText:UDPermissions format:UDPlistFormatOpenStep]);
    XCTAssertTrue([text containsString:@"  };\n  \"Service 2\" = {\n    manager = ( { claim = roles; value = manager; } );\n"], @"%@", text);
    UDPlistItem *again = [self rootOf:text format:UDPlistFormatOpenStep];
    XCTAssertEqualObjects([self keysOf:again][3], @"Service 2");
    XCTAssertEqualObjects([again.items[3] propertyList], [service propertyList]);
}

- (void)testSortedKeysTakeTheirCommentsWithThem {
    NSString *text = @"{\n  // b's\n  b = 2;\n  a = 1; // a's\n\n  /* c's */\n  c = 3;\n}\n";
    UDPlistItem *root = [self rootOf:text format:UDPlistFormatOpenStep];
    NSString *sorted = UDApply(text, [root changesSortingKeysInText:text format:UDPlistFormatOpenStep]);
    XCTAssertEqualObjects(sorted, @"{\n  a = 1; // a's\n  // b's\n  b = 2;\n\n  /* c's */\n  c = 3;\n}\n");
    NSString *inline_ = @"{ b = 2; a = 1; }";
    root = [self rootOf:inline_ format:UDPlistFormatOpenStep];
    XCTAssertEqualObjects(UDApply(inline_, [root changesSortingKeysInText:inline_ format:UDPlistFormatOpenStep]), @"{ a = 1; b = 2; }");
}

// MARK: - Edits: XML

- (void)testXMLEditsKeepTheRestOfTheText {
    UDPlistItem *root = [self rootOf:UDXMLList format:UDPlistFormatXML];
    UDPlistItem *added = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeString value:@"<x>" key:@"New item"];
    NSString *text = UDApply(UDXMLList, [root changesInsertingItem:added atIndex:1 inText:UDXMLList format:UDPlistFormatXML]);
    XCTAssertTrue([text containsString:@"\t<string>A &amp; B</string>\n\t<key>New item</key>\n\t<string>&lt;x&gt;</string>\n\t<key>Count</key>"], @"%@", text);
    XCTAssertTrue([text containsString:@"\t<!-- the app -->\n"]);

    text = UDApply(UDXMLList, [root.items[1] changesRemovingInText:UDXMLList format:UDPlistFormatXML]);
    XCTAssertTrue([text containsString:@"\t<string>A &amp; B</string>\n\t<key>Flags</key>"], @"both lines gone: %@", text);

    UDPlistItem *value = [UDPlugin(UDPlistItem) itemOfType:UDPlistTypeBoolean value:@NO key:nil];
    text = UDApply(UDXMLList, [root.items[1] changesSettingValue:value inText:UDXMLList format:UDPlistFormatXML]);
    XCTAssertTrue([text containsString:@"\t<key>Count</key>\n\t<false/>\n"], @"%@", text);

    UDPlistItem *again = [self rootOf:text format:UDPlistFormatXML];
    XCTAssertEqualObjects([again.items[1] value], @NO);
    id parsed = [NSPropertyListSerialization propertyListWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 format:NULL error:NULL];
    XCTAssertEqualObjects(parsed, [again propertyList], @"Foundation reads it the same");
}

// MARK: - The text document

- (void)testATextDocumentsChangesAreItsTextsAndUndoneWithIt {
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithText:UDPermissions fileURL:[NSURL fileURLWithPath:@"/tmp/permissions.plist"]];
    document.textModel.undoManager = [[NSUndoManager alloc] init];
    XCTAssertTrue([UDPlugin(UDPlistTextDocument) editsDocument:document]);
    UDPlistTextDocument *source = [[UDPlugin(UDPlistTextDocument) alloc] initWithDocument:document];
    XCTAssertEqual(source.format, UDPlistFormatOpenStep);
    [source setKey:@"Schema" ofItemAtPath:@[ @0 ]];
    XCTAssertTrue([[document.textModel getValue] containsString:@"  Schema = 1;\n"]);
    XCTAssertEqualObjects([source.root.items[0] key], @"Schema", @"read again");
    [document.textModel.undoManager undo];
    XCTAssertEqualObjects([document.textModel getValue], UDPermissions);
    XCTAssertEqualObjects([source.root.items[0] key], @"Version");

    [document.textModel applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:PTRangeMake(4, 14, 4, 15) text:@""] ]];
    XCTAssertNil(source.root, @"a semicolon gone");
    XCTAssertEqual(source.problemLine, 4, @"%@", source.problem);

    UDCodeDocument *project = [[UDCodeDocument alloc] initWithText:@"{ }" fileURL:[NSURL fileURLWithPath:@"/tmp/App.xcodeproj/project.pbxproj"]];
    XCTAssertFalse([UDPlugin(UDPlistTextDocument) editsDocument:project], @"an Xcode project is its text's");
    UDCodeDocument *xml = [[UDCodeDocument alloc] initWithText:UDXMLList fileURL:[NSURL fileURLWithPath:@"/tmp/Info.plist"]];
    XCTAssertTrue([UDPlugin(UDPlistTextDocument) editsDocument:xml]);
    XCTAssertEqual([(UDPlistTextDocument *)[[UDPlugin(UDPlistTextDocument) alloc] initWithDocument:xml] format], UDPlistFormatXML);
}

// MARK: - A binary list

- (void)testABinaryListIsACustomDocument {
    NSString *path = [UDRealPath(NSTemporaryDirectory()) stringByAppendingPathComponent:[[NSUUID UUID].UUIDString stringByAppendingPathExtension:@"plist"]];
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{ @"b": @2, @"a": @[ @"x" ] } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    XCTAssertTrue([data writeToFile:path atomically:YES]);
    NSURL *url = [NSURL fileURLWithPath:path];
    XCTAssertTrue([UDPlugin(UDPlistBinaryDocument) isBinaryPropertyListAtURL:url]);
    NSError *error = nil;
    UDPlistBinaryDocument *document = [[UDPlugin(UDPlistBinaryDocument) alloc] initWithURL:url error:&error];
    XCTAssertNotNil(document, @"%@", error);
    XCTAssertEqualObjects([self keysOf:document.root], (@[ @"a", @"b" ]));
    [document setValue:[UDPlugin(UDPlistItem) itemOfType:UDPlistTypeString value:@"two" key:nil] ofItemAtPath:@[ @1 ]];
    XCTAssertTrue(document.isEdited);
    XCTAssertTrue([[document textOfDocument] containsString:@"<key>b</key>\n\t<string>two</string>"], @"%@", [document textOfDocument]);
    XCTAssertTrue([document saveCustomDocument:&error], @"%@", error);
    XCTAssertFalse(document.isEdited);
    NSPropertyListFormat format = 0;
    id saved = [NSPropertyListSerialization propertyListWithData:[NSData dataWithContentsOfFile:path] options:0 format:&format error:NULL];
    XCTAssertEqual(format, NSPropertyListBinaryFormat_v1_0);
    XCTAssertEqualObjects(saved, (@{ @"b": @"two", @"a": @[ @"x" ] }));
    [document.undoManager undo];
    XCTAssertEqualObjects([document.root.items[1] value], @2);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

// MARK: - The editor

- (void)testTheEditorsViewAndMenuLoadConnected {
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithText:UDPermissions fileURL:[NSURL fileURLWithPath:@"/tmp/permissions.plist"]];
    document.textModel.undoManager = [[NSUndoManager alloc] init];
    UDPlistTextDocument *source = [[UDPlugin(UDPlistTextDocument) alloc] initWithDocument:document];
    UDPlistEditorViewController *editor = [[UDPlugin(UDPlistEditorViewController) alloc] initWithSource:source];
    XCTAssertNotNil(editor.view);
    for (NSString *outlet in @[ @"outlineView", @"keyColumn", @"typeColumn", @"valueColumn", @"filterField", @"pathLabel", @"detailLabel", @"fixButton", @"itemMenu" ])
        XCTAssertNotNil([editor valueForKey:outlet], @"%@", outlet);
    XCTAssertEqual(editor.outlineView.dataSource, (id)editor);
    XCTAssertEqual(editor.outlineView.menu, editor.itemMenu);
    for (NSMenuItem *item in editor.itemMenu.itemArray)
        if (!item.isSeparatorItem) XCTAssertEqual(item.target, editor, @"%@", item.title);
    XCTAssertEqual(editor.outlineView.numberOfRows, 1 + 7, @"the root, open, and its items");

    [editor selectItemAtPath:@[ @1 ]];
    XCTAssertEqualObjects(editor.selectedItem.key, @"Identities");
    XCTAssertEqualObjects(editor.pathLabel.stringValue, @"Identities");
    [editor duplicate:nil];
    XCTAssertTrue([[document.textModel getValue] containsString:@"  Identities = ( sub, email );\n  \"Identities 2\" = ( sub, email );\n"],
                  @"%@", [document.textModel getValue]);
    XCTAssertEqualObjects(editor.selectedItem.key, @"Identities 2");
    [editor undo:nil];
    XCTAssertEqualObjects([document.textModel getValue], UDPermissions);
}

@end
