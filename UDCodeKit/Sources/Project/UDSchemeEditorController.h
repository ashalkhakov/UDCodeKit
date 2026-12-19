/*---------------------------------------------------------------------------------------------
 *  UDSchemeEditorController.h
 *
 *  Xcode's scheme editor (Product › Scheme › Edit Scheme…, ⌘<, and the toolbar's scheme
 *  pop-up) as a sheet, for the chosen scheme's Run: its actions on the left
 *  (Run, and its Pre-actions where the scheme has them); Run's Info (what
 *  runs: the Executable, a page's URL) and Arguments (the arguments passed
 *  on launch and the environment variables, each added, edited, turned off
 *  where the scheme keeps it, or removed; only where the program takes
 *  them); the Pre-actions' Run Script actions. Close saves them where the
 *  scheme keeps them (UDScheme -saveRunOptions:error:), as Xcode's Close
 *  does. Laid out in UDSchemeEditor.xib.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class UDScheme, UDSchemeRunOptions;

@interface UDSchemeEditorController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate>

- (instancetype)init;

/// The sheet over @a window, for @a scheme; when it ends, @a action is sent
/// to @a target with this controller.
- (void)beginSheetForWindow:(NSWindow *)window scheme:(UDScheme *)scheme target:(nullable id)target action:(nullable SEL)action;

@property (nonatomic, strong, readonly, nullable) UDScheme *scheme;
/// What the tables show, as edited.
@property (nonatomic, strong, readonly, nullable) UDSchemeRunOptions *options;
/// NSModalResponseOK when they were saved.
@property (nonatomic, readonly) NSModalResponse returnCode;

@property (nonatomic, weak, readonly) IBOutlet NSTextField *titleField;
/// Run, Pre-actions: which pane shows.
@property (nonatomic, weak, readonly) IBOutlet NSTableView *actionsTable;
@property (nonatomic, weak, readonly) IBOutlet NSTabView *panes;
/// Run's Info and Arguments.
@property (nonatomic, weak, readonly) IBOutlet NSTabView *runTabs;
@property (nonatomic, weak, readonly) IBOutlet NSTextField *executableTitleField;
@property (nonatomic, weak, readonly) IBOutlet NSTextField *executableField;
@property (nonatomic, weak, readonly) IBOutlet NSTableView *preActionsTable;
@property (nonatomic, weak, readonly) IBOutlet NSButton *addPreActionButton;
@property (nonatomic, weak, readonly) IBOutlet NSButton *removePreActionButton;
@property (nonatomic, weak, readonly) IBOutlet NSTextField *preActionNoteField;
@property (nonatomic, weak, readonly) IBOutlet NSTableView *argumentsTable;
@property (nonatomic, weak, readonly) IBOutlet NSTableView *environmentTable;
@property (nonatomic, weak, readonly) IBOutlet NSButton *removeArgumentButton;
@property (nonatomic, weak, readonly) IBOutlet NSButton *removeVariableButton;

- (IBAction)addArgument:(nullable id)sender;
- (IBAction)removeArgument:(nullable id)sender;
- (IBAction)addVariable:(nullable id)sender;
- (IBAction)removeVariable:(nullable id)sender;
- (IBAction)addPreAction:(nullable id)sender;
- (IBAction)removePreAction:(nullable id)sender;
/// What is being typed ends; the options saved, and the sheet ends (an error
/// shown instead, the sheet left up, when they could not be).
- (IBAction)close:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
