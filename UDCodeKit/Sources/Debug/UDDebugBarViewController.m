/*---------------------------------------------------------------------------------------------
 *  UDDebugBarViewController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDDebugBarViewController.h"
#import <objc/runtime.h>

@interface UDDebugBarViewController () <NSMenuDelegate>
@property (nonatomic, weak) IBOutlet NSButton *continueButton;
@property (nonatomic, weak) IBOutlet NSButton *stepOverButton;
@property (nonatomic, weak) IBOutlet NSButton *stepIntoButton;
@property (nonatomic, weak) IBOutlet NSButton *stepOutButton;
@property (nonatomic, weak) IBOutlet NSButton *stepBackButton;
@property (nonatomic, weak) IBOutlet NSButton *reverseContinueButton;
@property (nonatomic, weak) IBOutlet NSButton *stopButton;
@property (nonatomic, weak) IBOutlet NSTextField *statusLabel;
@property (nonatomic, weak) IBOutlet NSPopUpButton *processPopUp;
@property (nonatomic, strong) IBOutlet NSMenu *stopMenu;
@end

@implementation UDDebugBarViewController {
    CGFloat _stopX, _processX, _statusX;   // where the XIB has them, the step back buttons showing
    NSMenuItem *_stopItem;                 // the XIB's Stop “%@”, copied for each session
}

- (instancetype)init {
    return [super initWithNibName:@"UDDebugBar" bundle:[NSBundle bundleForClass:[UDDebugBarViewController class]]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _stopX = NSMinX(_stopButton.frame);
    _processX = NSMinX(_processPopUp.frame);
    _statusX = NSMinX(_statusLabel.frame);
    _stopItem = _stopMenu.itemArray.firstObject;
    [_stopMenu removeAllItems];
    [self _update];
}

- (void)setBreakpoints:(UDBreakpointStore *)breakpoints {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    if (_breakpoints) [center removeObserver:self name:UDBreakpointStoreDidChangeSessionsNotification object:_breakpoints];
    _breakpoints = breakpoints;
    if (breakpoints) {
        [center addObserver:self selector:@selector(_sessionsDidChange:)
                       name:UDBreakpointStoreDidChangeSessionsNotification object:breakpoints];
    }
    self.session = breakpoints.focusedSession;
}

- (void)_sessionsDidChange:(NSNotification *)note {
    if (_breakpoints.focusedSession != _session) self.session = _breakpoints.focusedSession;
    else [self _update];
}

- (void)setSession:(UDDebugSession *)session {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    if (_session) [center removeObserver:self name:nil object:_session];
    _session = session;
    if (session) {
        [center addObserver:self selector:@selector(_sessionDidChange:)
                       name:UDDebugSessionDidChangeStateNotification object:session];
        [center addObserver:self selector:@selector(_sessionDidChange:)
                       name:UDDebugSessionDidSelectFrameNotification object:session];
    }
    (void)self.view;
    [self _update];
}

- (void)_sessionDidChange:(NSNotification *)note {
    [self _update];
}

/// The buttons as the session allows, the one that continues or pauses as
/// it is stopped or running, and where it stands.
- (void)_update {
    UDDebugSession *session = _session;
    BOOL running = session.state == UDDebugSessionStateRunning || session.state == UDDebugSessionStateStarting;
    _continueButton.title = running ? @"❚❚" : @"▶";
    _continueButton.toolTip = running ? @"Pause" : @"Continue";
    _continueButton.enabled = session.canContinue || session.canPause;
    _stepOverButton.enabled = session.canStep;
    _stepIntoButton.enabled = session.canStep;
    _stepOutButton.enabled = session.canStep;
    _stopButton.enabled = session.canStop;
    _statusLabel.stringValue = [self _status];
    [self _listProcesses];
    [self _showStepBack:session.client.supportsStepBack && session.state != UDDebugSessionStateEnded];
}

/// The running sessions in the pop-up, the focused one chosen.
- (void)_listProcesses {
    NSArray<UDDebugSession *> *sessions = _breakpoints.sessions ?: @[];
    if (_session && ![sessions containsObject:_session]) sessions = [sessions arrayByAddingObject:_session];
    [_processPopUp removeAllItems];
    for (UDDebugSession *session in sessions) {
        [_processPopUp addItemWithTitle:@""];
        NSMenuItem *item = (NSMenuItem *)[_processPopUp lastItem];
        item.title = session.name;
        item.representedObject = session;
    }
    NSInteger chosen = _session ? [_processPopUp indexOfItemWithRepresentedObject:_session] : -1;
    if (chosen >= 0) [_processPopUp selectItemAtIndex:chosen];
    _processPopUp.hidden = sessions.count == 0;
}

/// Stop's menu, as it opens: a Stop for each running session.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    if (menu != _stopMenu) return;
    [menu removeAllItems];
    for (UDDebugSession *session in _breakpoints.sessions ?: (_session.canStop ? @[ _session ] : @[])) {
        NSMenuItem *item = [_stopItem copy];
        item.title = [NSString stringWithFormat:_stopItem.title, session.name];
        item.representedObject = session;
        [menu addItem:item];
    }
}

/// Step back and reverse continue, between step out and stop, or not
/// there at all (stop and the status closing up).
- (void)_showStepBack:(BOOL)shown {
    _stepBackButton.hidden = !shown;
    _reverseContinueButton.hidden = !shown;
    _stepBackButton.enabled = _session.canStepBack;
    _reverseContinueButton.enabled = _session.canStepBack;
    // Stop where step back is, the process and the status after it.
    CGFloat shift = shown ? 0.0 : _stopX - NSMinX(_stepBackButton.frame);
    NSRect stop = _stopButton.frame, process = _processPopUp.frame, status = _statusLabel.frame;
    stop.origin.x = _stopX - shift;
    process.origin.x = _processX - shift;
    CGFloat right = NSMaxX(status);
    status.origin.x = ([_processPopUp isHidden] ? _processX : _statusX) - shift;
    status.size.width = right - status.origin.x;
    _stopButton.frame = stop;
    _processPopUp.frame = process;
    _statusLabel.frame = status;
}

- (NSString *)_status {
    UDDebugSession *session = _session;
    if (!session) return @"";
    switch (session.state) {
        case UDDebugSessionStateStarting: return @"Starting…";
        case UDDebugSessionStateRunning:  return @"Running";
        case UDDebugSessionStateEnded:    return @"Finished";
        case UDDebugSessionStateStopped: break;
    }
    UDDebugStackFrame *frame = session.selectedFrame;
    UDDebugThread *thread = session.selectedThread;
    if (!frame) return thread.stopReason ? [NSString stringWithFormat:@"Paused (%@)", thread.stopReason] : @"Paused";
    NSMutableString *status = [NSMutableString stringWithFormat:@"%@ › %@", thread.name, frame.name];
    if (frame.path) [status appendFormat:@" — %@:%ld", frame.path.lastPathComponent, (long)frame.line];
    if (thread.stopReason && thread.stopDescription) [status appendFormat:@" (%@: %@)", thread.stopReason, thread.stopDescription];
    else if (thread.stopReason) [status appendFormat:@" (%@)", thread.stopReason];
    return status;
}

// ---------------------------------------------------------------------------
// MARK: - Actions
// ---------------------------------------------------------------------------

/// With sel_isEqual: on GNUstep's runtime selectors are typed, and one made
/// elsewhere (a menu item's, from its XIB) need not be this file's pointer.
- (BOOL)canPerformAction:(SEL)action {
    UDDebugSession *session = _session;
    if (sel_isEqual(action, @selector(continueOrPause:))) return session.canContinue || session.canPause;
    if (sel_isEqual(action, @selector(stepOver:)) || sel_isEqual(action, @selector(stepInto:)) ||
        sel_isEqual(action, @selector(stepOut:))) return session.canStep;
    if (sel_isEqual(action, @selector(stepBack:)) || sel_isEqual(action, @selector(reverseContinue:))) return session.canStepBack;
    if (sel_isEqual(action, @selector(stop:))) return session.canStop;
    return NO;
}

- (IBAction)continueOrPause:(id)sender {
    if (_session.canPause) [_session pause];
    else [_session continueExecution];
}

- (IBAction)stepOver:(id)sender { [_session stepOver]; }
- (IBAction)stepInto:(id)sender { [_session stepInto]; }
- (IBAction)stepOut:(id)sender  { [_session stepOut]; }
- (IBAction)stepBack:(id)sender { [_session stepBack]; }
- (IBAction)reverseContinue:(id)sender { [_session reverseContinue]; }
- (IBAction)stop:(id)sender     { [_session stop]; }

- (IBAction)chooseProcess:(id)sender {
    UDDebugSession *session = [sender respondsToSelector:@selector(selectedItem)] ? [[sender selectedItem] representedObject] : nil;
    if (![session isKindOfClass:[UDDebugSession class]]) return;
    if (_breakpoints) _breakpoints.focusedSession = session;
    else self.session = session;
}

- (IBAction)stopProcess:(id)sender {
    UDDebugSession *session = [sender respondsToSelector:@selector(representedObject)] ? [sender representedObject] : nil;
    if ([session isKindOfClass:[UDDebugSession class]]) [session stop];
}

@end
