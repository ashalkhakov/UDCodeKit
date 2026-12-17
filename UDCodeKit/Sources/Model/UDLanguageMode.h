/*---------------------------------------------------------------------------------------------
 *  UDLanguageMode.h  —  A "language bundle" that encapsulates all language-specific
 *  configuration for the editor: tree-sitter grammar, highlights/indents queries,
 *  and the LSP language identifier.
 *
 *  A language mode is analogous to a TextMate bundle: it groups together everything the
 *  editor needs to understand and edit a particular programming (or markup) language.
 *
 *  Usage:
 *    // Look up the mode for an already-open file:
 *    UDLanguageMode *mode = [[UDLanguageModeRegistry sharedRegistry]
 *                                modeForFileURL:document.fileURL];
 *
 *    // Wire the tree-sitter highlighter:
 *    if (mode.languageFunc) {
 *        [textStorage setLanguageFunc:mode.languageFunc
 *                    withHighlightsQuery:mode.highlightsQuery];
 *    }
 *
 *  Thread safety:
 *    All properties are read-only after initialization and safe to access from any thread.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDLanguageConfiguration.h"
#import "UDLanguageKeyHandler.h"

@protocol UDExtension;

#import "UDTreeSitterTypes.h"

@class UDTreeSitterOutline;

@class UDSyntaxNode;

NS_ASSUME_NONNULL_BEGIN


/// A language mode bundles all editor-level knowledge about one programming language.
///
/// The two core capabilities are:
///   - **Syntax highlighting** via a tree-sitter grammar (languageFunc + highlightsQuery).
///   - **Language server** support via the LSP language identifier (lspLanguageID).
///
/// Modes with no tree-sitter grammar (languageFunc == NULL) still participate in tab
/// management, file-extension detection, and LSP wiring — they just render without
/// syntax colours.
@interface UDLanguageMode : NSObject

// ---------------------------------------------------------------------------
// MARK: - Identification
// ---------------------------------------------------------------------------

/// Unique, lowercase language identifier (e.g. @"json", @"html", @"yaml",
/// @"plaintext").  Used as the LSP languageId and as a stable key for storage.
@property (nonatomic, copy, readonly) NSString *identifier;

/// Human-readable language name shown in the UI (e.g. @"JSON", @"HTML", @"YAML",
/// @"Plain Text").
@property (nonatomic, copy, readonly) NSString *displayName;

/// Lowercase file extensions (without leading dot) mapped to this mode.
/// e.g. @[@"json"] for JSON, @[@"html", @"htm"] for HTML.
@property (nonatomic, copy, readonly) NSArray<NSString *> *fileExtensions;

// ---------------------------------------------------------------------------
// MARK: - Tree-sitter grammar
// ---------------------------------------------------------------------------

/// Pointer to the C tree-sitter language factory (e.g. tree_sitter_json).
/// NULL for modes that have no tree-sitter grammar; in that case the editor
/// falls back to plain-text rendering.
@property (nonatomic, assign, readonly, nullable) LanguageFunc languageFunc;

/// Tree-sitter S-expression highlights query.  nil when languageFunc is NULL.
@property (nonatomic, copy, readonly, nullable) NSString *highlightsQuery;

/// Tree-sitter S-expression indents query used by the auto-indenter.
/// nil when languageFunc is NULL or if no indentation rules are defined.
@property (nonatomic, copy, readonly, nullable) NSString *indentsQuery;

// ---------------------------------------------------------------------------
// MARK: - LSP
// ---------------------------------------------------------------------------

/// Language identifier sent to the language server in the @c languageId field
/// of LSP TextDocumentItem (e.g. @"json", @"html", @"yaml").  nil means no
/// LSP support for this mode.
@property (nonatomic, copy, readonly, nullable) NSString *lspLanguageID;

/// Whether tree-sitter's parse errors (and missing tokens) are reported, as
/// labels and issues: LanguageInfo.plist's reportsParseErrors, NO when it
/// says nothing. As VS Code, which reports a language's errors only from its
/// language service: JSON's are, C's are not (its macros make tree-sitter's
/// parse wrong where the code is right), XML's come from its server.
@property (nonatomic, assign) BOOL reportsParseErrors;
/// Whole file names the mode is for, whatever their extension (a makefile's
/// "GNUmakefile", "Makefile"): LanguageInfo.plist's fileNames, as VS Code's
/// "filenames". Matched before the extension.
@property (nonatomic, copy) NSArray<NSString *> *fileNames;
/// A pattern the first line of a file of the mode's matches, where another
/// mode is for the same extension or name (XML's, for a .plist written as
/// XML): LanguageInfo.plist's firstLine, as VS Code's "firstLine"; where it
/// has none, its -grammarLender's (an ORM2 model's is XML's, so it stays a
/// .orm file's mode beside XML's). nil: none.
@property (nonatomic, copy, nullable) NSString *firstLine;
/// The mode whose grammar it borrows (LanguageInfo.plist's grammarOf); nil:
/// its grammar is its own.
@property (nonatomic, weak, nullable) UDLanguageMode *grammarLender;
/// Whether @a text's first line matches -firstLine (NO when it has none).
- (BOOL)isForFirstLineOfText:(NSString *)text;
/// @a text's parse tree by its grammar (UDSyntaxNode.h); nil: it has none.
- (nullable UDSyntaxNode *)syntaxTreeOfText:(NSString *)text;
/// Tree-sitter outline query (LanguageInfo.plist's outlineQueryFile): its
/// symbols, when no language server gives them (see UDTreeSitterOutline).
@property (nonatomic, copy, nullable) NSString *outlineQuery;
/// The outline query, compiled for the mode's grammar; nil when it has none.
@property (nonatomic, readonly, nullable) UDTreeSitterOutline *outline;

/// The command used to launch the language server for this mode.  The first
/// element is the executable path; subsequent elements are the command-line
/// arguments.  @c nil when no language server is configured for this mode.
///
/// Asked of the extension (-languageServerCommandForIdentifier:) each time,
/// so a server installed later is found; without an extension, the command
/// given at creation. (Formerly cached here for the lifetime
/// of the mode object.
@property (nonatomic, copy, readonly, nullable) NSArray<NSString *> *languageServerCommand;

/// The URL schemes of the documents its language server takes
/// (LanguageInfo.plist's languageServerSchemes, as VS Code's documentSelector
/// schemes: "file", and an extension's own, "quarry"): a document of another
/// scheme (a provider's, UDFileSystemProvider.h) has none. A file's alone,
/// when it says nothing.
@property (nonatomic, copy) NSArray<NSString *> *languageServerSchemes;

// ---------------------------------------------------------------------------
// MARK: - Debugging
// ---------------------------------------------------------------------------

/// The command that starts this mode's debug adapter (the executable's path,
/// then its arguments), asked of the extension each time
/// (-debugAdapterCommandForIdentifier:); nil when it gives none.
@property (nonatomic, copy, readonly, nullable) NSArray<NSString *> *debugAdapterCommand;

/// The launch request's arguments for debugging @a fileURL, as the extension
/// gives them (-debugLaunchArgumentsForIdentifier:fileURL:); without one,
/// { "program": the file's path }.
- (NSDictionary *)debugLaunchArgumentsForFileURL:(NSURL *)fileURL;

// ---------------------------------------------------------------------------
// MARK: - Preview
// ---------------------------------------------------------------------------

/// Whether the mode's extension renders its text (-previewOfText:…): an
/// editor of it can then show Preview in place of the text.
@property (nonatomic, readonly) BOOL hasPreview;

/// @a text rendered by the extension, its relative links and images against
/// @a baseURL; nil when the mode has no preview.
- (nullable NSAttributedString *)previewOfText:(NSString *)text baseURL:(nullable NSURL *)baseURL;

/// The links in @a text, by the extension (-linksInText:…): UDLinkRangeKey
/// and UDLinkURLKey each; none when it finds none.
- (NSArray<NSDictionary<NSString *, id> *> *)linksInText:(NSString *)text baseURL:(nullable NSURL *)baseURL;

// ---------------------------------------------------------------------------
// MARK: - Language configuration
// ---------------------------------------------------------------------------

/// Static editor-behaviour rules for this language: comment strings, bracket
/// pairs, auto-closing rules, folding markers, etc.
/// Never nil — a mode with no configuration returns `[UDLanguageConfiguration emptyConfiguration]`.
@property (nonatomic, strong, readonly) UDLanguageConfiguration *languageConfiguration;

/// Optional language-specific key handler supplied by the grammar bundle.
/// The editor's UDAutoIndenter forwards typed-character events to this handler
/// after its own generic processing, enabling language-aware behaviour such as
/// XML auto-close-tag on ">" or JSON trailing-comma insertion.
/// nil for modes that provide no special handling.
@property (nonatomic, strong, readonly, nullable) id<UDLanguageKeyHandler> keyHandler;

/// The grammar bundle extension that provided this mode (for its optional
/// methods, e.g. the language server command). nil for built-in modes.
@property (nonatomic, strong, readonly, nullable) id<UDExtension> extension;

// ---------------------------------------------------------------------------
// MARK: - New document defaults
// ---------------------------------------------------------------------------

/// Boilerplate text inserted into a blank new document opened in this mode.
/// May be an empty string.
@property (nonatomic, copy, readonly) NSString *defaultNewDocumentText;

// ---------------------------------------------------------------------------
// MARK: - Lifecycle
// ---------------------------------------------------------------------------

/// Designated initializer.
- (instancetype)initWithIdentifier:(NSString *)identifier
                        displayName:(NSString *)displayName
                     fileExtensions:(NSArray<NSString *> *)fileExtensions
                       languageFunc:(nullable LanguageFunc)languageFunc
                    highlightsQuery:(nullable NSString *)highlightsQuery
                       indentsQuery:(nullable NSString *)indentsQuery
                      lspLanguageID:(nullable NSString *)lspLanguageID
             languageServerCommand:(nullable NSArray<NSString *> *)languageServerCommand
            defaultNewDocumentText:(NSString *)defaultNewDocumentText
                languageConfiguration:(UDLanguageConfiguration *)languageConfiguration
                         keyHandler:(nullable id<UDLanguageKeyHandler>)keyHandler
                          extension:(nullable id<UDExtension>)extension
    NS_DESIGNATED_INITIALIZER;

- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
