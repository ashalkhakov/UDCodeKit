/*---------------------------------------------------------------------------------------------
 *  TreeSitterPropertyListPlugin.h  —  Principal class for the TreeSitterPropertyList bundle.
 *
 *  Old-style (OpenStep, GNUstep) property lists, .strings files and Xcode's
 *  project.pbxproj; a .plist written as XML is XML's (its firstLine).
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDExtension.h"

NS_ASSUME_NONNULL_BEGIN

@interface TreeSitterPropertyListPlugin : NSObject <UDExtension>
@end

NS_ASSUME_NONNULL_END
