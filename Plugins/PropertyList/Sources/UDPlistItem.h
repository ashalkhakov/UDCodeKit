/*---------------------------------------------------------------------------------------------
 *  UDPlistItem.h
 *
 *  A value of a property list, a row of its outline: its key (in a
 *  dictionary), its type, its value or its items, and where it is in the
 *  text it was read from. Dictionaries keep the order of the text.
 *
 *  After PENode of Plist Editor (nu-gap/PlistEditor), BSD-2-Clause,
 *  Copyright (c) 2026 Joseph Maloney.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, UDPlistType) {
    UDPlistTypeDictionary = 0,
    UDPlistTypeArray,
    UDPlistTypeString,
    UDPlistTypeNumber,
    UDPlistTypeBoolean,
    UDPlistTypeDate,
    UDPlistTypeData,
};
#define UDPlistTypeCount 7

/// How a property list is written: old-style text (OpenStep's, with
/// GNUstep's typed values), XML, or binary.
typedef NS_ENUM(NSInteger, UDPlistFormat) {
    UDPlistFormatOpenStep = 0,
    UDPlistFormatXML,
    UDPlistFormatBinary,
};

@interface UDPlistItem : NSObject

/// A new one: @a type's empty value (an empty string, 0, NO, now, no bytes).
+ (instancetype)itemOfType:(UDPlistType)type key:(nullable NSString *)key;
/// One holding @a value, of @a type.
+ (instancetype)itemOfType:(UDPlistType)type value:(nullable id)value key:(nullable NSString *)key;
/// One of a Foundation property list (NSDictionary, NSArray, NSString…);
/// a dictionary's keys sorted, since it has no order.
+ (instancetype)itemOfPropertyList:(id)propertyList key:(nullable NSString *)key;

+ (NSString *)nameOfType:(UDPlistType)type;

@property (nonatomic, copy, nullable) NSString *key;
@property (nonatomic) UDPlistType type;
/// An NSString, NSNumber, NSDate or NSData; nil for a dictionary or array.
@property (nonatomic, strong, nullable) id value;
@property (nonatomic, readonly) NSArray<UDPlistItem *> *items;
@property (nonatomic, weak, readonly, nullable) UDPlistItem *parent;
@property (nonatomic, readonly, getter=isContainer) BOOL container;

/// Where its value is in its text; {NSNotFound, 0}: in none.
@property (nonatomic) NSRange range;
/// Where its key is (in a dictionary), as written.
@property (nonatomic) NSRange keyRange;
/// The whole of it: its key, value and the semicolon after (old-style), or
/// its key's element and its value's (XML); its value's in an array.
@property (nonatomic) NSRange entryRange;
/// Whether it is a .strings file's top: its entries with no braces round them.
@property (nonatomic, getter=isBraceless) BOOL braceless;

- (void)addItem:(UDPlistItem *)item;
- (void)insertItem:(UDPlistItem *)item atIndex:(NSUInteger)index;
- (void)removeItemAtIndex:(NSUInteger)index;
- (void)sortItemsByKey;

/// The item at @a path below it (each index an item's in its container's).
- (nullable UDPlistItem *)itemAtPath:(NSArray<NSNumber *> *)path;
/// Its path from the top.
- (NSArray<NSNumber *> *)path;
/// Its own key's place among its siblings', or nil (in an array).
- (NSString *)keyPath;

/// It as a Foundation property list.
- (id)propertyList;
/// It and its items, copied (with no place in a text).
- (UDPlistItem *)copyOfItem;
/// Whether it may be keyed @a key: no other item of its dictionary is.
- (BOOL)canHaveKey:(NSString *)key;
/// @a base, or @a base with a number after it, that no item of it has as a key.
- (NSString *)unusedKeyLike:(NSString *)base;
/// It as the outline shows it: "3 items", YES, 13.5, 2026-12-17T10:00:00Z, <0fbd 7778>.
- (NSString *)displayValue;
/// Its value made of @a type (what can be kept of it: the text YES a true
/// Boolean); a dictionary's items keyed "Item 0"… when it was an array.
- (UDPlistItem *)itemConvertedToType:(UDPlistType)type;

// Values and text

+ (BOOL)isBooleanNumber:(id)number;
+ (BOOL)isIntegralNumber:(NSNumber *)number;
+ (NSString *)stringOfNumber:(NSNumber *)number;
+ (NSString *)ISOStringOfDate:(NSDate *)date;
+ (nullable NSDate *)dateOfString:(NSString *)string;
+ (NSString *)hexStringOfData:(NSData *)data grouped:(BOOL)grouped;
+ (nullable NSData *)dataOfHexString:(NSString *)string;
/// The value @a text, typed for a value of @a type, stands for; nil and why
/// in @a error when it is none.
+ (nullable id)valueOfText:(NSString *)text type:(UDPlistType)type error:(NSString *_Nullable *_Nullable)error;

@end

/// Whether two Foundation property lists are the same, lenient about the
/// last digits of reals and fractions of a second in dates.
BOOL UDPropertyListsEqual(id a, id b);

NS_ASSUME_NONNULL_END
