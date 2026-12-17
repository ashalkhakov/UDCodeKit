//
//  UDQuickPickTests.m
//
//  VS Code's quick pick: its XIB, filtering by label and description,
//  separators never picked, and the keys that move and pick from the field.
//

#import <XCTest/XCTest.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDQuickPickTests : UDCodeTestCase
@end

@implementation UDQuickPickTests

- (UDQuickPickController *)pickerOf:(NSArray<UDQuickPickItem *> *)items {
    UDQuickPickController *picker = [[UDQuickPickController alloc] init];
    picker.placeholder = @"Select Language Mode";
    picker.items = items;
    (void)picker.window;
    return picker;
}

- (NSArray<UDQuickPickItem *> *)languages {
    return @[ [UDQuickPickItem itemWithLabel:@"Auto Detect" descriptionText:nil],
              [UDQuickPickItem separatorWithLabel:@"languages (identifier)"],
              [UDQuickPickItem itemWithLabel:@"JSON" descriptionText:@"(json)"],
              [UDQuickPickItem itemWithLabel:@"ORM2 Model" descriptionText:@"(orm) - Configured Language"],
              [UDQuickPickItem itemWithLabel:@"XML" descriptionText:@"(xml)"] ];
}

- (void)testItsXIBLoadsConnected {
    UDQuickPickController *picker = [self pickerOf:@[]];
    XCTAssertNotNil(picker.window);
    XCTAssertNotNil(picker.searchField);
    XCTAssertNotNil(picker.tableView);
    XCTAssertEqual(picker.searchField.delegate, (id)picker);
    XCTAssertEqual(picker.tableView.dataSource, (id)picker);
    XCTAssertEqual(picker.tableView.delegate, (id)picker);
    XCTAssertEqualObjects(picker.searchField.placeholderString, @"Select Language Mode");
    XCTAssertNotNil([picker.tableView tableColumnWithIdentifier:@"label"]);
    XCTAssertNotNil([picker.tableView tableColumnWithIdentifier:@"description"]);
}

- (void)testTypingKeepsWhatItsLabelOrDescriptionHas {
    UDQuickPickController *picker = [self pickerOf:[self languages]];
    XCTAssertEqual(picker.shownItems.count, 5u, @"all, the separator too");
    XCTAssertEqualObjects(picker.selectedItem.label, @"Auto Detect", @"the first item selected");
    picker.query = @"xml";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"XML" ]));
    picker.query = @"orm";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"ORM2 Model" ]), @"by its description too");
    picker.query = @"configured";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"ORM2 Model" ]));
    picker.query = @"om";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"ORM2 Model" ]), @"the starts of its words");
    picker.query = @"x*l";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"XML" ]), @"* any text");
    picker.query = @"jn";
    XCTAssertEqual(picker.shownItems.count, 0u, @"never letters apart");
    picker.query = @"zz";
    XCTAssertEqual(picker.shownItems.count, 0u);
    XCTAssertNil(picker.selectedItem);
}

- (void)testWhatItsLabelMatchesComesFirstPrefixesShortestFirst {
    UDQuickPickController *picker = [self pickerOf:@[ [UDQuickPickItem itemWithLabel:@"Query by Example" descriptionText:@"(qbe)"],
                                                      [UDQuickPickItem itemWithLabel:@"Plain Text" descriptionText:@"(xml-ish)"],
                                                      [UDQuickPickItem itemWithLabel:@"XML Schema" descriptionText:@"(xsd)"],
                                                      [UDQuickPickItem itemWithLabel:@"The XML" descriptionText:@"(txml)"],
                                                      [UDQuickPickItem itemWithLabel:@"XML" descriptionText:@"(xml)"] ]];
    picker.query = @"xml";
    XCTAssertEqualObjects([picker.shownItems valueForKey:@"label"], (@[ @"XML", @"XML Schema", @"The XML", @"Plain Text" ]));
    XCTAssertEqualObjects(picker.selectedItem.label, @"XML");
}

- (void)testTheKeysMovePastSeparatorsAndPick {
    UDQuickPickController *picker = [self pickerOf:[self languages]];
    NSTextView *editor = [[NSTextView alloc] init];
    [picker control:picker.searchField textView:editor doCommandBySelector:@selector(moveDown:)];
    XCTAssertEqualObjects(picker.selectedItem.label, @"JSON", @"the separator passed");
    [picker control:picker.searchField textView:editor doCommandBySelector:@selector(moveUp:)];
    XCTAssertEqualObjects(picker.selectedItem.label, @"Auto Detect");
    XCTAssertFalse([picker tableView:picker.tableView shouldSelectRow:1]);

    __block UDQuickPickItem *picked = nil;
    __block BOOL told = NO;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 400) styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    [self whenASheetShows:^{
        picker.query = @"xml";
        [picker control:picker.searchField textView:editor doCommandBySelector:@selector(insertNewline:)];
    }];
    [picker beginSheetForWindow:window completionHandler:^(UDQuickPickItem *item) {
        picked = item;
        told = YES;
    }];
    UDRunUntil(told, 5);
    XCTAssertTrue(told);
    XCTAssertEqualObjects(picked.label, @"XML");

    told = NO;
    [self whenASheetShows:^{
        [picker control:picker.searchField textView:editor doCommandBySelector:@selector(cancelOperation:)];
    }];
    [picker beginSheetForWindow:window completionHandler:^(UDQuickPickItem *item) {
        picked = item;
        told = YES;
    }];
    UDRunUntil(told, 5);
    XCTAssertTrue(told);
    XCTAssertNil(picked, @"Escape picks none");
    [window close];
}

@end
