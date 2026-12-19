/*---------------------------------------------------------------------------------------------
 *  UDTemplateTests.m
 *
 *  File › New › Project… and File from Template…: the templates the
 *  extensions give, UDCode's empty ones last, in Xcode's chooser by section.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>
#import "UDCodeTestCase.h"
#import <UDCodeKit/UDCodeKit.h>

@interface UDTemplateTests : UDCodeTestCase
@end

/// An extension that gives templates and nothing else.
@interface UDTemplatesExtension : NSObject <UDExtension>
@property (nonatomic, weak) id<UDWorkbench> askedWorkbench;
@end

@implementation UDTemplatesExtension

- (void)extensionDidLoad:(NSBundle *)bundle {}
- (void)extensionWillUnload:(NSBundle *)bundle {}
- (const void *)languageFuncForIdentifier:(NSString *)identifier { return NULL; }

- (NSArray<UDTemplate *> *)projectTemplates {
    return @[ [[UDTemplate alloc] initWithName:@"Application" section:@"Cappuccino" summary:@"A Cappuccino application."],
              [[UDTemplate alloc] initWithName:@"Tool" section:@"GNUstep" summary:@"A command-line tool."] ];
}

- (NSArray<UDTemplate *> *)fileTemplatesForWorkbench:(id<UDWorkbench>)workbench {
    self.askedWorkbench = workbench;
    return @[ [[UDTemplate alloc] initWithName:@"Objective-J Class" section:@"Cappuccino" summary:@"A class."] ];
}

@end

@implementation UDTemplateTests

- (void)testTheExtensionsTemplatesComeFirstTheEmptyOnesLast {
    UDTemplatesExtension *extension = [[UDTemplatesExtension alloc] init];
    NSArray<UDTemplate *> *projects = [UDTemplate projectTemplatesOfExtensions:@[ extension ]];
    XCTAssertEqualObjects([projects valueForKey:@"name"], (@[ @"Application", @"Tool", @"Empty" ]));
    XCTAssertEqualObjects(projects.lastObject.section, UDTemplate.otherSection);

    id<UDWorkbench> workbench = (id<UDWorkbench>)[[NSObject alloc] init];
    NSArray<UDTemplate *> *files = [UDTemplate fileTemplatesOfExtensions:@[ extension ] workbench:workbench];
    XCTAssertEqualObjects([files valueForKey:@"name"], (@[ @"Objective-J Class", @"Empty File" ]));
    XCTAssertEqual(extension.askedWorkbench, workbench, @"for its project");
    XCTAssertEqualObjects([[UDTemplate fileTemplatesOfExtensions:@[ extension ] workbench:nil] valueForKey:@"name"],
                          (@[ @"Empty File" ]), @"no project, no project's files");
}

- (void)testTheChooserListsThemBySectionOtherLast {
    NSArray<UDTemplate *> *templates = @[ UDTemplate.emptyProjectTemplate,
                                          [[UDTemplate alloc] initWithName:@"Application" section:@"Cappuccino" summary:@"A Cappuccino application."],
                                          [[UDTemplate alloc] initWithName:@"Tool" section:@"GNUstep" summary:@"A command-line tool."],
                                          [[UDTemplate alloc] initWithName:@"Framework" section:@"Cappuccino" summary:@"A framework."] ];
    UDTemplateChooserController *chooser = [[UDTemplateChooserController alloc] initWithTemplates:templates
                                                                                           prompt:@"Choose a template for your new project:"];
    XCTAssertEqualObjects(chooser.sections, (@[ @"Cappuccino", @"GNUstep", @"Other" ]));
    XCTAssertNotNil(chooser.window, @"its XIB");
    XCTAssertEqualObjects(chooser.promptField.stringValue, @"Choose a template for your new project:");

    NSOutlineView *outline = chooser.outlineView;
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    for (NSInteger row = 0; row < outline.numberOfRows; row++) {
        id item = [outline itemAtRow:row];
        [rows addObject:[item isKindOfClass:[UDTemplate class]] ? [@"  " stringByAppendingString:[item name]] : item];
    }
    XCTAssertEqualObjects(rows, (@[ @"Cappuccino", @"  Application", @"  Framework", @"GNUstep", @"  Tool", @"Other", @"  Empty" ]));

    // the first selected, described under them; a section is not a choice
    XCTAssertEqualObjects(chooser.selectedTemplate.name, @"Application");
    XCTAssertEqual(outline.selectedRow, 1);
    XCTAssertEqualObjects(chooser.summaryField.stringValue, @"A Cappuccino application.");
    XCTAssertTrue([chooser.nextButton isEnabled]);
    XCTAssertFalse([outline.delegate outlineView:outline shouldSelectItem:@"GNUstep"]);
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:4] byExtendingSelection:NO];
    XCTAssertEqualObjects(chooser.selectedTemplate.name, @"Tool");
    XCTAssertEqualObjects(chooser.summaryField.stringValue, @"A command-line tool.");

    // Next: the one chosen
    [chooser performSelector:@selector(next:) withObject:nil afterDelay:0.2 inModes:@[ NSModalPanelRunLoopMode ]];
    XCTAssertEqualObjects([chooser runModal].name, @"Tool");
    // Cancel: none
    [chooser performSelector:@selector(cancel:) withObject:nil afterDelay:0.2 inModes:@[ NSModalPanelRunLoopMode ]];
    XCTAssertNil([chooser runModal]);
}

@end
