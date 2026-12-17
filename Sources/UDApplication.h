/*---------------------------------------------------------------------------------------------
 *  UDApplication.h
 *
 *  UDCode's application: VS Code's key chords, which a menu's key
 *  equivalents can't say. ⌘K, then M: Change Language Mode. ⌘K, then a key
 *  no chord has: nothing, as VS Code's "not a command".
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface UDApplication : NSApplication

/// Whether ⌘K was pressed and the chord's second key is awaited.
@property (nonatomic, readonly, getter=isAwaitingChord) BOOL awaitingChord;

@end

NS_ASSUME_NONNULL_END
