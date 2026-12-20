/*---------------------------------------------------------------------------------------------
 *  UDCommands.h
 *
 *  VS Code's commands and contributed menus: a command is an identifier
 *  ("objj.newClass") whose handler an extension registers as it loads
 *  (vscode.commands.registerCommand), run by anyone who names it
 *  (vscode.commands.executeCommand). What an extension's manifest says of
 *  them, its "contributes" (in its LanguageInfo.plist, VS Code's package.json
 *  shape), names their titles ("commands") and puts them in menus ("menus"):
 *
 *      contributes = {
 *          commands = ( { command = "objj.newClass"; title = "Cappuccino Class…"; } );
 *          menus = { "file/newFile" = ( { command = "objj.newClass"; group = "Cappuccino"; } ); };
 *      };
 *
 *  The menus UDCode shows: "file/newFile" (VS Code's New File…, File › New ›
 *  File from Template…) and "file/newProject" (UDCode's, File › New ›
 *  Project…, the same shape: VS Code has none). See docs/extensions.md.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

#ifndef UDCODEKIT_EXPORT
#define UDCODEKIT_EXPORT FOUNDATION_EXPORT
#endif

NS_ASSUME_NONNULL_BEGIN

@protocol UDWorkbench;

/// VS Code's New File… (MenuId.NewFile).
UDCODEKIT_EXPORT NSString *const UDMenuNewFile;
/// File › New › Project…'s, UDCode's.
UDCODEKIT_EXPORT NSString *const UDMenuNewProject;
/// VS Code's New File… itself (welcome.showNewFileEntries): the template
/// chooser; its argument, a command, selects that command's entry, as an
/// options sheet's Previous goes back to it.
UDCODEKIT_EXPORT NSString *const UDCommandShowNewFileEntries;
/// The source of UDCode's own entries (VS Code's "Built-In").
UDCODEKIT_EXPORT NSString *const UDCommandSourceBuiltIn;

/// A command's handler: run for the window it was chosen in (nil: none, the
/// Welcome window's), with the arguments it was given; what it returns is
/// executeCommand's.
typedef id _Nullable (^UDCommandHandler)(id<UDWorkbench> _Nullable workbench, NSArray *arguments);

/// An entry of a contributed menu: its command, its title (the command's
/// shortTitle, else its title), its group, and the extension it is from.
@interface UDMenuEntry : NSObject
@property (nonatomic, readonly, copy) NSString *command;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *group;
@property (nonatomic, readonly, copy) NSString *source;
@property (nonatomic, readonly) NSInteger order;
- (instancetype)initWithCommand:(NSString *)command title:(NSString *)title group:(NSString *)group
                         source:(NSString *)source order:(NSInteger)order;
@end

@interface UDCommandRegistry : NSObject

+ (UDCommandRegistry *)sharedRegistry;

/// @a command's handler from now on (vscode.commands.registerCommand).
- (void)registerCommand:(NSString *)command handler:(UDCommandHandler)handler;
- (BOOL)hasCommand:(NSString *)command;
/// Runs @a command's handler for @a workbench (vscode.commands.executeCommand):
/// what it returns; nil when no handler is registered.
- (nullable id)executeCommand:(NSString *)command workbench:(nullable id<UDWorkbench>)workbench arguments:(NSArray *)arguments;

/// A manifest's "contributes": its commands' titles and its menus' entries,
/// from @a source (the extension's name).
- (void)addContributions:(NSDictionary *)contributes source:(NSString *)source;
/// UDCode's own entry in @a menu (VS Code's MenuRegistry.appendMenuItem).
- (void)appendMenuItemToMenu:(NSString *)menu command:(NSString *)command title:(NSString *)title
                       group:(NSString *)group order:(NSInteger)order;
/// @a menu's entries whose commands have titles, in the order they came.
- (NSArray<UDMenuEntry *> *)entriesOfMenu:(NSString *)menu;

@end

NS_ASSUME_NONNULL_END
