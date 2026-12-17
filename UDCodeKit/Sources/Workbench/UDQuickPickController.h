/*---------------------------------------------------------------------------------------------
 *  UDQuickPickController.h
 *
 *  VS Code's quick pick: a sheet with a field and a list of items (a label,
 *  a dimmed description), separators between groups. Typing keeps the
 *  items whose label or description matches as in VS Code (text, * for any,
 *  or the starts of camel-case parts), sorted as VS Code sorts them; Return
 *  picks the selected one, Escape picks none. Laid out in UDQuickPick.xib.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDQuickPickItem : NSObject

+ (instancetype)itemWithLabel:(NSString *)label descriptionText:(nullable NSString *)descriptionText;
/// A group's heading, never picked (VS Code's separator item).
+ (instancetype)separatorWithLabel:(NSString *)label;

@property (nonatomic, readonly, copy) NSString *label;
/// What follows the label, dimmed (VS Code's description).
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, getter=isSeparator) BOOL separator;
/// What the item stands for, the picker's user's.
@property (nonatomic, strong, nullable) id representedObject;

@end

@interface UDQuickPickController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>

- (instancetype)init;

/// The field's placeholder ("Select Language Mode").
@property (nonatomic, copy) NSString *placeholder;
@property (nonatomic, copy) NSArray<UDQuickPickItem *> *items;
/// What is typed; setting it filters, as typing does.
@property (nonatomic, copy) NSString *query;
/// The items the query keeps, in their order (separators only unfiltered).
@property (nonatomic, readonly, copy) NSArray<UDQuickPickItem *> *shownItems;
/// The item selected in the list; nil: none.
@property (nonatomic, readonly, nullable) UDQuickPickItem *selectedItem;

/// Shown on @a window; @a handler told the item picked, nil when none was.
- (void)beginSheetForWindow:(NSWindow *)window completionHandler:(void (^)(UDQuickPickItem *_Nullable picked))handler;

@property (nonatomic, weak, readonly) IBOutlet NSSearchField *searchField;
@property (nonatomic, weak, readonly) IBOutlet NSTableView *tableView;

/// The selected item picked.
- (IBAction)pick:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
