/*---------------------------------------------------------------------------------------------
 *  UDPlistItem+Editing.h
 *
 *  A change to an item made as changes to the text it was read from, each
 *  as small as it can be: the rest of the text (comments, layout, the order
 *  of keys) stays as it is. What is added is laid out as what is beside it
 *  (one to a line, or on one line; their indentation).
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistItem.h"

NS_ASSUME_NONNULL_BEGIN

/// Text put in place of a range of the text.
@interface UDPlistTextChange : NSObject
+ (instancetype)changeOfRange:(NSRange)range text:(NSString *)text;
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, copy, readonly) NSString *text;
@end

/// @a text with @a changes made (their ranges are of @a text, and do not overlap).
NSString *UDTextWithChanges(NSString *text, NSArray<UDPlistTextChange *> *changes);

@interface UDPlistItem (Editing)

/// Its key (in a dictionary) made @a key.
- (NSArray<UDPlistTextChange *> *)changesSettingKey:(NSString *)key inText:(NSString *)text format:(UDPlistFormat)format;
/// Its value made @a value's (its type and value, or items); its key kept.
- (NSArray<UDPlistTextChange *> *)changesSettingValue:(UDPlistItem *)value inText:(NSString *)text format:(UDPlistFormat)format;
/// @a item put among its items (it a container) at @a index.
- (NSArray<UDPlistTextChange *> *)changesInsertingItem:(UDPlistItem *)item atIndex:(NSUInteger)index
                                                 inText:(NSString *)text format:(UDPlistFormat)format;
/// It taken out of its container, and its line when it is alone on it.
- (NSArray<UDPlistTextChange *> *)changesRemovingInText:(NSString *)text format:(UDPlistFormat)format;
/// A copy of it, as written (comments and all), after it; in a dictionary
/// under @a key.
- (NSArray<UDPlistTextChange *> *)changesDuplicatingWithKey:(nullable NSString *)key inText:(NSString *)text format:(UDPlistFormat)format;
/// Its items (it a dictionary) in the order of their keys, each with the
/// comment lines above it.
- (NSArray<UDPlistTextChange *> *)changesSortingKeysInText:(NSString *)text format:(UDPlistFormat)format;

/// It as the text of a whole file in @a format (old-style or XML).
- (NSString *)documentTextInFormat:(UDPlistFormat)format;

/// @a key or @a string as old-style text: bare when it can be, else quoted.
+ (NSString *)openStepStringOf:(NSString *)string;

@end

NS_ASSUME_NONNULL_END
