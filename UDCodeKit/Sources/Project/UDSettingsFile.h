/*---------------------------------------------------------------------------------------------
 *  UDSettingsFile.h
 *
 *  A settings.json: the user's (UDCode's own User folder, where VS Code
 *  keeps Code's), a folder's (.vscode/settings.json), or UDCode's own of a
 *  folder (.udcode/settings.json, UDProject's). JSON with comments and
 *  trailing commas; a value set is an edit of its text, so its comments and
 *  layout stay, as VS Code's settings editing (jsonc-parser's modify) keeps
 *  them.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDSettingsFile : NSObject

/// The user's: ~/Library/Application Support/UDCode/User/settings.json on
/// macOS, $XDG_CONFIG_HOME (~/.config)/UDCode/User/settings.json on Linux,
/// %APPDATA%\UDCode\User\settings.json on Windows.
+ (instancetype)userSettings;
/// The folder's .vscode/settings.json.
+ (instancetype)settingsOfFolderURL:(NSURL *)folderURL;
- (instancetype)initWithURL:(NSURL *)url NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSURL *URL;
/// Its settings as the file has them now; empty when it has none.
@property (nonatomic, readonly, copy) NSDictionary *settings;
/// Its files.associations: a glob to a language mode's identifier.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *fileAssociations;

/// files.associations' @a glob set to @a identifier, the file (and its
/// folder) made when there is none.
- (BOOL)setFileAssociation:(NSString *)identifier forGlob:(NSString *)glob error:(NSError **)error;
/// The value at @a path (keys, outermost first) set to @a value (nil: taken
/// away), the file (and its folder) made when there is none.
- (BOOL)setValue:(nullable id)value atPath:(NSArray<NSString *> *)path error:(NSError **)error;
/// Its values made @a settings': each one that differs set, each one
/// @a settings has not taken away, the rest of the text as it was.
- (BOOL)setSettings:(NSDictionary *)settings error:(NSError **)error;

/// @a text with "files.associations"' @a glob set to @a identifier: the
/// entry's value replaced, else the entry added to the object, else the
/// object added to the settings; nil when @a text is no settings object.
+ (nullable NSString *)text:(NSString *)text settingFileAssociation:(NSString *)identifier forGlob:(NSString *)glob;
/// @a text with the value at @a path set to @a value (a property list of
/// JSON's kinds), else taken away when nil: the value's text replaced, else
/// the entry added to the innermost object on the path (the objects it
/// lacks made in it), else the entry and its comma taken out; written as
/// the entries beside it are indented. nil when @a text is no settings
/// object.
+ (nullable NSString *)text:(NSString *)text settingValue:(nullable id)value atPath:(NSArray<NSString *> *)path;

@end

NS_ASSUME_NONNULL_END
