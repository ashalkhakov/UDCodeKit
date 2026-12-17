/*---------------------------------------------------------------------------------------------
 *  UDSyntaxNode.m
 *--------------------------------------------------------------------------------------------*/

#import "UDSyntaxNode.h"
#import "UDTreeSitterTypes.h"
#import <tree_sitter/api.h>

@implementation UDSyntaxNode {
    NSString *_type, *_fieldName;
    NSRange _range;
    BOOL _named, _error, _missing, _hasError;
    NSArray<UDSyntaxNode *> *_children;
}

- (instancetype)initWithNode:(TSNode)node fieldName:(const char *)field parent:(UDSyntaxNode *)parent {
    self = [super init];
    if (!self) return nil;
    _type = [NSString stringWithUTF8String:ts_node_type(node)] ?: @"";
    _fieldName = field ? [NSString stringWithUTF8String:field] : nil;
    NSUInteger start = UDCharIndexFromByte(ts_node_start_byte(node)), end = UDCharIndexFromByte(ts_node_end_byte(node));
    _range = NSMakeRange(start, end - start);
    _named = ts_node_is_named(node);
    _error = ts_node_is_error(node);
    _missing = ts_node_is_missing(node);
    _hasError = ts_node_has_error(node);
    _parent = parent;
    uint32_t count = ts_node_child_count(node);
    NSMutableArray<UDSyntaxNode *> *children = [NSMutableArray arrayWithCapacity:count];
    for (uint32_t i = 0; i < count; i++) {
        [children addObject:[[UDSyntaxNode alloc] initWithNode:ts_node_child(node, i)
                                                     fieldName:ts_node_field_name_for_child(node, i)
                                                        parent:self]];
    }
    _children = children;
    return self;
}

+ (UDSyntaxNode *)rootOfText:(NSString *)text languageFunc:(const void *)languageFunc {
    if (!languageFunc) return nil;
    const TSLanguage *language = ((LanguageFunc)languageFunc)();
    if (!language) return nil;
    TSParser *parser = ts_parser_new();
    if (!ts_parser_set_language(parser, language)) {
        ts_parser_delete(parser);
        return nil;
    }
    NSUInteger length = text.length;
    unichar *characters = malloc(MAX(length, 1) * sizeof(unichar));
    [text getCharacters:characters range:NSMakeRange(0, length)];
    TSTree *tree = ts_parser_parse_string_encoding(parser, NULL, (const char *)characters,
                                                   (uint32_t)(length * sizeof(unichar)), TSInputEncodingUTF16LE);
    UDSyntaxNode *root = tree ? [[UDSyntaxNode alloc] initWithNode:ts_tree_root_node(tree) fieldName:NULL parent:nil] : nil;
    if (tree) ts_tree_delete(tree);
    ts_parser_delete(parser);
    free(characters);
    return root;
}

- (NSArray<UDSyntaxNode *> *)namedChildren {
    return [_children filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"named == YES"]];
}

- (UDSyntaxNode *)childForField:(NSString *)field {
    for (UDSyntaxNode *child in _children)
        if ([child.fieldName isEqualToString:field]) return child;
    return nil;
}

- (UDSyntaxNode *)firstError {
    if (_error || _missing) return self;
    if (!_hasError) return nil;
    for (UDSyntaxNode *child in _children) {
        UDSyntaxNode *found = [child firstError];
        if (found) return found;
    }
    return nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@ %@>", _type, _fieldName ?: @"", NSStringFromRange(_range)];
}

@end
