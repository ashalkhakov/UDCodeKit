/*---------------------------------------------------------------------------------------------
 *  UDTemplateChooserController.h
 *
 *  Xcode's template chooser (UDTemplateChooser.xib) showing a contributed
 *  menu's entries (UDCommands.h) as VS Code's New File… quick pick does:
 *  in its order, a section per group ("file" is File), the selected one's
 *  extension under them; Next (or a double click) runs its command.
 *--------------------------------------------------------------------------------------------*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class UDMenuEntry;
@protocol UDWorkbench;

@interface UDTemplateChooserController : NSWindowController <NSOutlineViewDataSource, NSOutlineViewDelegate, NSWindowDelegate>

/// The entry of @a menu to run, as VS Code's New File… finds it: none when
/// the menu has none; its one entry; else the one chosen in the chooser
/// (nil: cancelled).
+ (nullable UDMenuEntry *)chooseEntryOfMenu:(NSString *)menu prompt:(NSString *)prompt;
/// The same, back from @a command's options (Xcode's Previous): the
/// chooser, @a command's entry selected, however many the menu has.
+ (nullable UDMenuEntry *)chooseEntryOfMenu:(NSString *)menu prompt:(NSString *)prompt
                                 selecting:(nullable NSString *)command;
/// That entry's command run for @a workbench.
+ (void)runMenu:(NSString *)menu prompt:(NSString *)prompt workbench:(nullable id<UDWorkbench>)workbench;
+ (void)runMenu:(NSString *)menu prompt:(NSString *)prompt workbench:(nullable id<UDWorkbench>)workbench
      selecting:(nullable NSString *)command;

/// A chooser of @a entries, @a prompt over them ("Choose a template for
/// your new project:").
- (instancetype)initWithEntries:(NSArray<UDMenuEntry *> *)entries prompt:(NSString *)prompt;

/// The entries in VS Code's order: its menu's (by group, order, title), then
/// its quick pick's (File's group, then Notebook's, first; the built-in
/// first; the rest by extension, Z to A).
@property (nonatomic, readonly, copy) NSArray<UDMenuEntry *> *entries;
/// The sections' titles, a section for each run of entries of a group.
@property (nonatomic, readonly, copy) NSArray<NSString *> *sections;
- (NSArray<UDMenuEntry *> *)entriesInSection:(NSString *)section;

/// The entry selected: the first, until another is.
@property (nonatomic, strong, nullable) UDMenuEntry *selectedEntry;
/// The entry whose command is @a command selected; NO when it has none.
- (BOOL)selectEntryWithCommand:(NSString *)command;

@property (nonatomic, weak) IBOutlet NSTextField *promptField;
@property (nonatomic, weak) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, weak) IBOutlet NSTextField *summaryField;
@property (nonatomic, weak) IBOutlet NSButton *nextButton;

/// Shows it until an entry is chosen or it is cancelled: the one chosen,
/// nil when cancelled.
- (nullable UDMenuEntry *)runModal;

- (IBAction)next:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
