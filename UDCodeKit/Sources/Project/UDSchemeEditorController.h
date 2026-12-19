/*---------------------------------------------------------------------------------------------
 *  UDSchemeEditorController.h
 *
 *  Xcode's scheme editor (Debug › Edit Scheme…, ⌘<, and the toolbar's scheme
 *  pop-up) as a sheet: the chosen scheme's Run › Arguments, the arguments
 *  passed on launch and the environment variables, each added, edited,
 *  turned off (where the scheme keeps it) or removed. Close saves them where
 *  the scheme keeps them (UDScheme -saveRunOptions:error:), as Xcode's Close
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
@property (nonatomic, weak, readonly) IBOutlet NSTableView *argumentsTable;
@property (nonatomic, weak, readonly) IBOutlet NSTableView *environmentTable;
@property (nonatomic, weak, readonly) IBOutlet NSButton *removeArgumentButton;
@property (nonatomic, weak, readonly) IBOutlet NSButton *removeVariableButton;

- (IBAction)addArgument:(nullable id)sender;
- (IBAction)removeArgument:(nullable id)sender;
- (IBAction)addVariable:(nullable id)sender;
- (IBAction)removeVariable:(nullable id)sender;
/// What is being typed ends; the options saved, and the sheet ends (an error
/// shown instead, the sheet left up, when they could not be).
- (IBAction)close:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
