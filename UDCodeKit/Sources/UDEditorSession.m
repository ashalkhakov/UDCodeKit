#import "UDEditorSession.h"
#import "TreeSitterTheme.h"
#import "UDMissingNodeHighlighter.h"
#import "UDParseErrorHighlighter.h"
#import "UDParseErrorCollector.h"
#import "UDLSPDiagnosticHighlighter.h"
#import "UDExtension.h"
#import "UDDocumentSymbol.h"
#import "UDTreeSitterOutline.h"

/// A documentSymbol request's asker, told when the server answers.
@interface UDSymbolsRequest : NSObject
@property (nonatomic, weak) id target;
@property (nonatomic) SEL action;
@end

@implementation UDSymbolsRequest
@end

@interface UDEditorSession ()
@property (nonatomic, strong) UDMissingNodeHighlighter *missingNodeHighlighter;
@property (nonatomic, strong) UDParseErrorHighlighter  *parseErrorHighlighter;
@property (nonatomic, strong) UDParseErrorCollector    *parseErrorCollector;
@property (nonatomic, strong, nullable) UDLSPCoordinator *lspCoordinator;
@end

@implementation UDEditorSession {
    NSMutableDictionary<NSNumber *, UDSymbolsRequest *> *_symbolRequests;
    BOOL _closed;
}

- (instancetype)initWithDocument:(UDCodeDocument *)document {
    self = [super init];
    if (!self) return nil;
    _document    = document;
    [document beginShowingText];
    _textStorage = [[UDTextModelTextStorage alloc] initWithTextModel:document.textModel];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)activateWithTheme:(TreeSitterTheme *)theme {
    UDLanguageMode *languageMode = _document.languageMode;
    if (theme) _textStorage.theme = theme;
    if (languageMode.languageFunc) {
        [_textStorage setLanguageFunc:languageMode.languageFunc
                  withHighlightsQuery:languageMode.highlightsQuery ?: @""];
    }

    UDTreeSitterHighlighter *hl = _textStorage.highlighter;
    if (!languageMode.reportsParseErrors) {
        // A language whose errors come from its server, or not at all.
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_textModelDidChange:)
                                                     name:UDTextModelDidChangeNotification object:_textStorage.textModel];
        return;
    }
    _missingNodeHighlighter =
        [[UDMissingNodeHighlighter alloc] initWithTextStorage:_textStorage highlighter:hl];
    [_missingNodeHighlighter update];

    _parseErrorHighlighter =
        [[UDParseErrorHighlighter alloc] initWithTextStorage:_textStorage highlighter:hl];
    [_parseErrorHighlighter update];

    _parseErrorCollector =
        [[UDParseErrorCollector alloc] initWithTextModel:_textStorage.textModel
                                                   store:_document.diagnosticStore];
    [_parseErrorCollector update];

    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(_textModelDidChange:)
               name:UDTextModelDidChangeNotification
             object:_textStorage.textModel];
}

// On every model change — typing, and undo/redo or other edits made on the
// model directly — once the parse tree has caught up.
- (void)_textModelDidChange:(NSNotification *)note {
    [self performSelector:@selector(_updateParseDecorations) withObject:nil
               afterDelay:0 inModes:@[ NSDefaultRunLoopMode, NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode ]];
}

- (void)_updateParseDecorations {
    [_missingNodeHighlighter update];
    [_parseErrorHighlighter  update];
    [_parseErrorCollector    update];
}

- (BOOL)startLanguageServer {
    UDLanguageMode *mode = _document.languageMode;
    if (_lspCoordinator || !mode.lspLanguageID) return _lspCoordinator != nil;
    NSArray<NSString *> *serverCommand = mode.languageServerCommand;
    if (!serverCommand.count) {
        // None yet: the extension may offer to install one; when it is
        // ready, this session starts it.
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(_languageServerDidBecomeReady:)
                                                     name:UDExtensionLanguageServerDidBecomeReadyNotification
                                                   object:nil];
        if ([mode.extension respondsToSelector:@selector(languageServerWantedForIdentifier:)]) {
            [mode.extension languageServerWantedForIdentifier:mode.identifier];
        }
        return NO;
    }

    NSString *defaultFilename = [NSString stringWithFormat:@"untitled.%@",
                                 mode.fileExtensions.firstObject ?: @"txt"];
    NSURL *docURL = _document.fileURL
        ?: [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:defaultFilename]];

    NSString *serverPath = serverCommand.firstObject;
    NSArray<NSString *> *serverArgs = serverCommand.count > 1
        ? [serverCommand subarrayWithRange:NSMakeRange(1, serverCommand.count - 1)]
        : @[];
    if (![[NSFileManager defaultManager] isExecutableFileAtPath:serverPath]) {
        NSLog(@"[UDEditorSession] Language server not found at \"%@\"; "
              @"LSP inactive for \"%@\".", serverPath, _document.displayName);
        return NO;
    }

    LSPClient *client =
        [[LSPClient alloc] initWithPath:serverPath
                              arguments:serverArgs
                   currentDirectoryPath:docURL.URLByDeletingLastPathComponent.path
                             languageID:mode.lspLanguageID];
    [self startLanguageServerWithClient:client documentURL:docURL];
    return YES;
}

- (void)startLanguageServerWithClient:(LSPClient *)client documentURL:(NSURL *)docURL {
    if (_lspCoordinator) return;
    UDLSPDiagnosticHighlighter *lspHL =
        [[UDLSPDiagnosticHighlighter alloc] initWithTextStorage:_textStorage
                                                    highlighter:_textStorage.highlighter
                                                          store:_document.diagnosticStore];
    _lspCoordinator =
        [[UDLSPCoordinator alloc] initWithTextStorage:_textStorage
                                               client:client
                                          documentURL:docURL
                                diagnosticHighlighter:lspHL];
    [_lspCoordinator documentDidOpenWithContent:_textStorage.textModel];
}

- (void)_languageServerDidBecomeReady:(NSNotification *)note {
    if (![note.userInfo[UDExtensionLanguageServerReadyIdentifierKey] isEqual:_document.languageMode.identifier]) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UDExtensionLanguageServerDidBecomeReadyNotification object:nil];
    [self startLanguageServer];
}

// ---------------------------------------------------------------------------
// MARK: - Symbols (VS Code's outline: the server's, else the outline query's)
// ---------------------------------------------------------------------------

static void UDTell(id target, SEL action, NSArray<UDDocumentSymbol *> *symbols) {
    if (!target || !action) return;
    ((void (*)(id, SEL, id))[target methodForSelector:action])(target, action, symbols);
}

- (void)documentSymbolsWithTarget:(id)target action:(SEL)action {
    UDLSPCoordinator *coordinator = _lspCoordinator;
    if (coordinator.ready && coordinator.client.documentSymbolProvider) {
        NSInteger identifier = [coordinator request:@"textDocument/documentSymbol" extra:nil
                                             target:self action:@selector(_didReadSymbols:)];
        if (identifier) {
            UDSymbolsRequest *request = [[UDSymbolsRequest alloc] init];
            request.target = target;
            request.action = action;
            if (!_symbolRequests) _symbolRequests = [NSMutableDictionary dictionary];
            _symbolRequests[@(identifier)] = request;
            return;
        }
    }
    UDTreeSitterOutline *outline = _document.languageMode.outline;
    const void *tree = _textStorage.highlighter.currentParseTree;
    UDTell(target, action, outline && tree ? [outline symbolsOfTree:tree text:_textStorage.string] : @[]);
}

- (void)_didReadSymbols:(LSPResponse *)response {
    UDSymbolsRequest *request = _symbolRequests[@(response.requestID)];
    if (!request) return;
    [_symbolRequests removeObjectForKey:@(response.requestID)];
    NSArray *symbols = response.error || !_lspCoordinator ? @[]
        : [UDDocumentSymbol symbolsOfLSPResult:response.result textModel:_textStorage.textModel];
    UDTell(request.target, request.action, symbols);
}

- (void)close {
    if (!_closed) [_document endShowingText];
    _closed = YES;
    [_lspCoordinator closeDocument];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
