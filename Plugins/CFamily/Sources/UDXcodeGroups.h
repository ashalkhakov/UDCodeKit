/*---------------------------------------------------------------------------------------------
 *  UDXcodeGroups.h
 *
 *  An .xcodeproj's groups, as Xcode's project navigator shows them, read
 *  with libs-xcode's XCode.framework (PBXCoder) without touching the
 *  process: its main group, what each group holds, and the file each
 *  element stands for. Elements are the framework's objects (PBXGroup,
 *  PBXVariantGroup, XCVersionGroup, PBXFileReference) and, under a folder
 *  Xcode keeps in step with the disk (PBXFileSystemSynchronizedRootGroup)
 *  or a folder reference (a blue folder), that folder's files as file URLs.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDXcodeGroups : NSObject

/// The groups of the project at @a projectURL (the .xcodeproj); nil when it
/// can't be read.
+ (nullable instancetype)groupsOfProjectAtURL:(NSURL *)projectURL;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSURL *projectURL;
/// The project's name: its file's, without .xcodeproj.
@property (nonatomic, readonly, copy) NSString *name;
/// The group the others are in.
@property (nonatomic, readonly) id mainGroup;

/// What @a element holds, in the project's order (a folder's: by name);
/// empty for a file.
- (NSArray *)childrenOfElement:(id)element;
/// Whether @a element holds others (a group, or a folder).
- (BOOL)isGroup:(id)element;
/// The group @a element is in, once its children have been asked for; nil
/// for the main group.
- (nullable id)parentOfElement:(id)element;
/// Its name as Xcode shows it: its own, else its path's last component.
- (NSString *)nameOfElement:(id)element;
/// The file or folder it stands for, resolved through the groups it is in;
/// nil when that is outside the project (a product, an SDK's framework) or
/// it names none.
- (nullable NSString *)pathOfElement:(id)element;
/// The element that stands for the file or folder at @a path, the first in
/// the project's order; nil when the project shows none.
- (nullable id)elementOfPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
