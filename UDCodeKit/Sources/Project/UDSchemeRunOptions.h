/*---------------------------------------------------------------------------------------------
 *  UDSchemeRunOptions.h
 *
 *  What a scheme's Run passes the program, as Xcode's scheme editor shows it
 *  (Run › Arguments): the arguments passed on launch and the environment
 *  variables, each on or off. A scheme gives them and saves them
 *  (UDScheme -runOptions, -saveRunOptions:error:).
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

@interface UDSchemeRunOptions : NSObject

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
