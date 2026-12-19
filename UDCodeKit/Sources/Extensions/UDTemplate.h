/*---------------------------------------------------------------------------------------------
 *  UDTemplate.h
 *
 *  A template that File › New › Project… (⇧⌘N) and File › New › File from
 *  Template… (⌘N) offer, as Xcode's: its name, the chooser's section it is
 *  in, what it makes, and the making, which asks what it must in a dialog
 *  of its own. An extension's are subclasses (UDExtension's projectTemplates
 *  and fileTemplatesForWorkbench:); UDCode's own, in the Other section, are
 *  the empty project and the empty file.
 *--------------------------------------------------------------------------------------------*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol UDExtension, UDWorkbench;

@interface UDTemplate : NSObject

- (instancetype)initWithName:(NSString *)name section:(NSString *)section summary:(NSString *)summary;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSString *name;
/// The chooser's section it is listed in ("Cappuccino", "Other").
@property (nonatomic, readonly, copy) NSString *section;
/// What it makes, shown under the templates when it is selected.
@property (nonatomic, readonly, copy) NSString *summary;

/// Makes what it makes in @a folder (a project's folder made in it, or a
/// file; nil: the user's documents), asking what it must. What UDCode then
/// opens: the project's folder, the file; nil when nothing is to be opened
/// (cancelled). A subclass's; this one makes nothing.
- (nullable NSURL *)makeInFolderURL:(nullable NSURL *)folder;

/// The Other section's: an empty folder, opened as a project.
+ (UDTemplate *)emptyProjectTemplate;
/// The Other section's: an empty file.
+ (UDTemplate *)emptyFileTemplate;

/// File › New › Project…'s: @a extensions' project templates, the empty
/// project last.
+ (NSArray<UDTemplate *> *)projectTemplatesOfExtensions:(NSArray<id<UDExtension>> *)extensions;
/// File › New › File from Template…'s: the file templates @a extensions give
/// @a workbench's project (none without a workbench), the empty file last.
+ (NSArray<UDTemplate *> *)fileTemplatesOfExtensions:(NSArray<id<UDExtension>> *)extensions
                                           workbench:(nullable id<UDWorkbench>)workbench;

/// The section UDCode's own are in, the chooser's last.
@property (class, nonatomic, readonly, copy) NSString *otherSection;

@end

NS_ASSUME_NONNULL_END
