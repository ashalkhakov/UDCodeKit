/*---------------------------------------------------------------------------------------------
 *  UDScheme.h
 *
 *  Something the folder builds and runs, as Xcode's schemes and VS Code's
 *  contributed tasks: one of a build system's (UDBuildSystem -schemes). An
 *  Xcode project has one per .xcscheme, a GNUmakefile one per application
 *  or tool, a Makefile or CMake one. It says what the folder's settings
 *  would say for it, and what it runs.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class UDBuildSystem, UDSchemeRunOptions;

@interface UDScheme : NSObject

/// A scheme of @a buildSystem's called @a name, which says @a settings
/// (see -settings).
- (instancetype)initWithName:(NSString *)name buildSystem:(UDBuildSystem *)buildSystem
                    settings:(NSDictionary *)settings;
- (instancetype)init NS_UNAVAILABLE;

/// Its name, as the toolbar shows it.
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, weak) UDBuildSystem *buildSystem;
/// What tells it from the folder's other schemes, its build system's name
/// with its own ("Xcode: SimpleNotes"), as it is remembered.
@property (nonatomic, readonly, copy) NSString *identifier;

/// What it says as the folder's settings would: "build", "clean", "test",
/// "run" ({"arguments", "directory", "environment"}, and "program" when
/// known without asking a tool).
@property (nonatomic, readonly, copy) NSDictionary *settings;
/// What it runs (relative to the folder, or absolute): the settings', else
/// what its tool says it makes; nil: nothing.
@property (nonatomic, readonly, copy, nullable) NSString *program;
/// Whether it runs anything, said without asking a tool.
@property (nonatomic, readonly) BOOL runs;

/// Its Run, as its scheme editor shows it: here, its section of the
/// folder's settings ("schemes": { <identifier>: { "run": { "program",
/// "arguments", "environment" } } }), which is in effect over the folder's
/// own when it is the scheme chosen; what runs is its program (set here,
/// kept only when it differs from what it runs anyway), and it has no
/// pre-actions. A build system whose tool keeps its schemes says its own
/// (an .xcscheme's launch action), and one whose programs are no programs
/// says what they take (a page: its URL and what serves it).
- (UDSchemeRunOptions *)runOptions;
/// @a options saved where -runOptions reads them; NO and @a error when
/// they could not be.
- (BOOL)saveRunOptions:(UDSchemeRunOptions *)options error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
