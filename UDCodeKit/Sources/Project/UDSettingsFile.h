/*---------------------------------------------------------------------------------------------
 *  UDSettingsFile.h
 *
 *  A VS Code settings.json: the user's (UDCode's own User folder, where VS
 *  Code keeps Code's) or a folder's (.vscode/settings.json). JSON with
 *  comments and trailing commas; a value set is an edit of its text, so its
 *  comments and layout stay, as VS Code's settings editing keeps them.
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

/// @a text with "files.associations"' @a glob set to @a identifier: the
/// entry's value replaced, else the entry added to the object, else the
/// object added to the settings; nil when @a text is no settings object.
+ (nullable NSString *)text:(NSString *)text settingFileAssociation:(NSString *)identifier forGlob:(NSString *)glob;

@end

NS_ASSUME_NONNULL_END
