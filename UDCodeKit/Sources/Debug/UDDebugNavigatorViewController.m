/*---------------------------------------------------------------------------------------------
 *  UDDebugNavigatorViewController.m
 *--------------------------------------------------------------------------------------------*/

#import "UDDebugNavigatorViewController.h"

@interface UDDebugNavigatorViewController ()
@property (nonatomic, weak) IBOutlet NSOutlineView *outlineView;
@end

@implementation UDDebugNavigatorViewController {
    BOOL _reloading;                            // selecting the focused frame: not a choice
    NSArray<UDDebugSession *> *_observed;       // the running sessions, as listed
}

- (instancetype)init {
    return [super initWithNibName:@"UDDebugNavigator" bundle:[NSBundle bundleForClass:[UDDebugNavigatorViewController class]]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setBreakpoints:(UDBreakpointStore *)breakpoints {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    if (_breakpoints) [center removeObserver:self name:UDBreakpointStoreDidChangeSessionsNotification object:_breakpoints];
    _breakpoints = breakpoints;
    if (breakpoints) {
        [center addObserver:self selector:@selector(_sessionsDidChange:)
                       name:UDBreakpointStoreDidChangeSessionsNotification object:breakpoints];
    }
    (void)self.view;
    [self _sessionsDidChange:nil];
}

/// Every running session observed, and listed again.
- (void)_sessionsDidChange:(NSNotification *)note {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    for (UDDebugSession *session in _observed) [center removeObserver:self name:nil object:session];
    _observed = _breakpoints.sessions ?: @[];
    for (UDDebugSession *session in _observed) {
        [center addObserver:self selector:@selector(_sessionDidChange:)
                       name:UDDebugSessionDidChangeThreadsNotification object:session];
        [center addObserver:self selector:@selector(_sessionDidChange:)
                       name:UDDebugSessionDidSelectFrameNotification object:session];
        [center addObserver:self selector:@selector(_sessionDidChange:)
                       name:UDDebugSessionDidChangeStateNotification object:session];
    }
    [self _reload];
}

- (void)_sessionDidChange:(NSNotification *)note {
    [self _reload];
}

/// The processes and their threads again; the stopped threads' stacks open,
/// the focused session's frame (or the session) selected.
- (void)_reload {
    _reloading = YES;
    [_outlineView reloadData];
    for (UDDebugSession *session in _observed) {
        [_outlineView expandItem:session];
        for (UDDebugThread *thread in session.threads) {
            if (thread.frames.count && (thread.stopped || thread == session.selectedThread)) [_outlineView expandItem:thread];
        }
    }
    UDDebugSession *focused = _breakpoints.focusedSession;
    id selected = focused.selectedFrame ?: focused;
    NSInteger row = selected ? [_outlineView rowForItem:selected] : -1;
    if (row >= 0) {
        [_outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    } else {
        [_outlineView deselectAll:nil];
    }
    _reloading = NO;
}

/// The session a thread is of.
- (UDDebugSession *)_sessionOfThread:(UDDebugThread *)thread {
    for (UDDebugSession *session in _observed) if ([session.threads containsObject:thread]) return session;
    return nil;
}

// ---------------------------------------------------------------------------
// MARK: - NSOutlineViewDataSource
// ---------------------------------------------------------------------------

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    if (item == nil) return (NSInteger)_observed.count;
    if ([item isKindOfClass:[UDDebugSession class]]) return (NSInteger)((UDDebugSession *)item).threads.count;
    if ([item isKindOfClass:[UDDebugThread class]]) return (NSInteger)((UDDebugThread *)item).frames.count;
    return 0;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    if (item == nil) return _observed[(NSUInteger)index];
    if ([item isKindOfClass:[UDDebugSession class]]) return ((UDDebugSession *)item).threads[(NSUInteger)index];
    return ((UDDebugThread *)item).frames[(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    if ([item isKindOfClass:[UDDebugSession class]]) return YES;
    return [item isKindOfClass:[UDDebugThread class]] && ((UDDebugThread *)item).stopped;
}

// A cell-based outline, as the issues navigator's (gnustep-patches#26).
- (id)outlineView:(NSOutlineView *)outlineView objectValueForTableColumn:(NSTableColumn *)tableColumn byItem:(id)item {
    if ([item isKindOfClass:[UDDebugSession class]]) {
        UDDebugSession *session = item;
        return session.processID ? [NSString stringWithFormat:@"%@   PID %d", session.name, (int)session.processID] : session.name;
    }
    if ([item isKindOfClass:[UDDebugThread class]]) {
        UDDebugThread *thread = item;
        NSString *title = [NSString stringWithFormat:@"Thread %ld  %@", (long)thread.threadID, thread.name];
        return thread.stopReason ? [title stringByAppendingFormat:@"   (%@)", thread.stopReason] : title;
    }
    UDDebugStackFrame *frame = item;
    NSUInteger depth = [frame.thread.frames indexOfObject:frame];
    NSString *title = [NSString stringWithFormat:@"%lu  %@", (unsigned long)depth, frame.name];
    return frame.path ? [title stringByAppendingFormat:@"   %@:%ld", frame.path.lastPathComponent, (long)frame.line] : title;
}

// ---------------------------------------------------------------------------
// MARK: - NSOutlineViewDelegate
// ---------------------------------------------------------------------------

/// Processes and threads bold; a frame without a source (the adapter's own) grey.
- (void)outlineView:(NSOutlineView *)outlineView willDisplayCell:(id)cell
     forTableColumn:(NSTableColumn *)tableColumn item:(id)item {
    if (![cell isKindOfClass:[NSTextFieldCell class]]) return;
    NSTextFieldCell *text = cell;
    BOOL frame = [item isKindOfClass:[UDDebugStackFrame class]];
    text.font = frame ? [NSFont systemFontOfSize:NSFont.smallSystemFontSize]
                      : [NSFont boldSystemFontOfSize:NSFont.smallSystemFontSize];
    text.textColor = (frame && !((UDDebugStackFrame *)item).path) ? [NSColor secondaryLabelColor] : [NSColor labelColor];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldSelectItem:(id)item {
    return [item isKindOfClass:[UDDebugStackFrame class]] || [item isKindOfClass:[UDDebugSession class]];
}

/// A stopped thread opened: its frames, when not loaded.
- (void)outlineViewItemWillExpand:(NSNotification *)note {
    UDDebugThread *thread = note.userInfo[@"NSObject"];
    if ([thread isKindOfClass:[UDDebugThread class]] && !thread.frames) [[self _sessionOfThread:thread] loadFramesOfThread:thread];
}

/// A process chosen: focused; a frame: its session focused, the frame selected in it.
- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    if (_reloading) return;
    NSInteger row = _outlineView.selectedRow;
    id item = row >= 0 ? [_outlineView itemAtRow:row] : nil;
    if ([item isKindOfClass:[UDDebugSession class]]) {
        _breakpoints.focusedSession = item;
    } else if ([item isKindOfClass:[UDDebugStackFrame class]]) {
        UDDebugSession *session = [self _sessionOfThread:((UDDebugStackFrame *)item).thread];
        _breakpoints.focusedSession = session;
        if (item != session.selectedFrame) [session selectFrame:item];
    }
}

@end
