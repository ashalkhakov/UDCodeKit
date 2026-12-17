/*---------------------------------------------------------------------------------------------
 *  UDPlistBinaryDocument.h
 *
 *  A binary property list (bplist00: macOS's preferences, say) as a custom
 *  document: its items are the model, changed in place (each change undone
 *  by the items as they were), saved as binary. Its text is the list as
 *  XML; text typed there that reads as a property list becomes its items.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDCustomDocument.h>
#import "UDPlistSource.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDPlistBinaryDocument : NSObject <UDCustomDocument, UDPlistSource>

/// Whether the file at @a url is a binary property list (it starts bplist).
+ (BOOL)isBinaryPropertyListAtURL:(NSURL *)url;

/// The one in the file at @a url; nil and why when it can't be read.
- (nullable instancetype)initWithURL:(NSURL *)url error:(NSError *__autoreleasing *)error;
@property (nonatomic, readonly) NSURL *URL;

@end

NS_ASSUME_NONNULL_END
