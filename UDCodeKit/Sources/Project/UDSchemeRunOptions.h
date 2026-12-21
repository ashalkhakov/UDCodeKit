/*---------------------------------------------------------------------------------------------
 *  UDSchemeRunOptions.h
 *
 *  A scheme's Run, as Xcode's scheme editor shows it: what runs (Info's
 *  Executable, or a page's URL), the arguments passed on launch and the
 *  environment variables, each on or off (Arguments), and the scripts run
 *  first (Run's Pre-actions). A scheme gives them, saying which of them it
 *  takes, and saves them (UDScheme -runOptions, -saveRunOptions:error:).
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// An argument passed on launch (its text, one or more words as a shell
/// splits them), or an environment variable (its name and value).
@interface UDSchemeOption : NSObject <NSCopying>

+ (instancetype)argument:(NSString *)text enabled:(BOOL)enabled;
+ (instancetype)variable:(NSString *)name value:(NSString *)value enabled:(BOOL)enabled;

/// A variable's name; nil for an argument.
@property (nonatomic, copy, nullable) NSString *name;
/// An argument's text, a variable's value.
@property (nonatomic, copy) NSString *value;
@property (nonatomic) BOOL enabled;

@end

/// A Run Script pre-action: its command line, run in the scheme's folder.
@interface UDSchemeAction : NSObject <NSCopying>

+ (instancetype)actionWithTitle:(NSString *)title script:(NSString *)script;

/// What the list shows ("Run Script", "Serve").
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *script;

@end

@interface UDSchemeRunOptions : NSObject

/// What Info's field is called: "Executable", "URL".
@property (nonatomic, copy) NSString *executableTitle;
/// What runs, as the field shows it; nil: nothing is said.
@property (nonatomic, copy, nullable) NSString *executable;
/// Whether it is set here; NO: shown only (an Xcode scheme's product).
@property (nonatomic) BOOL executableEditable;
/// What runs when it is set to nothing (the field's placeholder).
@property (nonatomic, copy, nullable) NSString *executablePlaceholder;
/// Whether the program takes arguments and environment variables (the
/// Arguments tab); NO for a page.
@property (nonatomic) BOOL takesArguments;
/// The pre-actions, run before what runs; nil: the scheme has none to edit.
@property (nonatomic, strong, nullable) NSMutableArray<UDSchemeAction *> *preActions;
/// How many pre-actions it takes; 0: any number.
@property (nonatomic) NSUInteger preActionLimit;
/// What the pre-actions' list says of how they run ("Runs while the page
/// is open"); nil: Xcode's way, each to its end before the program starts.
@property (nonatomic, copy, nullable) NSString *preActionNote;

@property (nonatomic, readonly) NSMutableArray<UDSchemeOption *> *arguments;
@property (nonatomic, readonly) NSMutableArray<UDSchemeOption *> *environment;
/// Whether an option turned off is kept, as an .xcscheme keeps it; NO where
/// only those on are written (the folder's settings), and every one is on.
@property (nonatomic) BOOL keepsDisabledOptions;

/// The words the enabled arguments make, each split as a shell splits it.
- (NSArray<NSString *> *)enabledArgumentWords;
/// The enabled variables, by name (a later one over an earlier).
- (NSDictionary<NSString *, NSString *> *)enabledEnvironment;

@end

NS_ASSUME_NONNULL_END
