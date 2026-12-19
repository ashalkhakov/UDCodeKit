/*---------------------------------------------------------------------------------------------
 *  UDTemplateChooserController.h
 *
 *  Xcode's template chooser (UDTemplateChooser.xib): the templates by
 *  section, Other last; the selected one's summary under them; Next (or a
 *  double click) chooses it.
 *--------------------------------------------------------------------------------------------*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class UDTemplate;

@interface UDTemplateChooserController : NSWindowController <NSOutlineViewDataSource, NSOutlineViewDelegate, NSWindowDelegate>

/// A chooser of @a templates, @a prompt over them ("Choose a template for
/// your new project:").
- (instancetype)initWithTemplates:(NSArray<UDTemplate *> *)templates prompt:(NSString *)prompt;

/// The sections, in the order their templates came, Other last.
@property (nonatomic, readonly, copy) NSArray<NSString *> *sections;
- (NSArray<UDTemplate *> *)templatesInSection:(NSString *)section;

/// The template selected: the first, until another is.
@property (nonatomic, strong, nullable) UDTemplate *selectedTemplate;

@property (nonatomic, weak) IBOutlet NSTextField *promptField;
@property (nonatomic, weak) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, weak) IBOutlet NSTextField *summaryField;
@property (nonatomic, weak) IBOutlet NSButton *nextButton;

/// Shows it until a template is chosen or it is cancelled: the one chosen,
/// nil when cancelled.
- (nullable UDTemplate *)runModal;

- (IBAction)next:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
