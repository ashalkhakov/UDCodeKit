/*---------------------------------------------------------------------------------------------
 *  UDPlistItem+Reading.h
 *
 *  A property list's items read from its text, each with its place there:
 *  from the text's parse tree by its format's grammar (old-style: the
 *  Property List mode's; XML: XML's).
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistItem.h"

@class UDSyntaxNode;

NS_ASSUME_NONNULL_BEGIN

@interface UDPlistItem (Reading)

/// The top item of @a text, a property list in @a format (old-style or
/// XML), as @a tree (its parse tree) has it; nil, and what is wrong and on
/// which line (1-based), when it is none (a parse error, an element no
/// property list has). A key a dictionary has twice is kept twice.
+ (nullable UDPlistItem *)rootOfText:(NSString *)text tree:(UDSyntaxNode *)tree format:(UDPlistFormat)format
                              problem:(NSString *_Nullable *_Nullable)problem line:(NSInteger *_Nullable)line;

/// The string an old-style quoted string's text (its quotes and escapes)
/// stands for.
+ (NSString *)stringOfQuotedText:(NSString *)text;
/// The text XML character data (&amp;, &#38;) stands for.
+ (NSString *)stringOfXMLText:(NSString *)text;

@end

/// The 1-based line of @a text that character @a index is on.
NSInteger UDLineOfIndex(NSString *text, NSUInteger index);

NS_ASSUME_NONNULL_END
