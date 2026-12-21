/*---------------------------------------------------------------------------------------------
 *  UDDebugNavigatorViewController.h
 *
 *  Xcode's debug navigator: each running session (a process), its
 *  threads, each with its call stack when stopped,
 *
 *    ▼ hello   PID 4120
 *      ▼ Thread 1  main   (breakpoint)
 *          0  level1   script.script:12
 *          1  main     script.script:7
 *      ▶ Thread 2  worker
 *    ▼ Desk
 *      ▶ Thread 1  page
 *
 *  Choosing a frame focuses its session (the store's focusedSession) and
 *  selects the frame in it, which has its file shown (the session's
 *  delegate) and its variables loaded; choosing a process focuses it. A
 *  stopped thread's frames load when it is expanded.
 *
 *  Laid out in UDDebugNavigator.xib. A host puts its view in its navigator
 *  and gives it the store.
 *--------------------------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>
#import "UDDebugSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDDebugNavigatorViewController : NSViewController <NSOutlineViewDataSource, NSOutlineViewDelegate>

- (instancetype)init;

/// The store whose sessions it lists.
@property (nonatomic, strong, nullable) UDBreakpointStore *breakpoints;

/// Sessions (UDDebugSession), under them threads (UDDebugThread), under
/// those frames (UDDebugStackFrame).
@property (nonatomic, weak, readonly) IBOutlet NSOutlineView *outlineView;

@end

NS_ASSUME_NONNULL_END
