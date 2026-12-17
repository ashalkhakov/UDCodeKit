/*---------------------------------------------------------------------------------------------
 *  TreeSitterPropertyListPlugin.m
 *--------------------------------------------------------------------------------------------*/

#import "TreeSitterPropertyListPlugin.h"

typedef struct TSLanguage TSLanguage;
const TSLanguage *tree_sitter_property_list(void);

@implementation TreeSitterPropertyListPlugin

- (void)extensionDidLoad:(NSBundle *)bundle {
}

- (void)extensionWillUnload:(NSBundle *)bundle {
}

- (nullable const void *)languageFuncForIdentifier:(NSString *)identifier {
    if ([identifier isEqualToString:@"property-list"]) return tree_sitter_property_list;
    return NULL;
}

@end
