/*---------------------------------------------------------------------------------------------
 *  UDPlistEditorViewController.h
 *
 *  A property list as an outline of keys, types and values (UDPlistEditor.xib),
 *  edited in place: a key or value typed, a type chosen, items added,
 *  removed, duplicated, a dictionary's keys sorted; a filter on keys and
 *  values; below, the selected item's path, what its key is, and hints with
 *  their fixes. Each change is its source's (UDPlistSource), undone with its
 *  undo manager. While the text is not a property list, the list as it last
 *  was is shown, and what is wrong (on which line) said below.
 *--------------------------------------------------------------------------------------------*/

#import <AppKit/AppKit.h>
#import "UDPlistSource.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDPlistEditorViewController : NSViewController <NSOutlineViewDataSource, NSOutlineViewDelegate>

- (instancetype)initWithSource:(id<UDPlistSource>)source;
@property (nonatomic, strong, readonly) id<UDPlistSource> source;

@property (nonatomic, weak, readonly) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, weak, readonly) IBOutlet NSTableColumn *keyColumn;
@property (nonatomic, weak, readonly) IBOutlet NSTableColumn *typeColumn;
@property (nonatomic, weak, readonly) IBOutlet NSTableColumn *valueColumn;
@property (nonatomic, weak, readonly) IBOutlet NSSearchField *filterField;
@property (nonatomic, weak, readonly) IBOutlet NSTextField *pathLabel;
@property (nonatomic, weak, readonly) IBOutlet NSTextField *detailLabel;
@property (nonatomic, weak, readonly) IBOutlet NSButton *fixButton;
@property (nonatomic, strong, readonly) IBOutlet NSMenu *itemMenu;

/// The item at @a path selected (and shown).
- (void)selectItemAtPath:(NSArray<NSNumber *> *)path;
/// The selected item, or nil.
@property (nonatomic, readonly, nullable) UDPlistItem *selectedItem;

- (IBAction)addItem:(nullable id)sender;
- (IBAction)addChild:(nullable id)sender;
- (IBAction)delete:(nullable id)sender;
- (IBAction)duplicate:(nullable id)sender;
- (IBAction)sortKeys:(nullable id)sender;
- (IBAction)filter:(nullable id)sender;
- (IBAction)fixIssue:(nullable id)sender;
- (IBAction)undo:(nullable id)sender;
- (IBAction)redo:(nullable id)sender;

@end

/// Its keys: Return edits the value (Option-Return the key), Delete deletes.
@interface UDPlistOutlineView : NSOutlineView
@end

NS_ASSUME_NONNULL_END
