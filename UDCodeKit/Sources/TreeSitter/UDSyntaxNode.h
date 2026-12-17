/*---------------------------------------------------------------------------------------------
 *  UDSyntaxNode.h
 *
 *  A text's parse tree by its language mode's grammar (tree-sitter's), as an
 *  extension reads it (-[UDLanguageMode syntaxTreeOfText:]): each node's
 *  kind, the field of its parent's it is, where it is in the text, its
 *  children. A copy: it stays as it is when the text changes.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDSyntaxNode : NSObject

/// Its kind, as the grammar names it ("dictionary_entry", "element"); an
/// anonymous node's is its text ("{", ";").
@property (nonatomic, copy, readonly) NSString *type;
/// The field of its parent's it is ("key", "value"); nil: none.
@property (nonatomic, copy, readonly, nullable) NSString *fieldName;
/// Where it is in the text, in characters.
@property (nonatomic, readonly) NSRange range;
/// Whether the grammar names it (not punctuation or a keyword).
@property (nonatomic, readonly, getter=isNamed) BOOL named;
/// Whether it is text the grammar could not place (an ERROR node), or a
/// token the parser supposed (a MISSING one, with no text).
@property (nonatomic, readonly, getter=isError) BOOL error;
@property (nonatomic, readonly, getter=isMissing) BOOL missing;
/// Whether it or anything in it is an error or missing.
@property (nonatomic, readonly) BOOL hasError;

@property (nonatomic, weak, readonly, nullable) UDSyntaxNode *parent;
/// All its children, in the text's order, named and anonymous.
@property (nonatomic, copy, readonly) NSArray<UDSyntaxNode *> *children;
/// Those the grammar names.
@property (nonatomic, readonly) NSArray<UDSyntaxNode *> *namedChildren;

/// Its child of @a field ("key"); nil: none.
- (nullable UDSyntaxNode *)childForField:(NSString *)field;
/// The first error or missing node in it, in the text's order; nil: none.
- (nullable UDSyntaxNode *)firstError;

/// The tree of @a text by the grammar @a languageFunc gives (a LanguageFunc:
/// UDTreeSitterTypes.h); nil when there is none.
+ (nullable UDSyntaxNode *)rootOfText:(NSString *)text languageFunc:(nullable const void *)languageFunc;

@end

NS_ASSUME_NONNULL_END
