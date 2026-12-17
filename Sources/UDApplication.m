/*---------------------------------------------------------------------------------------------
 *  UDApplication.m
 *--------------------------------------------------------------------------------------------*/

#import "UDApplication.h"

@implementation UDApplication

/// @a action sent up the responder chain of the window the chord's keys
/// went to, then to its delegate; else as any action with no target.
- (void)_sendChordAction:(SEL)action toWindowOf:(NSEvent *)event {
    NSResponder *responder = event.window.firstResponder;
    while (responder && ![responder respondsToSelector:action]) responder = responder.nextResponder;
    id delegate = event.window.delegate;
    id target = responder ?: ([delegate respondsToSelector:action] ? delegate : nil);
    [self sendAction:action to:target from:self];
}

- (void)sendEvent:(NSEvent *)event {
    if (event.type != NSEventTypeKeyDown) {
        [super sendEvent:event];
        return;
    }
    NSEventModifierFlags modifiers = event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift |
                                                            NSEventModifierFlagOption | NSEventModifierFlagControl);
    NSString *key = event.charactersIgnoringModifiers.lowercaseString;
    if (_awaitingChord) {
        _awaitingChord = NO;
        if (modifiers == 0 && [key isEqualToString:@"m"]) {
            [self _sendChordAction:@selector(changeLanguageMode:) toWindowOf:event];
        } else {
            NSBeep();
        }
        return;
    }
    if (modifiers == NSEventModifierFlagCommand && [key isEqualToString:@"k"] && !self.keyWindow.attachedSheet) {
        _awaitingChord = YES;
        return;
    }
    [super sendEvent:event];
}

@end
