/*---------------------------------------------------------------------------------------------
 *  UDCodeDocument.h  — Pure model for a single open text document.
 *
 *  Analogous to VS Code's ITextModel at a higher level: owns the piece-table
 *  text buffer (UDTextModel), the diagnostic store, the file URL, and a
 *  human-readable display name.
 *
 *  Completely isolated from AppKit — no UIKit, no NSTextStorage, no
 *  NSLayoutManager.  The window-controller layer wraps this in an
 *  UDEditorTabContext that adds AppKit-specific bridges.
 *
 *  Thread safety:
 *    Property reads and writes are safe from any thread.  Mutation of the
 *    text model itself follows UDTextModel's own thread rules (main-queue
 *    mutations recommended; notifications are always delivered on main).
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import <UDPieceTable/UDPieceTable.h>
#import "UDDiagnosticStore.h"
#import "UDLanguageMode.h"

@protocol UDFileSystemProvider, UDCustomDocument;

/* UDCodeKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef UDCODEKIT_EXPORT
#define UDCODEKIT_EXPORT FOUNDATION_EXPORT
#endif

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main queue whenever the document's text is edited.
/// object = the UDCodeDocument that changed.
UDCODEKIT_EXPORT NSNotificationName const UDCodeDocumentTextDidChangeNotification;

/// Posted when an untitled document is saved as a file (-saveAsURL:error:).
/// object = the UDCodeDocument, now of its fileURL.
UDCODEKIT_EXPORT NSNotificationName const UDCodeDocumentFileURLDidChangeNotification;

/// Posted when the document is given another language mode (Change
/// Language Mode). object = the UDCodeDocument.
UDCODEKIT_EXPORT NSNotificationName const UDCodeDocumentLanguageModeDidChangeNotification;

/// Pure-Foundation model for a single open text document.
@interface UDCodeDocument : NSObject

/// File URL this document is editing, or nil for an unsaved scratch buffer
/// (and for a document of another scheme's URL).
@property (nonatomic, copy, readonly, nullable) NSURL *fileURL;

/// The URL it is of: its file's, or, read and saved by @a fileSystemProvider,
/// another scheme's (quarry:/material/textures/foo, UDFileSystemProvider.h);
/// nil when untitled.
@property (nonatomic, copy, readonly, nullable) NSURL *URL;
@property (nonatomic, strong, readonly, nullable) id<UDFileSystemProvider> fileSystemProvider;

/// The extension's model it is of, when it is one's (UDCustomDocument.h: an
/// archive, a decl as Core Data objects); nil: its text is its model. Its
/// text is then the model's (-textOfDocument), asked for only while a text
/// session shows it (kept as the model changes) or when it is read
/// (-updateText), and typing in it gives it back to the model; whether it
/// is modified, saving, reverting and undo are the model's.
@property (nonatomic, strong, readonly, nullable) id<UDCustomDocument> customDocument;

/// A text session's (UDEditorSession's), for as long as it shows the text:
/// a custom document's text is kept as its model changes while one does,
/// and is brought up to date as the first begins.
- (void)beginShowingText;
- (void)endShowingText;
/// A custom document's text brought up to date with its model, when the
/// model changed while no session showed it: before its text is read
/// outside one.
- (void)updateText;

/// Human-readable display name derived from fileURL.lastPathComponent,
/// or "Untitled" for unsaved scratch buffers; an untitled one's may be
/// named (a table browsed: its table's), until it is saved.
@property (nonatomic, copy) NSString *displayName;

/// Piece-table text model.  Mirrors VS Code's ITextModel.
@property (nonatomic, strong, readonly) UDTextModel *textModel;

/// Aggregated diagnostics for this document (parse errors + LSP items).
@property (nonatomic, strong, readonly) UDDiagnosticStore *diagnosticStore;

/// The language mode (bundle) active for this document.
/// The one it was made with, else the one its file is given (see the
/// initialisers), given again when files.associations change; set (Change
/// Language Mode, as VS Code's setLanguageId), it is that until it is
/// closed, kept nowhere.
@property (nonatomic, strong) UDLanguageMode *languageMode;

/// YES when the document has in-memory changes not yet written to fileURL.
/// Automatically set to YES after any text edit; cleared by -saveToURL:error:.
/// Whether the text differs from what was last read or saved: an edit
/// undone back to the saved state is not a modification.
@property (nonatomic, assign, readonly, getter=isModified) BOOL modified;

// ---------------------------------------------------------------------------
// MARK: - Lifecycle
// ---------------------------------------------------------------------------

/// A file's (nil: untitled). The language mode is @a languageMode, or with
/// nil the one -[UDLanguageModeRegistry modeForFileURL:text:] gives the file
/// (its first line's, when untitled).
- (instancetype)initWithText:(NSString *)text
                     fileURL:(nullable NSURL *)fileURL
                languageMode:(nullable UDLanguageMode *)languageMode;

/// Designated initialiser: of @a URL, read and saved by @a provider (nil: a file's); its language
/// mode @a languageMode, else its provider's (-languageModeOfURL:), else the
/// one -[UDLanguageModeRegistry modeForFileURL:text:] gives it.
- (instancetype)initWithText:(NSString *)text
                         URL:(nullable NSURL *)URL
          fileSystemProvider:(nullable id<UDFileSystemProvider>)provider
                languageMode:(nullable UDLanguageMode *)languageMode NS_DESIGNATED_INITIALIZER;

/// Of @a customDocument, an extension's model, at @a URL (a file's, or
/// @a provider's); its language mode as -initWithText:URL:… finds it.
- (instancetype)initWithCustomDocument:(id<UDCustomDocument>)customDocument
                                   URL:(nullable NSURL *)URL
                    fileSystemProvider:(nullable id<UDFileSystemProvider>)provider
                          languageMode:(nullable UDLanguageMode *)languageMode;

/// With the language mode -[UDLanguageModeRegistry modeForFileURL:text:] gives it.
- (instancetype)initWithText:(NSString *)text
                     fileURL:(nullable NSURL *)fileURL;
- (instancetype)init NS_UNAVAILABLE;

// ---------------------------------------------------------------------------
// MARK: - I/O  (pure Foundation — no AppKit)
// ---------------------------------------------------------------------------

/// The UTF-8 text of the file at url (empty for an empty file). Returns nil
/// and populates *outError when the file cannot be read or is not UTF-8.
+ (nullable NSString *)textOfURL:(NSURL *)url
                           error:(NSError *__autoreleasing *)outError;

/// Read text from url, create, and return a new document.
/// Returns nil and populates *outError on any I/O failure.
+ (nullable instancetype)documentFromURL:(NSURL *)url
                                   error:(NSError *__autoreleasing *)outError;

/// Read from @a url by @a provider (nil: a file).
+ (nullable instancetype)documentFromURL:(NSURL *)url
                      fileSystemProvider:(nullable id<UDFileSystemProvider>)provider
                                   error:(NSError *__autoreleasing *)outError;

/// Write the document's current text to url: its provider's, when it is
/// its own URL and it has one; else a file.
/// Clears the modified flag on success.
- (BOOL)saveToURL:(NSURL *)url error:(NSError *__autoreleasing *)outError;

/// Write the document's text to url, which it is of from then on (its
/// fileURL and displayName; its language mode stays): an untitled
/// document's first save.
- (BOOL)saveAsURL:(NSURL *)url error:(NSError *__autoreleasing *)outError;

/// The file changed on disk (another program wrote it), or what is at its
/// URL changed (its provider said so): its text read again,
/// when the document has no changes of its own. One edit, of the part that
/// differs (what is before and after it, and so the caret and decorations
/// there, stay); the document then is as saved. NO when it has changes of its
/// own, the file can't be read, or the text is the same (a save of our own).
- (BOOL)reloadFromFileIfUnmodified;

@end

NS_ASSUME_NONNULL_END
