/*---------------------------------------------------------------------------------------------
 *  UDLanguageModeTests.m
 *
 *  Unit tests for UDLanguageMode and UDLanguageModeRegistry.
 *--------------------------------------------------------------------------------------------*/

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDLanguageModeTests : UDCodeTestCase
@end

@implementation UDLanguageModeTests

// ---------------------------------------------------------------------------
// MARK: - UDLanguageMode basic properties
// ---------------------------------------------------------------------------

- (void)testLanguageModeStoresIdentifier {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"test"
               displayName:@"Test"
            fileExtensions:@[@"tst"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
    languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
               keyHandler:nil
               extension:nil];
    XCTAssertEqualObjects(mode.identifier, @"test");
}

- (void)testLanguageModeStoresDisplayName {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"test"
               displayName:@"Test Language"
            fileExtensions:@[@"tst"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
    languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
               keyHandler:nil
               extension:nil];
    XCTAssertEqualObjects(mode.displayName, @"Test Language");
}

- (void)testLanguageModeStoresFileExtensions {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"test"
               displayName:@"Test"
            fileExtensions:@[@"foo", @"bar"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
     languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
                keyHandler:nil
               extension:nil];
    XCTAssertEqualObjects(mode.fileExtensions, (@[@"foo", @"bar"]));
}

- (void)testLanguageModeStoresLSPLanguageID {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"json"
               displayName:@"JSON"
            fileExtensions:@[@"json"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:@"json"
     languageServerCommand:nil
    defaultNewDocumentText:@"{}"
     languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
                keyHandler:nil
               extension:nil];
    XCTAssertEqualObjects(mode.lspLanguageID, @"json");
}

- (void)testLanguageModeNilLanguageFuncForNoGrammar {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"html"
               displayName:@"HTML"
            fileExtensions:@[@"html"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:@"html"
     languageServerCommand:nil
    defaultNewDocumentText:@""
     languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
                keyHandler:nil
               extension:nil];
    XCTAssertTrue(mode.languageFunc == NULL);
    XCTAssertNil(mode.highlightsQuery);
}

// ---------------------------------------------------------------------------
// MARK: - UDLanguageModeRegistry built-in modes
// ---------------------------------------------------------------------------

- (void)testRegistryHasBuiltinModes {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    XCTAssertGreaterThan(reg.allModes.count, (NSUInteger)0);
}

- (void)testRegistryHasJSONMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *json = [reg modeForIdentifier:@"json"];
    XCTAssertEqualObjects(json.identifier, @"json");
    XCTAssertEqualObjects(json.lspLanguageID, @"json");
    XCTAssertTrue(json.languageFunc != NULL, @"JSON mode must have a tree-sitter grammar");
    XCTAssertNotNil(json.highlightsQuery);
}

- (void)testRegistryHasHTMLMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *html = [reg modeForIdentifier:@"html"];
    XCTAssertEqualObjects(html.identifier, @"html");
    XCTAssertEqualObjects(html.lspLanguageID, @"html");
    XCTAssertTrue(html.languageFunc != NULL, @"HTML mode must have a tree-sitter grammar");
    XCTAssertNotNil(html.highlightsQuery);
}

- (void)testRegistryHasMarkdownMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *md = [reg modeForIdentifier:@"markdown"];
    XCTAssertEqualObjects(md.identifier, @"markdown");
    XCTAssertTrue(md.languageFunc != NULL, @"Markdown mode must have a tree-sitter grammar");
    XCTAssertNotNil(md.highlightsQuery);
}

- (void)testRegistryHasXMLMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *xml = [reg modeForIdentifier:@"xml"];
    XCTAssertEqualObjects(xml.identifier, @"xml");
    XCTAssertEqualObjects(xml.lspLanguageID, @"xml");
    XCTAssertTrue(xml.languageFunc != NULL, @"XML mode must have a tree-sitter grammar");
    XCTAssertNotNil(xml.highlightsQuery);
}

- (void)testRegistryHasYAMLMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *yaml = [reg modeForIdentifier:@"yaml"];
    XCTAssertEqualObjects(yaml.identifier, @"yaml");
    XCTAssertEqualObjects(yaml.lspLanguageID, @"yaml");
    XCTAssertTrue(yaml.languageFunc != NULL, @"YAML mode must have a tree-sitter grammar");
    XCTAssertNotNil(yaml.highlightsQuery);
}

- (void)testRegistryHasCMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *c = [reg modeForIdentifier:@"c"];
    XCTAssertEqualObjects(c.identifier, @"c");
    XCTAssertEqualObjects(c.lspLanguageID, @"c");
    XCTAssertTrue(c.languageFunc != NULL, @"C mode must have a tree-sitter grammar");
    XCTAssertNotNil(c.highlightsQuery);
    //XCTAssertNotNil(c.indentsQuery);
}

- (void)testRegistryHasObjCMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *objc = [reg modeForIdentifier:@"objc"];
    XCTAssertEqualObjects(objc.identifier, @"objc");
    XCTAssertEqualObjects(objc.lspLanguageID, @"objective-c");
    XCTAssertTrue(objc.languageFunc != NULL, @"ObjC mode must have a tree-sitter grammar");
    XCTAssertNotNil(objc.highlightsQuery);
}

- (void)testRegistryHasBashMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *bash = [reg modeForIdentifier:@"bash"];
    XCTAssertEqualObjects(bash.identifier, @"bash");
    XCTAssertTrue(bash.languageFunc != NULL, @"Bash mode must have a tree-sitter grammar");
    XCTAssertNotNil(bash.highlightsQuery);
}

- (void)testRegistryHasMakeMode {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *make = [reg modeForIdentifier:@"make"];
    XCTAssertEqualObjects(make.identifier, @"make");
    XCTAssertTrue(make.languageFunc != NULL, @"Make mode must have a tree-sitter grammar");
    XCTAssertNotNil(make.highlightsQuery);
}

- (void)testRegistryHasPlaintextFallback {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *plain = [reg modeForIdentifier:@"plaintext"];
    XCTAssertEqualObjects(plain.identifier, @"plaintext");
    XCTAssertNil(plain.lspLanguageID);
    XCTAssertTrue(plain.languageFunc == NULL);
}

// ---------------------------------------------------------------------------
// MARK: - UDLanguageModeRegistry lookup by extension
// ---------------------------------------------------------------------------

- (void)testLookupByExtension_json {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"json"];
    XCTAssertEqualObjects(mode.identifier, @"json");
}

- (void)testLookupByExtension_html {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"html"];
    XCTAssertEqualObjects(mode.identifier, @"html");
}

- (void)testLookupByExtension_htm {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"htm"];
    XCTAssertEqualObjects(mode.identifier, @"html");
}

- (void)testLookupByExtension_yaml {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"yaml"];
    XCTAssertEqualObjects(mode.identifier, @"yaml");
}

- (void)testLookupByExtension_yml {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"yml"];
    XCTAssertEqualObjects(mode.identifier, @"yaml");
}

- (void)testLookupByExtension_xml {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"xml"];
    XCTAssertEqualObjects(mode.identifier, @"xml");
}

/// Makefiles by their whole names (GNUstep's among them), and by extension.
- (void)testMakefilesAreMakeByTheirNames {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    for (NSString *name in @[ @"GNUmakefile", @"GNUmakefile.preamble", @"GNUmakefile.postamble", @"Makefile",
                              @"makefile", @"Makefile.apple", @"Libraries.make", @"rules.mk" ]) {
        NSURL *url = [NSURL fileURLWithPath:[@"/tmp/project" stringByAppendingPathComponent:name]];
        XCTAssertEqualObjects([reg modeForFileURL:url].identifier, @"make", @"%@", name);
    }
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/tmp/project/GNUmakefile.txt"]].identifier,
                          @"plaintext", @"a name is the whole name");
}

- (void)testLookupByExtension_svg {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"svg"];
    XCTAssertEqualObjects(mode.identifier, @"xml");
}

/// Parse errors are reported where VS Code reports a language's errors
/// without a server of its own: JSON's are, C's and XML's are not.
- (void)testParseErrorsAreReportedForSomeLanguages {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    XCTAssertTrue([reg modeForIdentifier:@"json"].reportsParseErrors);
    XCTAssertFalse([reg modeForIdentifier:@"c"].reportsParseErrors);
    XCTAssertFalse([reg modeForIdentifier:@"objc"].reportsParseErrors);
    XCTAssertFalse([reg modeForIdentifier:@"xml"].reportsParseErrors);
}

/// Objective-C's highlights add to C's ("; inherits: c"): comments, strings
/// and keywords are C's rules.
- (void)testAQueryHasTheQueriesItInherits {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    NSString *c = [reg modeForIdentifier:@"c"].highlightsQuery;
    NSString *objc = [reg modeForIdentifier:@"objc"].highlightsQuery;
    XCTAssertTrue(c.length > 0 && [objc hasPrefix:c], @"C's query comes first");
    XCTAssertTrue([objc containsString:@"; inherits: c"], @"then Objective-C's own");
}

/// XHTML is XML (tag mirroring, LemMinX), and so are SVG, NORMA's models,
/// Interface Builder's files, schemas and the like (an installed extension's
/// mode for one of them, ORM2's for .orm, before it); HTML keeps .html.
- (void)testLookupByExtension_xmlFamily {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    NSArray *xmls = [[reg modeForIdentifier:@"xml"].fileExtensions valueForKey:@"lowercaseString"];
    for (NSString *ext in @[ @"xhtml", @"svg", @"orm", @"xsd", @"xib", @"storyboard", @"xaml", @"csproj", @"tmLanguage" ]) {
        XCTAssertTrue([xmls containsObject:ext.lowercaseString], @"%@", ext);
    }
    XCTAssertEqualObjects([reg modeForFileExtension:@"html"].identifier, @"html");
}

/// A .plist is XML's whatever its text, as in VS Code; an old-style one
/// (GNUstep's) is Property List's by its folder's files.associations, and
/// so are .strings files and Xcode's projects.
- (void)testAPlistIsXMLsUnlessItsFoldersAssociationsSayOtherwise {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    NSURL *url = [NSURL fileURLWithPath:@"/nowhere/Info.plist"];
    XCTAssertEqualObjects([reg modeForFileURL:url text:@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist/>"].identifier, @"xml");
    XCTAssertEqualObjects([reg modeForFileURL:url text:@"{ Version = 1; }\n"].identifier, @"xml");
    XCTAssertEqualObjects([reg modeForFileExtension:@"plist"].identifier, @"xml");
    for (NSString *name in @[ @"Localizable.strings", @"project.pbxproj" ])
        XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:name]].identifier, @"property-list", @"%@", name);

    NSString *folder = UDRealPath([NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString]);
    [[NSFileManager defaultManager] createDirectoryAtPath:[folder stringByAppendingPathComponent:@".vscode"] withIntermediateDirectories:YES attributes:nil error:NULL];
    [@"{ \"files.associations\": { \"*-gnustep.plist\": \"property-list\", // GNUstep's\n } }"
        writeToFile:[folder stringByAppendingPathComponent:@".vscode/settings.json"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSDictionary *associations = [UDSettingsFile settingsOfFolderURL:[NSURL fileURLWithPath:folder]].fileAssociations;
    XCTAssertEqualObjects(associations, @{ @"*-gnustep.plist": @"property-list" });
    [reg setFileAssociations:associations ofFolderURL:[NSURL fileURLWithPath:folder]];
    NSURL *old = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"Info-gnustep.plist"]];
    XCTAssertEqualObjects([reg modeForFileURL:old].identifier, @"property-list");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"Info.plist"]]].identifier, @"xml");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/Info-gnustep.plist"]].identifier, @"xml", @"another folder's");
    UDCodeDocument *document = [[UDCodeDocument alloc] initWithText:@"{ ApplicationName = UDCode; }" fileURL:old];
    XCTAssertEqualObjects(document.languageMode.identifier, @"property-list", @"a document's");
    [reg setFileAssociations:nil ofFolderURL:[NSURL fileURLWithPath:folder]];
    XCTAssertEqualObjects([reg modeForFileURL:old].identifier, @"xml", @"its folder closed");
    [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
}

static UDLanguageMode *UDTestModeFor(NSString *identifier, NSArray<NSString *> *extensions, NSString *firstLine) {
    UDLanguageMode *mode = [[UDLanguageMode alloc] initWithIdentifier:identifier displayName:identifier fileExtensions:extensions
                                                         languageFunc:NULL highlightsQuery:nil indentsQuery:nil lspLanguageID:nil
                                                languageServerCommand:nil defaultNewDocumentText:@""
                                                languageConfiguration:[UDLanguageConfiguration emptyConfiguration] keyHandler:nil extension:nil];
    mode.firstLine = firstLine;
    return mode;
}

/// VS Code's order: a folder's files.associations (the longest pattern that
/// matches; one with a / against the path), then a whole name (case
/// ignored), then the longest extension (the last registered for it), and a
/// first line only for a file none of those is for.
- (void)testAFilesModeIsByAssociationThenNameThenExtensionThenFirstLine {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    [reg registerMode:UDTestModeFor(@"_order_first", @[ @"_order" ], @"^<\\?_order")];
    [reg registerMode:UDTestModeFor(@"_order_last", @[ @"_order" ], nil)];
    [reg registerMode:UDTestModeFor(@"_order_long", @[ @"long._order" ], nil)];
    [reg registerMode:UDTestModeFor(@"_order_shell", @[], @"^#!.*_order_shell")];
    NSURL *model = [NSURL fileURLWithPath:@"/nowhere/Model._order"];
    XCTAssertEqualObjects([reg modeForFileURL:model text:@"<?_order?>"].identifier, @"_order_last", @"the last registered, its first line aside");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/Model.LONG._order"]].identifier, @"_order_long");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/tool"] text:@"#!/usr/bin/env _order_shell\n"].identifier, @"_order_shell");
    XCTAssertEqualObjects([reg modeForFileURL:model text:@"#!/usr/bin/env _order_shell\n"].identifier, @"_order_last", @"an extension before a first line");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/feed"] text:@"<?xml version=\"1.0\"?>\n<rss/>"].identifier, @"xml");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/gnumakefile"]].identifier, @"make");
    XCTAssertEqualObjects([reg modeForFileURL:[NSURL fileURLWithPath:@"/nowhere/notes"] text:@"plain words"].identifier, @"plaintext");

    NSString *folder = @"/nowhere/_order_folder";
    [reg setFileAssociations:@{ @"*._order": @"_order_first", @"**/data/*._order": @"_order_shell", @"{one,two}.cfg": @"xml",
                                @"*.json": @"_no_such_mode", @"[!x]*.ini": @"xml" } ofFolderURL:[NSURL fileURLWithPath:folder]];
    NSString *(^modeOf)(NSString *) = ^(NSString *name) {
        return [reg modeForFileURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:name]]].identifier;
    };
    XCTAssertEqualObjects(modeOf(@"Model._ORDER"), @"_order_first", @"case ignored");
    XCTAssertEqualObjects(modeOf(@"data/Model._order"), @"_order_shell", @"the longest pattern, on the path");
    XCTAssertEqualObjects(modeOf(@"two.cfg"), @"xml");
    XCTAssertEqualObjects(modeOf(@"a.ini"), @"xml");
    XCTAssertNotEqualObjects(modeOf(@"x.ini"), @"xml");
    XCTAssertEqualObjects(modeOf(@"package.json"), @"json", @"a mode no one has: as if not given");
    [reg setFileAssociations:nil ofFolderURL:[NSURL fileURLWithPath:folder]];
    XCTAssertEqualObjects(modeOf(@"Model._order"), @"_order_last");
}

/// The user's files.associations (a nil folder's) are every file's; a
/// folder's win for a glob both have. A document whose mode its file gave
/// follows them; one given a mode, or set one, keeps it.
- (void)testUsersAssociationsMergeWithAFoldersAndDocumentsFollowThem {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    NSURL *folder = [NSURL fileURLWithPath:@"/nowhere/_user_folder"];
    NSURL *inside = [folder URLByAppendingPathComponent:@"data._user"], *outside = [NSURL fileURLWithPath:@"/elsewhere/data._user"];
    UDCodeDocument *follows = [[UDCodeDocument alloc] initWithText:@"" fileURL:outside];
    UDCodeDocument *given = [[UDCodeDocument alloc] initWithText:@"" fileURL:outside languageMode:[reg modeForIdentifier:@"json"]];
    UDCodeDocument *picked = [[UDCodeDocument alloc] initWithText:@"" fileURL:outside];
    picked.languageMode = [reg modeForIdentifier:@"markdown"];
    XCTAssertEqualObjects(follows.languageMode.identifier, @"plaintext");

    [reg setFileAssociations:@{ @"*._user": @"xml", @"data.*": @"yaml" } ofFolderURL:nil];
    [reg setFileAssociations:@{ @"*._user": @"json" } ofFolderURL:folder];
    XCTAssertEqualObjects([reg modeForFileURL:outside].identifier, @"xml", @"the longest of the user's");
    XCTAssertEqualObjects([reg modeForFileURL:inside].identifier, @"json", @"the folder's for a glob both have");
    [reg setFileAssociations:@{ @"data*._user": @"markdown" } ofFolderURL:folder];
    XCTAssertEqualObjects([reg modeForFileURL:inside].identifier, @"markdown", @"the user's and the folder's merged, the longest");
    XCTAssertEqualObjects(follows.languageMode.identifier, @"xml", @"follows");
    XCTAssertEqualObjects(given.languageMode.identifier, @"json");
    XCTAssertEqualObjects(picked.languageMode.identifier, @"markdown");

    [reg setFileAssociations:nil ofFolderURL:nil];
    [reg setFileAssociations:nil ofFolderURL:folder];
    XCTAssertEqualObjects(follows.languageMode.identifier, @"plaintext");
}

- (void)testLookupByExtension_md {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"md"];
    XCTAssertEqualObjects(mode.identifier, @"markdown");
}

- (void)testLookupByExtension_c {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"c"];
    XCTAssertEqualObjects(mode.identifier, @"c");
}

- (void)testLookupByExtension_m_isObjC {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"m"];
    XCTAssertEqualObjects(mode.identifier, @"objc");
}

- (void)testLookupByExtension_h_isObjC {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"h"];
    XCTAssertEqualObjects(mode.identifier, @"objc");
}

- (void)testLookupByExtension_sh {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"sh"];
    XCTAssertEqualObjects(mode.identifier, @"bash");
}

- (void)testLookupByExtension_mk {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"mk"];
    XCTAssertEqualObjects(mode.identifier, @"make");
}

- (void)testLookupByExtension_unknownFallsBackToPlaintext {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"xyz"];
    XCTAssertEqualObjects(mode.identifier, @"plaintext");
}

- (void)testLookupByExtension_caseInsensitive {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileExtension:@"JSON"];
    XCTAssertEqualObjects(mode.identifier, @"json");
}

// ---------------------------------------------------------------------------
// MARK: - UDLanguageModeRegistry lookup by URL
// ---------------------------------------------------------------------------

- (void)testLookupByURL_jsonFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/data.json"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"json");
}

- (void)testLookupByURL_htmlFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/index.html"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"html");
}

- (void)testLookupByURL_yamlFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/config.yml"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"yaml");
}

- (void)testLookupByURL_xmlFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/data.xml"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"xml");
}

- (void)testLookupByURL_cFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/main.c"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"c");
}

- (void)testLookupByURL_objcFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/MyClass.m"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"objc");
}

- (void)testLookupByURL_headerFile {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/MyClass.h"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"objc");
}

- (void)testLookupByURL_shellScript {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/build.sh"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"bash");
}

- (void)testLookupByURL_makefileInclude {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/common.mk"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"make");
}

- (void)testLookupByURL_nilURLFallsBackToPlaintext {
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:nil];
    XCTAssertEqualObjects(mode.identifier, @"plaintext");
}

- (void)testLookupByURL_unknownExtensionFallsBackToPlaintext {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/file.unknown"];
    UDLanguageMode *mode =
        [[UDLanguageModeRegistry sharedRegistry] modeForFileURL:url];
    XCTAssertEqualObjects(mode.identifier, @"plaintext");
}

// ---------------------------------------------------------------------------
// MARK: - Custom mode registration
// ---------------------------------------------------------------------------

- (void)testCustomModeCanBeRegistered {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *custom = [[UDLanguageMode alloc]
        initWithIdentifier:@"_test_custom_xyz"
               displayName:@"Test Custom"
            fileExtensions:@[@"_xyz_test"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
    languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
               keyHandler:nil
               extension:nil];
    [reg registerMode:custom];

    // The registry uses dispatch_barrier_async for writes and dispatch_sync for
    // reads; calling modeForIdentifier: here will naturally wait for the pending
    // barrier to complete, so no sleep is needed.
    UDLanguageMode *found = [reg modeForIdentifier:@"_test_custom_xyz"];
    XCTAssertEqualObjects(found.identifier, @"_test_custom_xyz");

    UDLanguageMode *byExt = [reg modeForFileExtension:@"_xyz_test"];
    XCTAssertEqualObjects(byExt.identifier, @"_test_custom_xyz");
}

- (void)testCustomModeAppearsInAllModes {
    UDLanguageModeRegistry *reg = [UDLanguageModeRegistry sharedRegistry];
    UDLanguageMode *custom = [[UDLanguageMode alloc]
        initWithIdentifier:@"_test_custom_abc"
               displayName:@"Test Custom ABC"
            fileExtensions:@[]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
     languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
                keyHandler:nil
               extension:nil];
    [reg registerMode:custom];

    NSArray *all = reg.allModes;
    NSArray *ids = [all valueForKeyPath:@"identifier"];
    XCTAssertTrue([ids containsObject:@"_test_custom_abc"]);
}

// ---------------------------------------------------------------------------
// MARK: - UDCodeDocument.languageMode auto-detection
// ---------------------------------------------------------------------------

- (void)testDocumentLanguageModeDetectedFromJSONURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/data.json"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"{}" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"json");
}

- (void)testDocumentLanguageModeDetectedFromHTMLURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/index.html"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"html");
}

- (void)testDocumentLanguageModeDetectedFromYAMLURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/config.yaml"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"yaml");
}

- (void)testDocumentLanguageModeDetectedFromXMLURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/data.xml"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"xml");
}

- (void)testDocumentLanguageModeDetectedFromCURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/main.c"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"c");
}

- (void)testDocumentLanguageModeDetectedFromObjCURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/MyClass.m"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"objc");
}

- (void)testDocumentLanguageModeDetectedFromShellURL {
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/build.sh"];
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:url];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"bash");
}

- (void)testDocumentLanguageModeIsPlaintextForNilURL {
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"hello" fileURL:nil];
    XCTAssertEqualObjects(doc.languageMode.identifier, @"plaintext");
}

- (void)testDocumentLanguageModeIsNonNilAlways {
    UDCodeDocument *doc = [[UDCodeDocument alloc] initWithText:@"" fileURL:nil];
    XCTAssertNotNil(doc.languageMode);
}

// ---------------------------------------------------------------------------
// MARK: - UDLanguageConfiguration
// ---------------------------------------------------------------------------

- (void)testEmptyConfigurationHasNilComments {
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration emptyConfiguration];
    XCTAssertNil(cfg.lineCommentString);
    XCTAssertNil(cfg.blockCommentStart);
    XCTAssertNil(cfg.blockCommentEnd);
}

- (void)testEmptyConfigurationHasEmptyBrackets {
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration emptyConfiguration];
    XCTAssertEqual(cfg.brackets.count, (NSUInteger)0);
    XCTAssertEqual(cfg.autoClosingPairs.count, (NSUInteger)0);
    XCTAssertEqual(cfg.surroundingPairs.count, (NSUInteger)0);
}

- (void)testConfigurationFromDictionaryParsesComments {
    NSDictionary *dict = @{
        @"comments": @{
            @"lineComment": @"//",
            @"blockComment": @[@"/*", @"*/"],
        }
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    XCTAssertEqualObjects(cfg.lineCommentString, @"//");
    XCTAssertEqualObjects(cfg.blockCommentStart, @"/*");
    XCTAssertEqualObjects(cfg.blockCommentEnd,   @"*/");
}

- (void)testConfigurationFromDictionaryParsesBrackets {
    NSDictionary *dict = @{
        @"brackets": @[@[@"{", @"}"], @[@"[", @"]"], @[@"(", @")"]],
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    XCTAssertEqual(cfg.brackets.count, (NSUInteger)3);
    XCTAssertEqualObjects(cfg.brackets[0], (@[@"{", @"}"]));
    XCTAssertEqualObjects(cfg.brackets[1], (@[@"[", @"]"]));
}

- (void)testConfigurationFromDictionaryParsesAutoClosingPairs {
    NSDictionary *dict = @{
        @"autoClosingPairs": @[
            @{@"open": @"{", @"close": @"}"},
            @{@"open": @"\"", @"close": @"\"", @"notIn": @[@"string"]},
        ]
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    XCTAssertEqual(cfg.autoClosingPairs.count, (NSUInteger)2);
    XCTAssertEqualObjects(cfg.autoClosingPairs[0].open,  @"{");
    XCTAssertEqualObjects(cfg.autoClosingPairs[0].close, @"}");
    XCTAssertEqual(cfg.autoClosingPairs[0].notIn.count, (NSUInteger)0);
    XCTAssertEqualObjects(cfg.autoClosingPairs[1].notIn, (@[@"string"]));
}

- (void)testConfigurationFromDictionaryParsesFolding {
    NSDictionary *dict = @{
        @"folding": @{
            @"markers": @{
                @"start": @"^\\s*//\\s*#region\\b",
                @"end":   @"^\\s*//\\s*#endregion\\b",
            }
        }
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    XCTAssertEqualObjects(cfg.foldingStartPattern, @"^\\s*//\\s*#region\\b");
    XCTAssertEqualObjects(cfg.foldingEndPattern,   @"^\\s*//\\s*#endregion\\b");
}

- (void)testConfigurationOpenBracketCharacters {
    NSDictionary *dict = @{
        @"brackets": @[@[@"{", @"}"], @[@"[", @"]"]]
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    NSString *opens = [cfg openBracketCharacters];
    XCTAssertTrue([opens containsString:@"{"]);
    XCTAssertTrue([opens containsString:@"["]);
}

- (void)testConfigurationClosingBracketForOpen {
    NSDictionary *dict = @{
        @"brackets": @[@[@"{", @"}"], @[@"[", @"]"]]
    };
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:dict];
    XCTAssertEqualObjects([cfg closingBracketForOpen:@"{"], @"}");
    XCTAssertEqualObjects([cfg closingBracketForOpen:@"["], @"]");
    XCTAssertNil([cfg closingBracketForOpen:@"("]);
}

- (void)testLanguageModeHasNonNilConfiguration {
    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:@"test"
               displayName:@"Test"
            fileExtensions:@[@"tst"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
     languageConfiguration:nil
                keyHandler:nil
               extension:nil];

    // nil config should be replaced by emptyConfiguration — never nil
    XCTAssertNotNil(mode.languageConfiguration);
}

- (void)testConfigurationFromNilDictIsEmpty {
    UDLanguageConfiguration *cfg = [UDLanguageConfiguration configurationFromDictionary:nil];
    XCTAssertNil(cfg.lineCommentString);
    XCTAssertEqual(cfg.brackets.count, (NSUInteger)0);
}

@end
