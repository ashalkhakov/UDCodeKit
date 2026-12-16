/*---------------------------------------------------------------------------------------------
 *  UDDiagnosticTextView.m
 *
 *  Diagnostic data is read from the UDTextModel decoration layers instead of a
 *  local cache.  Two decoration owners are rendered as pill-shaped inline labels:
 *    • UDLSPDiagnosticDecorationOwner  ("lsp.diagnostic") — from the LSP server
 *    • UDParseErrorDecorationOwner     ("ts.error")        — from Tree-sitter
 *  All appear as pill-shaped inline labels at the end of the affected line,
 *  similar to how Xcode shows inline compiler / clang-tidy diagnostics.
 *--------------------------------------------------------------------------------------------*/

#import "UDDiagnosticTextView.h"
#import "UDBreakpointStore.h"
#import <objc/runtime.h>
#import "UDCompletionListController.h"
#import "UDPlaceholderHighlighter.h"
#import "UDHoverViewController.h"
#import "UDCodeEditorLayoutManager.h"
#import "UDLinkDetector.h"

// Horizontal gap between the end of line content and the label.
static const CGFloat    kLabelGap          = 12.0;
// Maximum message characters displayed before truncation with "…".
// (A label is as wide as its message in its font: measured, not estimated
// per character, which on GNUstep's wider fonts cut "Missing ;" short.)
static const NSUInteger kMaxLabelChars     = 60;
// Fixed label height.
static const CGFloat    kLabelHeight       = 16.0;
// Corner radius of the pill shape.
static const CGFloat    kLabelCornerRadius = 3.0;
// Font size of the inline label text.
static const CGFloat    kLabelFontSize     = 10.5;

static NSFont *UDDiagnosticLabelFont(void) {
    return [NSFont userFixedPitchFontOfSize:kLabelFontSize];
}

// Inside an opened issue's box, around its message.
static const CGFloat kAnnotationPadding = 4.0;

/// An opened issue's message, as its box shows it: wrapped, in the label's
/// font, white.
static NSAttributedString *UDAnnotationText(NSString *message) {
    NSMutableParagraphStyle *wrapping = [[NSMutableParagraphStyle alloc] init];
    wrapping.lineBreakMode = NSLineBreakByWordWrapping;
    return [[NSAttributedString alloc] initWithString:message attributes:@{
        NSFontAttributeName: UDDiagnosticLabelFont(),
        NSForegroundColorAttributeName: [NSColor whiteColor],
        NSParagraphStyleAttributeName: wrapping,
    }];
}

/// Its height wrapped to @a width, as a layout manager lays it out (on
/// both systems alike).
static CGFloat UDWrappedHeight(NSAttributedString *text, CGFloat width) {
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:text];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(MAX(width, 20.0), 1.0e7)];
    container.lineFragmentPadding = 0;
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    (void)[layout glyphRangeForTextContainer:container];
    return ceil(NSHeight([layout usedRectForTextContainer:container]));
}

/// A label's width: its message's, in its font, and its padding.
static CGFloat UDDiagnosticLabelWidth(NSString *message) {
    return ceil([message sizeWithAttributes:@{ NSFontAttributeName: UDDiagnosticLabelFont() }].width) + 10.0;
}

// ---------------------------------------------------------------------------

/// Returns YES if the decoration node represents any inline diagnostic that
/// should be rendered as a pill label (LSP, TreeSitter).
static inline BOOL IsDiagnosticNode(UDIntervalNode *node) {
    return [node.owner isEqualToString:UDLSPDiagnosticDecorationOwner]
        || [node.owner isEqualToString:UDParseErrorDecorationOwner];
}

/// Returns the pill background colour for a diagnostic node, keyed by className.
static NSColor *PillColorForNode(UDIntervalNode *node) {
    NSString *cls = node.options.className;
    // LSP warnings and TreeSitter MISSING → amber
    if ([cls isEqualToString:@"lsp.warning"] || [cls isEqualToString:@"ts.missing"]) {
        return [NSColor colorWithRed:0.70 green:0.55 blue:0.00 alpha:0.85];
    }
    // TreeSitter ERROR → orange-red (distinct from LSP errors)
    if ([cls isEqualToString:@"ts.error"]) {
        return [NSColor colorWithRed:0.85 green:0.40 blue:0.00 alpha:0.85];
    }
    // LSP information → blue
    if ([cls isEqualToString:@"lsp.info"]) {
        return [NSColor colorWithRed:0.20 green:0.45 blue:0.85 alpha:0.85];
    }
    // LSP errors and any unknown → red
    return [NSColor colorWithRed:0.80 green:0.12 blue:0.12 alpha:0.85];
}

// What AppKit and GNUstep's AppKit both have stand in for the newer names
// GNUstep has not (glyphIndexForCharacterAtIndex:, the NSCompositing-
// Operation names).
static NSUInteger UDGlyphIndex(NSLayoutManager *lm, NSUInteger charIndex) {
    return [lm glyphRangeForCharacterRange:NSMakeRange(charIndex, 1) actualCharacterRange:NULL].location;
}
#ifdef __APPLE__
#define UDCompositeSourceOver NSCompositingOperationSourceOver
#else
#define UDCompositeSourceOver NSCompositeSourceOver
#endif

@interface UDDiagnosticTextView () <NSLayoutManagerDelegate>
/// Character offset of the cursor position from the last selection-change
/// notification; used to look up the previous line rect so only that rect
/// is invalidated when the cursor moves to a different line.
@property (nonatomic) NSUInteger lastCursorCharOffset;
/// Whether lastCursorCharOffset has been set yet.
@property (nonatomic) BOOL       hasLastCursorCharOffset;
/// Where the mouse rests (waiting out hoverDelay), and the word the
/// delegate was last asked about (NSNotFound: none).
@property (nonatomic) NSUInteger hoverIndex;
@property (nonatomic) NSPoint    hoverPoint;
@property (nonatomic) NSRange    hoverWordRange;
#ifdef __APPLE__
@property (nonatomic, strong, nullable) NSTrackingArea *hoverTrackingArea;
#endif
/// A diagnostic label's whole message, when the mouse rests on the label.
@property (nonatomic, strong, nullable) UDHoverViewController *labelHover;
@property (nonatomic, strong, nullable) UDIntervalNode *labelHoverNode;   // its, or the one waited on
/// The hover messages of the decorations the mouse rests on (a link's).
@property (nonatomic, strong, nullable) UDHoverViewController *decorationHover;
/// The completions showing, and the word they complete.
@property (nonatomic, strong, nullable) UDCompletionListController *completionList;
@property (nonatomic) NSRange completionRange;
@end




// ---------------------------------------------------------------------------

@implementation UDDiagnosticTextView {
    NSDictionary<NSNumber *, NSNumber *> *_viewZones;
    NSMutableSet<NSString *> *_openedDiagnostics;   // the issues shown whole under their lines, by node identifier
    CGFloat _annotationWidth;                       // the width their boxes were laid out for
    NSMutableDictionary<NSString *, NSArray *> *_viewDecorationStyles;   // owner: @[ color, @(wholeLine) ]
#ifndef __APPLE__
    NSTrackingRectTag _hoverTrackingTag;
#endif
}

@dynamic delegate; // tells the compiler to use NSTextView's existing delegate ivar

// ---------------------------------------------------------------------------
// MARK: - Init / dealloc
// ---------------------------------------------------------------------------

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) [self _commonInit];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) [self _commonInit];
    return self;
}

- (void)_commonInit {
    // Replace the default NSLayoutManager with our optimised subclass BEFORE
    // anything else touches it.  This installs allowsNonContiguousLayout and
    // backgroundLayoutEnabled so that subsequent calls to
    // -glyphRangeForBoundingRect:inTextContainer: (e.g. from the gutter view)
    // only lay out the requested area instead of the full document.
    [self _replaceLayoutManager];
    
    self.allowsUndo = NO; // UDTextModel owns undo via NSUndoManager

    self.layoutManager.delegate = self;
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(_selectionDidChange:)
               name:NSTextViewDidChangeSelectionNotification
             object:self];
    _hoverDelay = 0.5;
    _hoverWordRange = NSMakeRange(NSNotFound, 0);
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// ---------------------------------------------------------------------------
// MARK: - Key event handling (OpenStep/GNUstep-compatible NSResponder override)
// ---------------------------------------------------------------------------

/// Primary keyboard dispatch for the editor.  This override replaces the
/// NSEvent local monitor that was previously used, making the code portable
/// to GNUstep which does not implement +addLocalMonitorForEventsMatchingMask:.
///
/// The auto-indenter is given first crack at every key event.  It handles:
///   Return / KP-Return  — smart auto-indentation
///   Shift-Tab           — de-indent
///   Single printable char (no Cmd/Ctrl/Option) — electric-pair + language handler
///
/// If the auto-indenter does not consume the event, Option+Arrow keys are
/// dispatched to the structured navigator, and everything else falls through
/// to -[super keyDown:] for NSTextView's normal key-binding pipeline.
- (void)keyDown:(NSEvent *)event {
    [self _endHover];
    [self _acceptMouseMoved];
    [_linkDetector activateLinkAtIndex:NSNotFound];     // ⌘ and a key: not the link's
    // The completion list's keys (arrows, Return, Tab, Escape) are its.
    if ([self.completionList handleKeyEvent:event]) return;

    // Tab and Shift-Tab go from placeholder to placeholder, when there are any.
    NSString *keys = event.charactersIgnoringModifiers;
    unichar key = keys.length ? [keys characterAtIndex:0] : 0;
    NSEventModifierFlags flags = event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
    if (flags == 0 && (key == '\t' || key == 0x19)) {
        BOOL back = key == 0x19 || (event.modifierFlags & NSEventModifierFlagShift);
        if ([self selectPlaceholderForward:!back]) return;
    }
    // 1. Smart key handling (indentation, electric pairs, language-specific).
    // It edits the model itself; the delegate hears of what was typed as it
    // would have from NSTextView (-textView:shouldChangeTextInRange:…, then
    // NSTextDidChangeNotification), so what follows typing ('(' showing a
    // function's parameters, the document's change count) still does.
    NSRange typedRange = self.selectedRange;
    NSString *typed = event.characters;
    if (self.isEditable && [_autoIndenter handleKeyEvent:event]) {
        if (typed.length > 0) {
            id delegate = self.delegate;
            if ([delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementString:)]) {
                [delegate textView:self shouldChangeTextInRange:typedRange replacementString:typed];
            }
            [self didChangeText];
        }
        return;
    }

    // 2. Option + Arrow: tree-structured navigation.
    NSEventModifierFlags mods =
        event.modifierFlags & (NSEventModifierFlagCommand |
                               NSEventModifierFlagControl |
                               NSEventModifierFlagOption  |
                               NSEventModifierFlagShift);
    if (_structuredNavigator &&
            (mods & NSEventModifierFlagOption) &&
            !(mods & (NSEventModifierFlagCommand | NSEventModifierFlagControl))) {
        NSString *arrows = event.charactersIgnoringModifiers;      // not key codes: the Mac's
        switch (arrows.length ? [arrows characterAtIndex:0] : 0) {
            case NSUpArrowFunctionKey:
                [_structuredNavigator moveToParent];      return;
            case NSDownArrowFunctionKey:
                [_structuredNavigator moveToFirstChild];  return;
            case NSLeftArrowFunctionKey:
                [_structuredNavigator moveToPrevSibling]; return;
            case NSRightArrowFunctionKey:
                [_structuredNavigator moveToNextSibling]; return;
        }
    }

    unichar ch = [event.characters length] ? [event.characters characterAtIndex:0] : 0;
    if (ch == 27) { // 27 == ESC in ASCII, no Carbon dependency
        [NSApp sendAction:@selector(complete:) to:nil from:self];
    } else {
        [super keyDown:event];
    }

}

// ---------------------------------------------------------------------------
// MARK: - Layout manager setup
// ---------------------------------------------------------------------------

/// Replaces the NSTextView's default NSLayoutManager with a
/// UDCodeEditorLayoutManager.  Must be called before any text-storage or
/// gutter code has a chance to touch the layout manager.
- (void)_replaceLayoutManager {
    NSLayoutManager *oldLM = self.layoutManager;
    if ([oldLM isKindOfClass:[UDCodeEditorLayoutManager class]]) return;

    NSTextStorage *ts = oldLM.textStorage;

    UDCodeEditorLayoutManager *newLM = [[UDCodeEditorLayoutManager alloc] init];

    // Move all text containers from the old manager to the new one.
    // (NSTextView normally has exactly one text container.)
    NSArray<NSTextContainer *> *containers = [oldLM.textContainers copy];
    for (NSUInteger i = 0; i < containers.count; i++) {
        [oldLM removeTextContainerAtIndex:0];
        [newLM addTextContainer:containers[i]];
    }

    // Swap the layout managers inside the shared text storage.
    [ts addLayoutManager:newLM];
    [ts removeLayoutManager:oldLM];
    // self.layoutManager now returns newLM via the text container reference.
}

// ---------------------------------------------------------------------------
// MARK: - Selection change → invalidate current-line highlight
// ---------------------------------------------------------------------------

/// The line-fragment rect (in view coordinates) of the line that contains
/// charOffset, or NSZeroRect if unavailable.
- (NSRect)_lineRectAtCharOffset:(NSUInteger)charOffset {
    NSLayoutManager *lm = self.layoutManager;
    NSUInteger len = self.string.length;
    if (lm == nil || len == 0) return NSZeroRect;
    NSUInteger safe = (charOffset < len) ? charOffset : len - 1;
    NSUInteger gi   = UDGlyphIndex(lm, safe);
    NSRange    er;
    NSRect     r  = [lm lineFragmentRectForGlyphAtIndex:gi effectiveRange:&er];
    if (NSIsEmptyRect(r)) return NSZeroRect;
    NSPoint origin = self.textContainerOrigin;
    r.origin.y += origin.y;
    r.origin.x  = 0;
    r.size.width = self.bounds.size.width;
    return r;
}

- (void)_selectionDidChange:(NSNotification *)note {
    // The cursors follow every move of a single caret: on GNUstep typing,
    // deleting and the arrows move it through -setSelectedRange:, which
    // never reaches -setSelectedRanges:affinity:stillSelecting:, and Return
    // (the auto-indenter's, through the cursors) went in where the caret
    // had been before.
    if (_cursorsController && _cursorsController.selections.count <= 1) {
        [self _syncSelectionsToController];
    }

    NSLayoutManager *lm = self.layoutManager;
    if (!lm) return;

    NSUInteger len = self.string.length;

    // Character offset of the cursor (insertion point) in the new selection.
    NSRange sel = self.selectedRange;
    NSUInteger cursorOffset = sel.location < len ? sel.location : (len > 0 ? len - 1 : 0);

    // Invalidate only the old current-line rect (so it loses its highlight).
    if (_hasLastCursorCharOffset && _lastCursorCharOffset != cursorOffset) {
        NSRect oldRect = [self _lineRectAtCharOffset:_lastCursorCharOffset];
        if (!NSIsEmptyRect(oldRect)) {
            [self setNeedsDisplayInRect:oldRect];
        }
    }

    // Invalidate the new current-line rect.
    NSRect newRect = [self _lineRectAtCharOffset:cursorOffset];
    if (!NSIsEmptyRect(newRect)) {
        [self setNeedsDisplayInRect:newRect];
    }

    _lastCursorCharOffset    = cursorOffset;
    _hasLastCursorCharOffset = YES;
}

// ---------------------------------------------------------------------------
// MARK: - NSLayoutManagerDelegate — widen line fragments for diagnostic labels
// ---------------------------------------------------------------------------

- (BOOL)layoutManager:(NSLayoutManager *)layoutManager
    shouldSetLineFragmentRect:(inout NSRect *)lineFragmentRect
          lineFragmentUsedRect:(inout NSRect *)lineFragmentUsedRect
               baselineOffset:(inout CGFloat *)baselineOffset
              inTextContainer:(NSTextContainer *)textContainer
               forGlyphRange:(NSRange)glyphRange {

    UDTextModel *model = _textModel;
    if (!model) return NO;

    NSRange charRange =
        [layoutManager characterRangeForGlyphRange:glyphRange actualGlyphRange:nil];
    if (charRange.length == 0) return NO;

    // This view's blank space: above the first line (the text moves down),
    // after a line's last fragment.
    CGFloat above = 0, after = 0;
    [self _viewZonesOfFragmentCharacters:charRange above:&above after:&after];
    if (above > 0) {
        lineFragmentRect->size.height += above;
        lineFragmentUsedRect->origin.y += above;
        *baselineOffset += above;
    }
    if (after > 0) lineFragmentRect->size.height += after;
    CGFloat annotations = [self _annotationHeightOfFragmentCharacters:charRange];
    if (annotations > 0) lineFragmentRect->size.height += annotations;
    BOOL zoned = above > 0 || after > 0 || annotations > 0;

    NSArray<UDIntervalNode *> *nodes =
        [model decorationNodesInOffsetRange:(NSInteger)charRange.location
                                        end:(NSInteger)NSMaxRange(charRange)];

    BOOL labelled = NO;
    for (UDIntervalNode *node in nodes) {
        if (!IsDiagnosticNode(node)) continue;
        NSString *msg = [self _truncatedMessage:node.options.userInfo];
        lineFragmentUsedRect->size.width += kLabelGap + UDDiagnosticLabelWidth(msg);
        labelled = YES;
    }
    return labelled || zoned;
}

// ---------------------------------------------------------------------------
// MARK: - View zones, and decorations of this view's own
// ---------------------------------------------------------------------------

static inline BOOL UDIsLineBreak(unichar c) { return c == '\n' || c == '\r'; }

/// The view zones of the line fragment of @a charRange: above it (the first
/// line's), after it (when it ends its line). The text's empty last line has
/// no fragment of its own; its zone goes after the line before.
- (void)_viewZonesOfFragmentCharacters:(NSRange)charRange above:(CGFloat *)above after:(CGFloat *)after {
    *above = *after = 0;
    if (_viewZones.count == 0 || !_textModel || charRange.length == 0) return;
    NSString *string = self.textStorage.string;
    NSUInteger length = string.length, end = NSMaxRange(charRange);
    if (charRange.location == 0) *above = [_viewZones[@0] doubleValue];
    BOOL endsLine = end >= length || UDIsLineBreak([string characterAtIndex:end - 1]);
    if (!endsLine) return;
    NSInteger line = [_textModel getPositionAt:(NSInteger)charRange.location].line;
    *after = [_viewZones[@(line)] doubleValue];
    if (end >= length && UDIsLineBreak([string characterAtIndex:length - 1])) *after += [_viewZones[@(line + 1)] doubleValue];
}

- (NSDictionary<NSNumber *, NSNumber *> *)viewZones {
    return _viewZones ?: @{};
}

- (void)setViewZones:(NSDictionary<NSNumber *, NSNumber *> *)viewZones {
    if ([viewZones isEqualToDictionary:self.viewZones]) return;
    _viewZones = [viewZones copy];
    NSUInteger length = self.textStorage.length;
    if (length > 0) [self.layoutManager invalidateLayoutForCharacterRange:NSMakeRange(0, length) actualCharacterRange:NULL];
    [self setNeedsDisplay:YES];
}

- (NSRect)textRectOfLineFragmentForGlyphAtIndex:(NSUInteger)glyphIndex {
    NSLayoutManager *lm = self.layoutManager;
    NSRange glyphs;
    NSRect rect = [lm lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:&glyphs];
    NSRange chars = [lm characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    CGFloat above = 0, after = 0;
    [self _viewZonesOfFragmentCharacters:chars above:&above after:&after];
    CGFloat annotations = [self _annotationHeightOfFragmentCharacters:chars];
    rect.origin.y += above;
    rect.size.height = MAX(0.0, NSHeight(rect) - above - after - annotations);
    return rect;
}

// ---------------------------------------------------------------------------
// MARK: - Opened issues (Xcode's expanded annotations)
// ---------------------------------------------------------------------------

/// The issues of the line @a charRange ends, when it ends one, that are
/// shown whole under it.
- (NSArray<UDIntervalNode *> *)_openedDiagnosticsOfFragmentCharacters:(NSRange)charRange {
    if (_openedDiagnostics.count == 0 || !_textModel || charRange.length == 0) return @[];
    NSString *string = self.textStorage.string;
    NSUInteger end = NSMaxRange(charRange);
    if (end < string.length && !UDIsLineBreak([string characterAtIndex:end - 1])) return @[];
    NSRange line = [string lineRangeForRange:NSMakeRange(charRange.location, 0)];
    NSMutableArray<UDIntervalNode *> *opened = [NSMutableArray array];
    for (UDIntervalNode *node in [_textModel decorationNodesInOffsetRange:(NSInteger)line.location end:(NSInteger)NSMaxRange(line)]) {
        if (IsDiagnosticNode(node) && node.identifier && [_openedDiagnostics containsObject:node.identifier]
            && node.start >= (NSInteger)line.location) {
            [opened addObject:node];
        }
    }
    return opened;
}

/// Where opened issues' boxes start, from the text's left.
- (CGFloat)_annotationLeft {
    return self.textContainerOrigin.x + self.textContainer.lineFragmentPadding;
}

/// Their width: the visible text's, less a margin at the right.
- (CGFloat)_annotationBoxWidth {
    NSRect visible = self.visibleRect;
    CGFloat right = NSIsEmptyRect(visible) ? NSWidth(self.bounds) : NSMaxX(visible);
    return MAX(120.0, right - [self _annotationLeft] - 8.0);
}

- (NSString *)_messageOfNode:(UDIntervalNode *)node {
    return [node.options.userInfo isKindOfClass:[NSString class]] ? node.options.userInfo : @"";
}

- (CGFloat)_annotationHeightOfNode:(UDIntervalNode *)node {
    CGFloat text = UDWrappedHeight(UDAnnotationText([self _messageOfNode:node]),
                                   [self _annotationBoxWidth] - 2 * kAnnotationPadding);
    return text + 2 * kAnnotationPadding + 2.0;
}

/// The space the opened issues take under the line the fragment ends.
- (CGFloat)_annotationHeightOfFragmentCharacters:(NSRange)charRange {
    CGFloat height = 0;
    for (UDIntervalNode *node in [self _openedDiagnosticsOfFragmentCharacters:charRange]) {
        height += [self _annotationHeightOfNode:node];
    }
    return height;
}

- (BOOL)isDiagnosticOpened:(UDIntervalNode *)node {
    return node.identifier && [_openedDiagnostics containsObject:node.identifier];
}

/// @a node's whole message shown under its line, or no longer: its line laid
/// out again.
- (void)toggleOpenedDiagnostic:(UDIntervalNode *)node {
    if (!node.identifier) return;
    if (!_openedDiagnostics) {
        _openedDiagnostics = [NSMutableSet set];
        NSClipView *clip = self.enclosingScrollView.contentView;
        if (clip) {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_clipViewFrameDidChange:)
                                                         name:NSViewFrameDidChangeNotification object:clip];
        }
    }
    if ([_openedDiagnostics containsObject:node.identifier]) [_openedDiagnostics removeObject:node.identifier];
    else [_openedDiagnostics addObject:node.identifier];
    _annotationWidth = [self _annotationBoxWidth];
    NSString *string = self.textStorage.string;
    NSUInteger start = (NSUInteger)MAX(0LL, node.start);
    if (start > string.length) return;
    NSRange line = [string lineRangeForRange:NSMakeRange(MIN(start, string.length), 0)];
    [self.layoutManager invalidateLayoutForCharacterRange:line actualCharacterRange:NULL];
    [self setNeedsDisplay:YES];
}

/// Opened issues' boxes laid out again for a new width.
- (void)_annotationWidthMayHaveChanged {
    if (_openedDiagnostics.count == 0) return;
    CGFloat width = [self _annotationBoxWidth];
    if (fabs(width - _annotationWidth) < 1.0) return;
    _annotationWidth = width;
    NSUInteger length = self.textStorage.length;
    if (length > 0) [self.layoutManager invalidateLayoutForCharacterRange:NSMakeRange(0, length) actualCharacterRange:NULL];
    [self setNeedsDisplay:YES];
}

- (void)_clipViewFrameDidChange:(NSNotification *)note {
    if (!self.inLiveResize) [self _annotationWidthMayHaveChanged];
}

- (void)viewDidEndLiveResize {
    [super viewDidEndLiveResize];
    [self _annotationWidthMayHaveChanged];
}

/// The opened issue whose box is at @a point (in the view), or nil.
- (nullable UDIntervalNode *)_openedDiagnosticAtPoint:(NSPoint)point {
    for (NSArray *box in [self _annotationBoxesInRect:NSMakeRect(0, point.y - 1, NSWidth(self.bounds), 2)]) {
        if (NSPointInRect(point, [box[1] rectValue])) return box[0];
    }
    return nil;
}

/// The opened issues' boxes the rect's rows show: @[ node, rect ].
- (NSArray<NSArray *> *)_annotationBoxesInRect:(NSRect)rect {
    if (_openedDiagnostics.count == 0) return @[];
    NSLayoutManager *lm = self.layoutManager;
    NSRange glyphs = [self _glyphsOfRowsInRect:rect];
    NSPoint origin = self.textContainerOrigin;
    NSMutableArray<NSArray *> *boxes = [NSMutableArray array];
    for (NSUInteger glyph = glyphs.location; glyph < NSMaxRange(glyphs);) {
        NSRange fragment;
        (void)[lm lineFragmentRectForGlyphAtIndex:glyph effectiveRange:&fragment];
        if (fragment.length == 0) break;
        NSArray<UDIntervalNode *> *opened =
            [self _openedDiagnosticsOfFragmentCharacters:[lm characterRangeForGlyphRange:fragment actualGlyphRange:NULL]];
        if (opened.count) {
            CGFloat y = NSMaxY([self textRectOfLineFragmentForGlyphAtIndex:glyph]) + origin.y;
            for (UDIntervalNode *node in opened) {
                CGFloat height = [self _annotationHeightOfNode:node];
                NSRect box = NSMakeRect([self _annotationLeft], y + 1.0, [self _annotationBoxWidth], height - 2.0);
                [boxes addObject:@[ node, [NSValue valueWithRect:box] ]];
                y += height;
            }
        }
        glyph = NSMaxRange(fragment);
    }
    return boxes;
}

- (void)_drawOpenedDiagnosticsInRect:(NSRect)rect {
    for (NSArray *box in [self _annotationBoxesInRect:rect]) {
        UDIntervalNode *node = box[0];
        NSRect frame = [box[1] rectValue];
        if (!NSIntersectsRect(frame, rect)) continue;
        [PillColorForNode(node) setFill];
        [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:kLabelCornerRadius yRadius:kLabelCornerRadius] fill];
        [UDAnnotationText([self _messageOfNode:node]) drawInRect:NSInsetRect(frame, kAnnotationPadding, kAnnotationPadding - 1.0)];
    }
}

- (CGFloat)lineHeight {
    NSFont *font = self.textStorage.length ? [self.textStorage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] : nil;
    font = font ?: self.font ?: [NSFont userFixedPitchFontOfSize:13.0];
    return [self.layoutManager defaultLineHeightForFont:font];
}

- (NSDictionary<NSNumber *, NSNumber *> *)additionalLineHeights {
    NSLayoutManager *lm = self.layoutManager;
    if (!lm || !_textModel) return @{};
    (void)[lm glyphRangeForTextContainer:self.textContainer];        // all laid out
    CGFloat lineHeight = self.lineHeight;
    NSMutableDictionary<NSNumber *, NSNumber *> *heights = [NSMutableDictionary dictionary];
    NSInteger line = 0;
    CGFloat height = 0;
    NSUInteger glyphCount = lm.numberOfGlyphs;
    for (NSUInteger glyph = 0; glyph < glyphCount;) {
        NSRange glyphs;
        (void)[lm lineFragmentRectForGlyphAtIndex:glyph effectiveRange:&glyphs];
        if (glyphs.length == 0) break;
        NSInteger fragmentLine = [_textModel getPositionAt:(NSInteger)[lm characterIndexForGlyphAtIndex:glyph]].line;
        if (fragmentLine != line) {
            if (height - lineHeight > 0.5) heights[@(line)] = @(height - lineHeight);
            line = fragmentLine;
            height = 0;
        }
        height += NSHeight([self textRectOfLineFragmentForGlyphAtIndex:glyph]);
        glyph = NSMaxRange(glyphs);
    }
    if (height - lineHeight > 0.5) heights[@(line)] = @(height - lineHeight);
    return heights;
}

- (void)setBackgroundColor:(NSColor *)color wholeLine:(BOOL)wholeLine forDecorationOwner:(NSString *)owner {
    if (!_viewDecorationStyles) _viewDecorationStyles = [NSMutableDictionary dictionary];
    _viewDecorationStyles[owner] = color ? @[ color, @(wholeLine) ] : nil;
    [self setNeedsDisplay:YES];
}

/// The glyphs of the dirty rect's rows, across the whole width.
- (NSRange)_glyphsOfRowsInRect:(NSRect)rect {
    NSRect rows = NSMakeRect(0, NSMinY(rect) - self.textContainerOrigin.y,
                             self.textContainer.containerSize.width, NSHeight(rect));
    return [self.layoutManager glyphRangeForBoundingRect:rows inTextContainer:self.textContainer];
}

/// VS Code's diagonal fill, in the view zones the rect shows.
- (void)_drawViewZonesInRect:(NSRect)rect {
    if (_viewZones.count == 0) return;
    NSLayoutManager *lm = self.layoutManager;
    NSRange glyphs = [self _glyphsOfRowsInRect:rect];
    NSPoint origin = self.textContainerOrigin;
    NSColor *stripe = [NSColor colorWithCalibratedWhite:0.5 alpha:0.3];
    for (NSUInteger glyph = glyphs.location; glyph < NSMaxRange(glyphs);) {
        NSRange fragment;
        NSRect line = [lm lineFragmentRectForGlyphAtIndex:glyph effectiveRange:&fragment];
        if (fragment.length == 0) break;
        NSRect text = [self textRectOfLineFragmentForGlyphAtIndex:glyph];
        CGFloat annotations = [self _annotationHeightOfFragmentCharacters:[lm characterRangeForGlyphRange:fragment actualGlyphRange:NULL]];
        NSRect zones[2] = {
            NSMakeRect(0, NSMinY(line) + origin.y, NSWidth(self.bounds), NSMinY(text) - NSMinY(line)),
            NSMakeRect(0, NSMaxY(text) + annotations + origin.y, NSWidth(self.bounds), NSMaxY(line) - NSMaxY(text) - annotations),
        };
        for (int i = 0; i < 2; i++) {
            NSRect zone = NSIntersectionRect(zones[i], rect);
            if (NSHeight(zones[i]) < 0.5 || NSIsEmptyRect(zone)) continue;
            [NSGraphicsContext saveGraphicsState];
            NSRectClip(zone);
            [stripe setStroke];
            CGFloat top = NSMinY(zones[i]), height = NSHeight(zones[i]);
            for (CGFloat x = floor(NSMinX(zone) / 8.0) * 8.0 - height; x < NSMaxX(zone); x += 8.0) {
                [NSBezierPath strokeLineFromPoint:NSMakePoint(x, top + height) toPoint:NSMakePoint(x + height, top)];
            }
            [NSGraphicsContext restoreGraphicsState];
        }
        glyph = NSMaxRange(fragment);
    }
}

/// This view's own decorations (-setBackgroundColor:wholeLine:forDecorationOwner:).
- (void)_drawViewDecorationsInRect:(NSRect)rect {
    if (_viewDecorationStyles.count == 0 || !_textModel) return;
    NSLayoutManager *lm = self.layoutManager;
    NSString *string = self.textStorage.string;
    NSUInteger length = string.length;
    NSRange glyphs = [self _glyphsOfRowsInRect:rect];
    if (glyphs.length == 0 || length == 0) return;
    NSRange chars = [lm characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    NSPoint origin = self.textContainerOrigin;
    for (UDIntervalNode *node in [_textModel decorationNodesInOffsetRange:(NSInteger)chars.location end:(NSInteger)NSMaxRange(chars)]) {
        NSArray *style = _viewDecorationStyles[node.owner];
        if (!style) continue;
        NSUInteger start = (NSUInteger)MAX(0LL, node.start), end = MIN((NSUInteger)MAX(0LL, node.end), length);
        if (start > end || start >= length) continue;
        BOOL wholeLine = [style[1] boolValue];
        NSRange nodeChars = NSMakeRange(start, end - start);
        if (wholeLine) {
            nodeChars = [string lineRangeForRange:nodeChars];
        } else if (nodeChars.length == 0) {
            continue;
        }
        [(NSColor *)style[0] setFill];
        NSRange nodeGlyphs = [lm glyphRangeForCharacterRange:nodeChars actualCharacterRange:NULL];
        for (NSUInteger glyph = nodeGlyphs.location; glyph < NSMaxRange(nodeGlyphs);) {
            NSRange fragment;
            (void)[lm lineFragmentRectForGlyphAtIndex:glyph effectiveRange:&fragment];
            if (fragment.length == 0) break;
            NSRect text = [self textRectOfLineFragmentForGlyphAtIndex:glyph];
            NSRect fill;
            if (wholeLine) {
                fill = NSMakeRect(0, NSMinY(text) + origin.y, NSWidth(self.bounds), NSHeight(text));
            } else {
                NSRect bounds = [lm boundingRectForGlyphRange:NSIntersectionRange(nodeGlyphs, fragment) inTextContainer:self.textContainer];
                fill = NSMakeRect(NSMinX(bounds) + origin.x, NSMinY(text) + origin.y, NSWidth(bounds), NSHeight(text));
            }
            fill = NSIntersectionRect(fill, rect);
            if (!NSIsEmptyRect(fill)) NSRectFillUsingOperation(fill, UDCompositeSourceOver);
            glyph = NSMaxRange(fragment);
        }
    }
}

// ---------------------------------------------------------------------------
// MARK: - Drawing — pill labels for each diagnostic decoration
// ---------------------------------------------------------------------------

/// Where @a node's label is drawn, right of its line's text, in the view;
/// NSZeroRect when there is no room for one.
- (NSRect)_labelRectForNode:(UDIntervalNode *)node message:(NSString *)msg {
    NSLayoutManager *lm = self.layoutManager;
    NSInteger docLen = [_textModel getLength];
    NSUInteger charOffset = (NSUInteger)MAX(0LL, node.start);
    if (lm == nil || charOffset >= (NSUInteger)docLen) return NSZeroRect;
    NSRange lineGlyphs;
    NSRect usedRect = [lm lineFragmentUsedRectForGlyphAtIndex:UDGlyphIndex(lm, charOffset) effectiveRange:&lineGlyphs];
    if (NSIsEmptyRect(usedRect)) return NSZeroRect;
    NSPoint origin = self.textContainerOrigin;
    NSRect viewRect = NSOffsetRect(usedRect, origin.x, origin.y);
    CGFloat labelX = NSMaxX(viewRect) + kLabelGap;
    // After the labels of the line's diagnostics before it (by where they
    // start), not over them.
    NSRange lineChars = [lm characterRangeForGlyphRange:lineGlyphs actualGlyphRange:NULL];
    for (UDIntervalNode *other in [_textModel decorationNodesInOffsetRange:(NSInteger)lineChars.location
                                                                      end:(NSInteger)NSMaxRange(lineChars)]) {
        if (other == node || !IsDiagnosticNode(other)) continue;
        if (other.start < node.start || (other.start == node.start && [other.identifier compare:node.identifier] == NSOrderedAscending)) {
            labelX += UDDiagnosticLabelWidth([self _truncatedMessage:other.options.userInfo]) + kLabelGap;
        }
    }
    CGFloat labelY = NSMinY(viewRect) + (NSHeight(viewRect) - kLabelHeight) / 2.0;
    CGFloat labelW = MIN(UDDiagnosticLabelWidth(msg), self.bounds.size.width - labelX - 4.0);
    if (labelW < 20.0) return NSZeroRect;
    return NSMakeRect(labelX, labelY, labelW, kLabelHeight);
}

/// The diagnostic whose label is at @a point (in the view), or nil.
- (UDIntervalNode *)_diagnosticLabelNodeAtPoint:(NSPoint)point {
    NSLayoutManager *lm = self.layoutManager;
    if (lm == nil || _textModel == nil) return nil;
    NSPoint origin = self.textContainerOrigin;
    NSRect row = NSMakeRect(0, point.y - origin.y, self.textContainer.containerSize.width, 1);
    NSRange glyphs = [lm glyphRangeForBoundingRect:row inTextContainer:self.textContainer];
    if (glyphs.length == 0) return nil;
    NSRange chars = [lm characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    for (UDIntervalNode *node in [_textModel decorationNodesInOffsetRange:(NSInteger)chars.location end:(NSInteger)NSMaxRange(chars)]) {
        if (!IsDiagnosticNode(node)) continue;
        NSRect label = [self _labelRectForNode:node message:[self _truncatedMessage:node.options.userInfo]];
        if (NSPointInRect(point, label)) return node;
    }
    return nil;
}

- (void)drawViewBackgroundInRect:(NSRect)rect {
    [super drawViewBackgroundInRect:rect];
    // What shows of it: GNUstep asks for the whole view's background.
    rect = NSIntersectionRect(rect, self.visibleRect);
    if (NSIsEmptyRect(rect)) return;

    // --- This view's own: its decorations and view zones (the diff's)
    [self _drawViewDecorationsInRect:rect];
    [self _drawViewZonesInRect:rect];

    // --- The debugger's line (Xcode's green), then the current line
    [self _drawInstructionPointerLineInRect:rect];
    [self _drawCurrentLineHighlightInRect:rect];
    
    // --- Secondary Cursors
    [self _drawSecondaryCursorsInRect:rect];

    // --- Diagnostic pill labels
    UDTextModel *model = _textModel;
    if (!model) return;

    NSInteger docLen = [model getLength];
    if (docLen <= 0) return;

    NSLayoutManager *lm        = self.layoutManager;
    NSPoint          origin    = self.textContainerOrigin;

    // Only the lines the dirty rect crosses, across the whole width (a pill
    // sits right of its line's text, maybe where no glyph is).
    NSRect rows = NSMakeRect(0, NSMinY(rect) - origin.y,
                             self.textContainer.containerSize.width, NSHeight(rect));
    NSRange glyphs = [lm glyphRangeForBoundingRect:rows inTextContainer:self.textContainer];
    if (glyphs.length == 0) return;
    NSRange chars = [lm characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    NSArray<UDIntervalNode *> *nodes =
        [model decorationNodesInOffsetRange:(NSInteger)chars.location end:(NSInteger)NSMaxRange(chars)];
    NSFont          *labelFont = UDDiagnosticLabelFont();

    for (UDIntervalNode *node in nodes) {
        if (!IsDiagnosticNode(node)) continue;

        NSUInteger charOffset = (NSUInteger)MAX(0LL, node.start);
        if (charOffset >= (NSUInteger)docLen) continue;

        NSString *msg       = [self _truncatedMessage:node.options.userInfo];
        NSRect    labelRect = [self _labelRectForNode:node message:msg];
        // Not in the dirty rect's rows: not drawn now.
        if (NSIsEmptyRect(labelRect) || NSMaxY(labelRect) < NSMinY(rect) || NSMinY(labelRect) > NSMaxY(rect)) continue;
        NSColor  *bgColor   = PillColorForNode(node);

        // Draw pill background.
        NSBezierPath *pill =
            [NSBezierPath bezierPathWithRoundedRect:labelRect
                                            xRadius:kLabelCornerRadius
                                            yRadius:kLabelCornerRadius];
        [bgColor setFill];
        [pill fill];

        // Draw message text.
        NSMutableParagraphStyle *truncating = [[NSMutableParagraphStyle alloc] init];
        truncating.lineBreakMode = NSLineBreakByTruncatingTail;
        NSDictionary *attrs = @{
            NSFontAttributeName:            labelFont,
            NSForegroundColorAttributeName: [NSColor whiteColor],
            NSParagraphStyleAttributeName:  truncating,
        };
        [msg drawInRect:NSInsetRect(labelRect, 4.0, 1.0) withAttributes:attrs];
    }
    [self _drawOpenedDiagnosticsInRect:rect];
}

// ---------------------------------------------------------------------------
// MARK: - Private helpers
// ---------------------------------------------------------------------------

/// The line the debugger stands at (UDBreakpointStore's instruction pointer,
/// a decoration in the model), across the view's width, in Xcode's green.
- (void)_drawInstructionPointerLineInRect:(NSRect)rect {
    NSLayoutManager *lm = self.layoutManager;
    if (!lm || !_textModel) return;
    for (UDIntervalNode *node in [_textModel decorationNodesForOwner:UDInstructionPointerDecorationOwner]) {
        NSUInteger glyphIdx = UDGlyphIndex(lm, (NSUInteger)MAX(0LL, node.start));
        if (glyphIdx == NSNotFound) continue;
        NSRect lineRect = [self textRectOfLineFragmentForGlyphAtIndex:glyphIdx];
        lineRect.origin.y += self.textContainerOrigin.y;
        lineRect.origin.x = 0;
        lineRect.size.width = NSWidth(self.bounds);
        if (!NSIntersectsRect(lineRect, rect)) continue;
        [[NSColor colorWithCalibratedRed:0.33 green:0.68 blue:0.31 alpha:0.22] setFill];
        NSRectFillUsingOperation(NSIntersectionRect(lineRect, rect), UDCompositeSourceOver);
    }
}

/// Draws a full-width background highlight behind the line that contains the
/// insertion point.  Called from drawViewBackgroundInRect: before diagnostic
/// pills so the pills remain visible on top.
- (void)_drawCurrentLineHighlightInRect:(NSRect)rect {
    NSLayoutManager *lm  = self.layoutManager;
    NSString        *str = self.string;
    if (!lm || str.length == 0) return;

    NSRange    sel      = self.selectedRange;
    NSUInteger charIdx  = (sel.location < str.length) ? sel.location
                                                       : str.length - 1;

    NSUInteger glyphIdx = UDGlyphIndex(lm, charIdx);
    if (glyphIdx == NSNotFound) return;

    NSRect lineRect = [self textRectOfLineFragmentForGlyphAtIndex:glyphIdx];
    if (NSIsEmptyRect(lineRect)) return;

    // Translate to view coordinates and stretch to full view width.
    NSPoint origin  = self.textContainerOrigin;
    lineRect.origin.y += origin.y;
    lineRect.origin.x  = 0;
    lineRect.size.width = self.bounds.size.width;

    if (!NSIntersectsRect(lineRect, rect)) return;

    // A very subtle highlight that looks good in both light and dark mode.
    // We use a semi-transparent mid-gray; on a white bg this produces a soft
    // warm-gray band, and on a dark bg it produces a slightly brighter band.
    [[NSColor colorWithWhite:0.5 alpha:0.10] setFill];
    NSRectFillUsingOperation(NSIntersectionRect(lineRect, rect),
                             UDCompositeSourceOver);
}

/// Returns the diagnostic message from a decoration's @c userInfo value,
/// truncated to @c kMaxLabelChars characters.
///
/// @c userInfo is set by @c UDLSPCoordinator to the @c NSString diagnostic
/// message.  Any other type (or nil) is treated as an empty string.
- (NSString *)_truncatedMessage:(nullable id)userInfo {
    NSString *msg = [userInfo isKindOfClass:[NSString class]] ? (NSString *)userInfo : @"";
    if (msg.length > kMaxLabelChars) {
        msg = [[msg substringToIndex:kMaxLabelChars] stringByAppendingString:@"…"];
    }
    return msg;
}

// MARK: - NSTextInputClient overrides for multi-cursor

// Typing reaches -insertText:replacementRange: (GNUstep's -insertText:
// comes here too, as AppKit's does); it goes to the cursors when there are
// several.
- (void)insertText:(id)string replacementRange:(NSRange)replacementRange {
    // Single cursor: let the standard NSTextView path handle it.
    // It calls replaceCharactersInRange:, which goes through UDTextModel.
    if (_cursorsController.selections.count <= 1) {
        [super insertText:string replacementRange:replacementRange];
        return;
    }

    // Multi-cursor: bypass NSTextView and drive all cursors at once.
    if (!self.isEditable) return;
    NSString *text = [string isKindOfClass:[NSAttributedString class]]
        ? [(NSAttributedString *)string string] : string;
    [_cursorsController typeText:text source:@"keyboard"];
    [self _syncSelectionsFromController];
}

- (void)deleteBackward:(id)sender {
    if (_cursorsController.selections.count <= 1) {
        // A placeholder just before the caret goes whole.
        NSRange caret = self.selectedRange;
        NSRange placeholder = caret.length == 0 && caret.location > 0
            ? UDPlaceholderRangeAtIndex(self.string, caret.location - 1) : NSMakeRange(NSNotFound, 0);
        if (placeholder.location != NSNotFound) [self setSelectedRange:placeholder];
        [super deleteBackward:sender];
        return;
    }
    if (!self.isEditable) return;
    [_cursorsController deleteLeftWithSource:nil];
    [self _syncSelectionsFromController];
}

- (void)deleteForward:(id)sender {
    if (_cursorsController.selections.count <= 1) {
        // A placeholder just after the caret goes whole.
        NSRange caret = self.selectedRange;
        NSRange placeholder = caret.length == 0
            ? UDPlaceholderRangeAtIndex(self.string, caret.location) : NSMakeRange(NSNotFound, 0);
        if (placeholder.location != NSNotFound) [self setSelectedRange:placeholder];
        [super deleteForward:sender];
        return;
    }
    if (!self.isEditable) return;
    [_cursorsController deleteRightWithSource:nil];
    [self _syncSelectionsFromController];
}

- (void)insertNewline:(id)sender {
    if (_cursorsController.selections.count <= 1) {
        [super insertNewline:sender];
        return;
    }
    if (!self.isEditable) return;
    [_cursorsController typeText:@"\n" source:@"keyboard"];
    [self _syncSelectionsFromController];
}

- (void)insertTab:(id)sender {
    if (_cursorsController.selections.count <= 1) {
        [super insertTab:sender];
        return;
    }
    if (!self.isEditable) return;
    [_cursorsController typeText:@"\t" source:@"keyboard"];
    [self _syncSelectionsFromController];
}

// MARK: - Undo / Redo

- (IBAction)undo:(id)sender {
    if (self.isEditable) [self.textModel.undoManager undo];
}

- (IBAction)redo:(id)sender {
    if (self.isEditable) [self.textModel.undoManager redo];
}

// sel_isEqual, not ==: on GNUstep a menu item's selector and this
// library's for the same name can be different values.
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
    SEL action = item.action;
    if (_findActionHandler && (sel_isEqual(action, @selector(performFindPanelAction:)) ||
                               sel_isEqual(action, @selector(performTextFinderAction:)))) {
        return [_findActionHandler canPerformFindAction:item.tag];
    }
    if (sel_isEqual(action, @selector(jumpToLine:)))
        return [_findActionHandler respondsToSelector:@selector(showJumpToLine)];
    if ([self _isDebugAction:action])
        return [_debugHandler canPerformDebugAction:action];
    if (sel_isEqual(action, @selector(undo:)))
        return self.isEditable && [self.textModel.undoManager canUndo];
    if (sel_isEqual(action, @selector(redo:)))
        return self.isEditable && [self.textModel.undoManager canRedo];
    return [super validateUserInterfaceItem:item];
}

// GNUstep's NSTextView answers menu items itself, never asking
// -validateUserInterfaceItem:; these are this view's to answer.
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action = item.action;
    if ([self _isDebugAction:action]) return [_debugHandler canPerformDebugAction:action];
    if (sel_isEqual(action, @selector(performFindPanelAction:)) || sel_isEqual(action, @selector(performTextFinderAction:)) ||
        sel_isEqual(action, @selector(jumpToLine:)) || sel_isEqual(action, @selector(undo:)) || sel_isEqual(action, @selector(redo:))) {
        return [self validateUserInterfaceItem:item];
    }
    return [super validateMenuItem:item];
}

- (IBAction)jumpToLine:(id)sender {
    if ([_findActionHandler respondsToSelector:@selector(showJumpToLine)]) [_findActionHandler showJumpToLine];
}

// MARK: - The debugger's

- (BOOL)_isDebugAction:(SEL)action {
    return sel_isEqual(action, @selector(runToCursor:)) || sel_isEqual(action, @selector(jumpToCursor:)) ||
           sel_isEqual(action, @selector(addToWatch:));
}

- (IBAction)runToCursor:(id)sender  { [_debugHandler runToCursor:sender]; }
- (IBAction)jumpToCursor:(id)sender { [_debugHandler jumpToCursor:sender]; }
- (IBAction)addToWatch:(id)sender   { [_debugHandler addToWatch:sender]; }

/// The debugger's items on top while it debugs; the caret moves to the
/// click first, unless it is in the selection (VS Code's), so that they
/// act where the click was.
- (NSMenu *)menuForEvent:(NSEvent *)event {
    NSMenu *menu = [super menuForEvent:event];
    NSArray<NSMenuItem *> *items = [_debugHandler debugMenuItemsForTextView:self];
    if (!items.count) return menu;
    NSUInteger index = [self _characterIndexUnderPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if (index != NSNotFound && !NSLocationInRange(index, self.selectedRange)) self.selectedRange = NSMakeRange(index, 0);
    menu = menu ? [menu copy] : [[NSMenu alloc] initWithTitle:@""];
    NSInteger at = 0;
    for (NSMenuItem *item in items) [menu insertItem:[item copy] atIndex:at++];
    if (menu.numberOfItems > at) [menu insertItem:[NSMenuItem separatorItem] atIndex:at];
    return menu;
}

// MARK: - Hover: the mouse resting on a word

// GNUstep sends mouse movements to the view under the mouse once its window
// accepts them; macOS, through a tracking area. GNUstep's tooltips turn the
// window's acceptance off again when one is done (if it was off when it
// began), so it is turned on again whenever the mouse comes back (a tracking
// rect's mouse-entered comes regardless), and at a click or a key
// (gnustep-patches#27).
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self _acceptMouseMoved];
#ifndef __APPLE__
    [self _trackBounds];
#endif
}

- (void)_acceptMouseMoved {
    if (self.window != nil && !self.window.acceptsMouseMovedEvents) self.window.acceptsMouseMovedEvents = YES;
}

#ifndef __APPLE__
- (void)_trackBounds {
    if (_hoverTrackingTag != 0) [self removeTrackingRect:_hoverTrackingTag];
    _hoverTrackingTag = self.window != nil ? [self addTrackingRect:self.bounds owner:self userData:NULL assumeInside:NO] : 0;
}

- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    [self _trackBounds];
}

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    [self _acceptMouseMoved];
}
#endif

- (BOOL)becomeFirstResponder {
    BOOL became = [super becomeFirstResponder];
    if (became) [self _acceptMouseMoved];
    return became;
}

#ifdef __APPLE__
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.hoverTrackingArea) [self removeTrackingArea:self.hoverTrackingArea];
    self.hoverTrackingArea = [[NSTrackingArea alloc]
        initWithRect:NSZeroRect
             options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                     NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
               owner:self userInfo:nil];
    [self addTrackingArea:self.hoverTrackingArea];
}
#endif

/// The character under @a point (in the view), when there is text there.
- (NSUInteger)_characterIndexUnderPoint:(NSPoint)point {
    NSLayoutManager *lm = self.layoutManager;
    NSTextContainer *tc = self.textContainer;
    if (!lm || !tc || self.string.length == 0) return NSNotFound;
    NSPoint inContainer = NSMakePoint(point.x - self.textContainerOrigin.x, point.y - self.textContainerOrigin.y);
    CGFloat fraction = 0;
    NSUInteger glyph = [lm glyphIndexForPoint:inContainer inTextContainer:tc fractionOfDistanceThroughGlyph:&fraction];
    NSRect glyphRect = [lm boundingRectForGlyphRange:NSMakeRange(glyph, 1) inTextContainer:tc];
    if (!NSPointInRect(inContainer, glyphRect)) return NSNotFound;
    return [lm characterIndexForGlyphAtIndex:glyph];
}

/// Whether a popup at the text (a child window of its window: a hover)
/// is where @a event is: the mouse is on it, not on the text under it.
- (BOOL)_popupCoversEvent:(NSEvent *)event {
    NSWindow *window = self.window;
    NSPoint onScreen = [window convertRectToScreen:NSMakeRect(event.locationInWindow.x, event.locationInWindow.y, 0, 0)].origin;
    for (NSWindow *child in window.childWindows) {
        if (child.isVisible && NSPointInRect(onScreen, child.frame)) return YES;
    }
    return NO;
}

- (void)mouseMoved:(NSEvent *)event {
    [super mouseMoved:event];
    // On a hover: what it shows stays, and the text under it starts none.
    if ([self _popupCoversEvent:event]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_hoverRested) object:nil];
        return;
    }
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSUInteger index = [self _characterIndexUnderPoint:point];
    [_linkDetector activateLinkAtIndex:(event.modifierFlags & NSEventModifierFlagCommand) ? index : NSNotFound];

    // On a diagnostic's label (right of its line, no text there): its whole
    // message, which the label may cut short.
    UDIntervalNode *label = index == NSNotFound ? [self _diagnosticLabelNodeAtPoint:point] : nil;
    if (label != self.labelHoverNode) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_labelRested) object:nil];
        [self.labelHover close];
        self.labelHoverNode = label;
        if (label != nil) [self performSelector:@selector(_labelRested) withObject:nil afterDelay:self.hoverDelay];
    }

    // Off the word the tooltip is about: it goes.
    if (self.hoverWordRange.location != NSNotFound &&
        (index == NSNotFound || !NSLocationInRange(index, self.hoverWordRange))) {
        [self _endHover];
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_hoverRested) object:nil];
    if (index == NSNotFound || self.hoverWordRange.location != NSNotFound) return;
    self.hoverIndex = index;
    self.hoverPoint = point;
    [self performSelector:@selector(_hoverRested) withObject:nil afterDelay:self.hoverDelay];
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    [self _endHover];
    [_linkDetector activateLinkAtIndex:NSNotFound];
}

// ⌘ pressed or let go with the mouse resting on a link.
- (void)flagsChanged:(NSEvent *)event {
    [super flagsChanged:event];
    if (!_linkDetector) return;
    NSUInteger index = NSNotFound;
    if (event.modifierFlags & NSEventModifierFlagCommand) {
        NSPoint mouse = [self.window mouseLocationOutsideOfEventStream];
        index = [self _characterIndexUnderPoint:[self convertPoint:mouse fromView:nil]];
    }
    [_linkDetector activateLinkAtIndex:index];
}

- (void)_hoverRested {
    if (self.hoverIndex >= self.string.length) return;
    if ([self _showDecorationHoverAtIndex:self.hoverIndex]) return;
    if (![self.delegate respondsToSelector:@selector(textView:requestTooltipAtIndex:point:)] && !_debugHandler) return;
    NSRange word = [self selectionRangeForProposedRange:NSMakeRange(self.hoverIndex, 0)
                                            granularity:NSSelectByWord];
    self.hoverWordRange = word.length > 0 ? word : NSMakeRange(self.hoverIndex, 1);
    if ([_debugHandler textView:self showsDebugHoverAtIndex:self.hoverIndex]) return;
    if ([self.delegate respondsToSelector:@selector(textView:requestTooltipAtIndex:point:)]) {
        [(id)self.delegate textView:self requestTooltipAtIndex:self.hoverIndex point:self.hoverPoint];
    }
}

/// The hover messages of the decorations at @a index (VS Code's
/// decorations' hoverMessage: a link's, what ⌘-click does), shown until the
/// mouse leaves them; NO when they have none.
- (BOOL)_showDecorationHoverAtIndex:(NSUInteger)index {
    NSMutableArray<NSString *> *messages = [NSMutableArray array];
    NSRange range = NSMakeRange(NSNotFound, 0);
    for (UDIntervalNode *node in [_textModel decorationNodesInOffsetRange:(NSInteger)index end:(NSInteger)index + 1]) {
        NSString *message = node.options.hoverMessage;
        if (!message.length || [messages containsObject:message]) continue;
        [messages addObject:message];
        NSRange nodeRange = NSMakeRange((NSUInteger)node.start, (NSUInteger)(node.end - node.start));
        range = range.location == NSNotFound ? nodeRange : NSIntersectionRange(range, nodeRange);
    }
    if (messages.count == 0) return NO;
    self.hoverWordRange = range.length > 0 ? range : NSMakeRange(index, 1);
    if (self.decorationHover == nil) self.decorationHover = [[UDHoverViewController alloc] init];
    [self.decorationHover showText:[messages componentsJoinedByString:@"\n"] atCharacterIndex:index ofTextView:self];
    return YES;
}

- (void)_labelRested {
    UDIntervalNode *node = self.labelHoverNode;
    NSString *message = [node.options.userInfo isKindOfClass:[NSString class]] ? node.options.userInfo : nil;
    if (message.length == 0) return;
    if (self.labelHover == nil) self.labelHover = [[UDHoverViewController alloc] init];
    [self.labelHover showText:message atCharacterIndex:(NSUInteger)MAX(0LL, node.start) ofTextView:self];
}

- (void)_endHover {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_labelRested) object:nil];
    [self.labelHover close];
    self.labelHoverNode = nil;
    [self.decorationHover close];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_hoverRested) object:nil];
    if (self.hoverWordRange.location == NSNotFound) return;
    self.hoverWordRange = NSMakeRange(NSNotFound, 0);
    [_debugHandler textViewDebugHoverDidEnd:self];
    if ([self.delegate respondsToSelector:@selector(textViewHoverDidEnd:)]) {
        [(id)self.delegate textViewHoverDidEnd:self];
    }
}

// MARK: - Mouse: option-click adds a cursor, ⌘-click follows a link

/// ⌘ down on a link: VS Code's ClickLinkGesture. The click is the link's (no
/// caret, no selection); let go on the same line, the link there is followed.
- (BOOL)_followLinkClickedBy:(NSEvent *)down {
    NSUInteger at = [self _characterIndexUnderPoint:[self convertPoint:down.locationInWindow fromView:nil]];
    if (![_linkDetector linkAtIndex:at]) return NO;
    NSEvent *up = nil;
    while ((up = [self.window nextEventMatchingMask:(NSLeftMouseDraggedMask | NSLeftMouseUpMask)]) &&
           up.type == NSLeftMouseDragged) {
    }
    if (!up) return YES;
    NSUInteger upAt = [self _characterIndexUnderPoint:[self convertPoint:up.locationInWindow fromView:nil]];
    if (upAt != NSNotFound && [self.textModel getPositionAt:(NSInteger)upAt].line == [self.textModel getPositionAt:(NSInteger)at].line) {
        [_linkDetector openLinkAtIndex:upAt];
    }
    return YES;
}

- (void)mouseDown:(NSEvent *)event {
    [self _endHover];
    [self _acceptMouseMoved];
    [self.completionList close];
    BOOL addCursor = (event.modifierFlags & NSEventModifierFlagOption) != 0;

    if ((event.modifierFlags & NSEventModifierFlagCommand) && !addCursor && event.clickCount == 1 &&
        [self _followLinkClickedBy:event]) {
        return;
    }

    // A click on an issue's label or its opened box: its whole message, or
    // no longer (Xcode's annotations).
    if (!addCursor && !(event.modifierFlags & NSEventModifierFlagCommand) && event.clickCount == 1) {
        NSPoint at = [self convertPoint:event.locationInWindow fromView:nil];
        UDIntervalNode *issue = [self _openedDiagnosticAtPoint:at] ?: [self _diagnosticLabelNodeAtPoint:at];
        if (issue) {
            [self toggleOpenedDiagnostic:issue];
            return;
        }
    }

    if (!addCursor || !_cursorsController) {
        // Plain click: remove secondary cursors, let NSTextView place primary.
        [_cursorsController removeSecondaryCursors];
        [super mouseDown:event];
        // After NSTextView updates selectedRanges, sync back to controller.
        [self _syncSelectionsToController];
        return;
    }

    // Option-click: add a secondary cursor at the clicked position.
    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];
    NSLayoutManager *lm = self.layoutManager;
    NSTextContainer *tc = self.textContainer;
    NSPoint inContainer = NSMakePoint(pt.x - self.textContainerOrigin.x, pt.y - self.textContainerOrigin.y);
    NSUInteger charIdx  = [lm characterIndexForGlyphAtIndex:[lm glyphIndexForPoint:inContainer inTextContainer:tc]];

    UDPosition pos = [self.textModel getPositionAt:(NSInteger)charIdx];

    [_cursorsController addCursorAtLine:pos.line column:pos.column];
    [self _syncSelectionsFromController];
}

// MARK: - NSTextViewDelegate / selection change

/// @a range with the placeholders its ends fall inside taken whole: a
/// placeholder is one thing, as Xcode's are (and RDLKit's pills). A caret
/// does not rest inside one, and a selection crossing an edge takes it all;
/// edited half, it would be text that is neither placeholder nor code.
static NSRange UDRangeTakingWholePlaceholders(NSString *text, NSRange range) {
    NSUInteger start = range.location, end = NSMaxRange(range);
    if (start == NSNotFound || end > text.length) return range;
    NSRange first = UDPlaceholderRangeAtIndex(text, start);         // the one the start is in
    if (first.location != NSNotFound && first.location < start) start = first.location;
    NSRange last = end > 0 ? UDPlaceholderRangeAtIndex(text, end - 1) : NSMakeRange(NSNotFound, 0);
    if (last.location != NSNotFound && end < NSMaxRange(last)) end = NSMaxRange(last);
    return NSMakeRange(start, end - start);
}

/// Called by NSTextView when the user moves the cursor via keyboard or
/// single-click (the non-option case, handled by super above).
- (void)setSelectedRanges:(NSArray<NSValue *> *)ranges
                 affinity:(NSSelectionAffinity)affinity
           stillSelecting:(BOOL)stillSelecting {

    NSMutableArray<NSValue *> *whole = [NSMutableArray arrayWithCapacity:ranges.count];
    for (NSValue *range in ranges) {
        [whole addObject:[NSValue valueWithRange:UDRangeTakingWholePlaceholders(self.string, range.rangeValue)]];
    }
    [super setSelectedRanges:whole affinity:affinity stillSelecting:stillSelecting];

    // When the system moves the primary cursor (keyboard navigation,
    // single-click), keep the controller's primary selection in sync.
    // Only do this when we have exactly one system selection (no multi-cursor
    // in-flight) to avoid a feedback loop.
    if (!stillSelecting && _cursorsController
            && _cursorsController.selections.count <= 1) {
        [self _syncSelectionsToController];
    }
}

#ifndef __APPLE__
// GNUstep's own selecting (a click, the arrows) comes here, not always
// through -setSelectedRanges:affinity:stillSelecting:.
- (void)setSelectedRange:(NSRange)range affinity:(NSSelectionAffinity)affinity stillSelecting:(BOOL)stillSelecting {
    [super setSelectedRange:UDRangeTakingWholePlaceholders(self.string, range) affinity:affinity stillSelecting:stillSelecting];
}
#endif

// MARK: - Sync helpers

/// Push controller selections → NSTextView's selectedRanges (for display).
- (void)_syncSelectionsFromController {
    if (!_cursorsController) return;
    UDTextModel *model = self.textModel;
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];

    for (NSValue *v in _cursorsController.selections) {
        UDSelection sel = [v ud_selectionValue];
        NSInteger startOff = [model getOffsetAt:sel.selectionStartLineNumber
                                         column:sel.selectionStartColumn];
        NSInteger endOff   = [model getOffsetAt:sel.positionLineNumber
                                         column:sel.positionColumn];
        NSInteger lo = MIN(startOff, endOff);
        NSInteger hi = MAX(startOff, endOff);
        [ranges addObject:[NSValue valueWithRange:
                           NSMakeRange((NSUInteger)lo, (NSUInteger)(hi - lo))]];
    }

    [super setSelectedRanges:ranges
                    affinity:NSSelectionAffinityDownstream
              stillSelecting:NO];

    [self setNeedsDisplay:YES]; // redraw secondary cursors
}

/// Read NSTextView's current primary selectedRange → controller's primary selection.
- (void)_syncSelectionsToController {
    if (!_cursorsController) return;
    NSRange range = self.selectedRange;
    UDTextModel *model = self.textModel;
    UDPosition sp = [model getPositionAt:(NSInteger)range.location];
    UDPosition ep = [model getPositionAt:(NSInteger)NSMaxRange(range)];
    UDSelection sel = UDSelectionMake(sp.line, sp.column, ep.line, ep.column);
    _cursorsController.selections = @[ [NSValue ud_valueWithSelection:sel] ];
}

- (void)syncCursorControllerFromSelection {
    [self _syncSelectionsToController];
}

// MARK: - Secondary cursor rendering

- (void)_drawSecondaryCursorsInRect:(NSRect)rect {
    if (!_cursorsController || _cursorsController.selections.count <= 1) return;

    UDTextModel    *model  = self.textModel;
    NSLayoutManager *lm   = self.layoutManager;
    NSTextContainer *tc   = self.textContainer;
    NSPoint          orig = self.textContainerOrigin;

    // Draw secondary selections and cursors (index 1 onwards).
    for (NSUInteger i = 1; i < _cursorsController.selections.count; i++) {
        UDSelection sel = [_cursorsController.selections[i] ud_selectionValue];
        NSInteger posOff = [model getOffsetAt:sel.positionLineNumber
                                       column:sel.positionColumn];

        // Draw selection highlight if non-collapsed.
        if (!UDSelectionIsEmpty(sel)) {
            NSInteger startOff = [model getOffsetAt:sel.selectionStartLineNumber
                                             column:sel.selectionStartColumn];
            NSInteger lo = MIN(startOff, posOff);
            NSInteger hi = MAX(startOff, posOff);
            NSRange selRange = NSMakeRange((NSUInteger)lo, (NSUInteger)(hi - lo));
            NSRange glyphs   = [lm glyphRangeForCharacterRange:selRange
                                          actualCharacterRange:NULL];
            NSRect selRect   = [lm boundingRectForGlyphRange:glyphs
                                             inTextContainer:tc];
            selRect.origin.x += orig.x;
            selRect.origin.y += orig.y;
            [[NSColor selectedTextBackgroundColor] setFill];
            NSRectFillUsingOperation(selRect, UDCompositeSourceOver);
        }

        // Draw the cursor bar.
        NSRange  glyphRange = [lm glyphRangeForCharacterRange:
                                   NSMakeRange((NSUInteger)posOff, 0)
                                         actualCharacterRange:NULL];
        NSRect   glyphRect  = [lm boundingRectForGlyphRange:glyphRange
                                            inTextContainer:tc];
        NSRect cursorRect = NSMakeRect(glyphRect.origin.x + orig.x,
                                       glyphRect.origin.y + orig.y,
                                       2.0,
                                       MAX(glyphRect.size.height, 14.0));
        [[NSColor labelColor] setFill];
        NSRectFill(cursorRect);
    }
}

#pragma mark - LSP

- (void)complete:(id)sender {
    // Route through the window controller (which has LSP access)
    id<NSTextViewDelegate> delegate = [self delegate];
    // Signal the delegate to do an LSP completion first, then show the list
    if ([delegate respondsToSelector:@selector(textViewRequestCompletion:)]) {
        [(id)delegate textViewRequestCompletion:self];
    } else {
        [self showCompleteList:sender];
    }
}

// MARK: - Completion list
//
// UDCodeKit's own, at the word (UDCompletionListController): not
// NSTextView's, whose window GNUstep places away from the text and makes key.

/// The word being typed before the caret: letters, digits and '_'.
- (NSRange)_partialWordRange {
    NSString *text = self.string;
    NSUInteger end = MIN(self.selectedRange.location, text.length), start = end;
    NSCharacterSet *word = [NSCharacterSet alphanumericCharacterSet];
    while (start > 0) {
        unichar c = [text characterAtIndex:start - 1];
        if (c != '_' && ![word characterIsMember:c]) break;
        start--;
    }
    return NSMakeRange(start, end - start);
}

- (void)showCompleteList:(id)sender {
    NSRange range = [self _partialWordRange];
    // The delegate's, asked even with nothing typed yet (GNUstep's NSTextView
    // does not ask it for an empty word).
    NSInteger index = 0;
    id delegate = self.delegate;
    NSArray<NSString *> *items =
        [delegate respondsToSelector:@selector(textView:completions:forPartialWordRange:indexOfSelectedItem:)]
        ? [delegate textView:self completions:@[] forPartialWordRange:range indexOfSelectedItem:&index]
        : [self completionsForPartialWordRange:range indexOfSelectedItem:&index];
    if (items.count == 0) {
        [self.completionList close];
        return;
    }
    if (self.completionList == nil) {
        self.completionList = [[UDCompletionListController alloc] init];
        self.completionList.target = self;
        self.completionList.action = @selector(_acceptCompletion:);
    }
    self.completionRange = range;
    [self.completionList showItems:items atRange:range ofTextView:self];
}

- (BOOL)isShowingCompletions {
    return self.completionList.isShown;
}

/// The chosen item replaces the word typed so far: what the delegate says
/// it inserts, its first placeholder then selected.
- (void)_acceptCompletion:(UDCompletionListController *)list {
    NSString *item = list.selectedItem;
    if (item == nil) return;
    NSString *text = item;
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(textView:insertTextForCompletion:)]) {
        text = [delegate textView:self insertTextForCompletion:item] ?: item;
    }
    NSRange word = [self _partialWordRange];
    [self insertText:text replacementRange:word];
    NSRange inserted = NSMakeRange(word.location, text.length);
    NSRange first = UDPlaceholderRangeAfter(self.string, NSMakeRange(inserted.location, 0), YES);
    if (first.location != NSNotFound && NSMaxRange(first) <= NSMaxRange(inserted)) {
        [self setSelectedRange:first];
    }
}

- (BOOL)selectPlaceholderForward:(BOOL)forward {
    NSRange next = UDPlaceholderRangeAfter(self.string, self.selectedRange, forward);
    if (next.location == NSNotFound) return NO;
    [self setSelectedRange:next];
    [self scrollRangeToVisible:next];
    return YES;
}

/// Typing on narrows the list; leaving the word closes it.
- (void)didChangeText {
    [super didChangeText];
    if (!self.completionList.isShown) return;
    NSRange range = [self _partialWordRange];
    if (range.location != self.completionRange.location) {
        [self.completionList close];
        return;
    }
    [self showCompleteList:nil];
}

- (BOOL)resignFirstResponder {
    BOOL resigned = [super resignFirstResponder];
    if (resigned) {
        [self.completionList close];
        [self _endHover];
    }
    return resigned;
}

// ---------------------------------------------------------------------------
// MARK: - Find menu
// ---------------------------------------------------------------------------

- (void)performFindPanelAction:(id)sender {
    if (_findActionHandler) [_findActionHandler performFindAction:[sender tag]];
    else [super performFindPanelAction:sender];
}

- (void)performTextFinderAction:(id)sender {
    if (_findActionHandler) [_findActionHandler performFindAction:[sender tag]];
#ifdef __APPLE__
    else [super performTextFinderAction:sender];
#endif
}

@end
