/*---------------------------------------------------------------------------------------------
 *  UDXcodeGroupsNavigator.h
 *
 *  A window's project navigator for a folder with an .xcodeproj, as
 *  Xcode's: the project's groups (UDXcodeGroups) as a tree (UDTreeView.h)
 *  in the first tab in place of the folder's files, the main group at the
 *  top under the project's name, each file's source control letter at its
 *  right. Choosing a file opens it in the window; a group or folder opens
 *  or closes. Read again, when the project file changed on disk, as the
 *  window becomes key; its folders of the disk listed again when files
 *  change.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@class UDXcodeGroups;
@protocol UDWorkbench;

@interface UDXcodeGroupsNavigator : NSObject <UDTreeDataProvider, UDProjectNavigator>

/// The navigator of @a workbench's project, when its folder has an
/// .xcodeproj (the one Xcode builds: UDXcodeBuildSystem's); nil otherwise.
+ (nullable instancetype)navigatorOfWorkbench:(id<UDWorkbench>)workbench;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) UDXcodeGroups *groups;
/// Its tree, titled "Xcode Groups".
@property (nonatomic, readonly) UDTreeViewController *treeView;

/// The groups read again when the project file changed since they were
/// read, and the tree refreshed; NO when it did not.
- (BOOL)reloadIfChanged;

@end

NS_ASSUME_NONNULL_END
