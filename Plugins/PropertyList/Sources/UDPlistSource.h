/*---------------------------------------------------------------------------------------------
 *  UDPlistSource.h
 *
 *  What the property list editor shows and changes: a property list read
 *  from a document's text (UDPlistTextDocument) or from a binary file
 *  (UDPlistBinaryDocument). Its items are found by their paths (each index
 *  an item's in its container's), since a change reads it again.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDPlistItem.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted when a source's list changed (an edit, its undo, its text typed);
/// object = the source.
extern NSNotificationName const UDPlistSourceDidChangeNotification;

@protocol UDPlistSource <NSObject>

/// Its top item; nil while its text is not a property list (-problem says why).
@property (nonatomic, readonly, nullable) UDPlistItem *root;
/// What is wrong with its text, and on which line (1-based); nil: nothing.
@property (nonatomic, readonly, nullable) NSString *problem;
@property (nonatomic, readonly) NSInteger problemLine;
@property (nonatomic, readonly) UDPlistFormat format;
/// What its changes are undone with.
@property (nonatomic, readonly, nullable) NSUndoManager *undoManager;

- (void)setKey:(NSString *)key ofItemAtPath:(NSArray<NSNumber *> *)path;
/// The item's value made @a value's (its type and value, or items).
- (void)setValue:(UDPlistItem *)value ofItemAtPath:(NSArray<NSNumber *> *)path;
- (void)insertItem:(UDPlistItem *)item atIndex:(NSUInteger)index inItemAtPath:(NSArray<NSNumber *> *)path;
- (void)removeItemAtPath:(NSArray<NSNumber *> *)path;
/// A copy of it after it (under a key no other item there has).
- (void)duplicateItemAtPath:(NSArray<NSNumber *> *)path;
- (void)sortKeysOfItemAtPath:(NSArray<NSNumber *> *)path;

@end

NS_ASSUME_NONNULL_END
