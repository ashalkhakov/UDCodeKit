/*---------------------------------------------------------------------------------------------
 *  UDPlistPlugin.h  —  Principal class of the PropertyList bundle.
 *
 *  A property list's own editor (UDPlistEditorViewController), in place of
 *  its text as VS Code's custom text editors are: a .plist or .strings
 *  file's text (old-style or XML) edited as its items (UDPlistTextDocument),
 *  View > Open as Text showing it as it is; a binary .plist opened as a
 *  custom document (UDPlistBinaryDocument).
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDExtension.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDPlistPlugin : NSObject <UDExtension>
@end

NS_ASSUME_NONNULL_END
