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

@class UDBuildSystem;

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

@end

NS_ASSUME_NONNULL_END
