/*---------------------------------------------------------------------------------------------
 *  UDPlistTextDocument.h
 *
 *  A document's text as a property list (old-style or XML, by its mode):
 *  read again as the text changes; each change made as edits of the text
 *  (UDPlistItem+Editing), so undo, saving and the text's tab are the
 *  document's, and the rest of the text (comments, layout) stays.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDPlistSource.h"

@class UDCodeDocument;

NS_ASSUME_NONNULL_BEGIN

@interface UDPlistTextDocument : NSObject <UDPlistSource>

- (instancetype)initWithDocument:(UDCodeDocument *)document;
@property (nonatomic, readonly) UDCodeDocument *document;

/// Whether @a document's text is a property list this edits: a .plist or
/// .strings file in the Property List mode, or a .plist in XML.
+ (BOOL)editsDocument:(UDCodeDocument *)document;

@end

NS_ASSUME_NONNULL_END
