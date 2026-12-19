/*---------------------------------------------------------------------------------------------
 *  UDLanguageModeRegistry.m
 *--------------------------------------------------------------------------------------------*/

#import "UDLanguageModeRegistry.h"
#import "UDExtension.h"
#import "UDInstalledExtensions.h"
#import "UDExtensionUpdates.h"
#import "UDCommands.h"
#import "UDPaths.h"

NSNotificationName const UDLanguageModeAssociationsDidChangeNotification = @"UDLanguageModeAssociationsDidChangeNotification";
#ifdef _WIN32
#include <windows.h>

/// @a text as Windows' wide string, its two-byte terminator included:
/// -cStringUsingEncoding: with UTF-16 ends it with one zero byte on
/// GNUstep, and Windows reads on past the end.
static NSData *UDWideString(NSString *text) {
    NSMutableData *wide = [[text dataUsingEncoding:NSUTF16LittleEndianStringEncoding] mutableCopy] ?: [NSMutableData data];
    [wide appendBytes:"\0\0" length:2];
    return wide;
}
#endif

// ---------------------------------------------------------------------------
// MARK: - Default new-document text (app-level UX, not grammar metadata)
//
// These strings are kept here rather than in each bundle because they are
// editor convenience defaults, not properties of the language grammar itself.
// ---------------------------------------------------------------------------

static NSDictionary<NSString *, NSString *> *sDefaultTexts(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
            @"json": (
                @"{\n"
                @"  \"name\": \"UDPieceTable\",\n"
                @"  \"version\": 1,\n"
                @"  \"description\": \"Piece-table editor with Tree-sitter + LSP.\",\n"
                @"  \"features\": [\n"
                @"    \"piece-table editing\",\n"
                @"    \"incremental parsing\",\n"
                @"    \"syntax highlighting\"\n"
                @"  ],\n"
                @"  \"isAwesome\": true,\n"
                @"  \"author\": null\n"
                @"}"),
            @"html": (
                @"<!DOCTYPE html>\n"
                @"<html lang=\"en\">\n"
                @"<head>\n"
                @"  <meta charset=\"UTF-8\">\n"
                @"  <title>Document</title>\n"
                @"</head>\n"
                @"<body>\n"
                @"</body>\n"
                @"</html>"),
            @"markdown": (
                @"# My Document\n"
                @"\n"
                @"Write your **Markdown** content here.\n"
                @"\n"
                @"- Item one\n"
                @"- Item two\n"
                @"\n"
                @"```\n"
                @"code block\n"
                @"```\n"),
            @"xml": (
                @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                @"<root>\n"
                @"  <element attribute=\"value\">text content</element>\n"
                @"</root>\n"),
            @"yaml": (
                @"# YAML document\n"
                @"name: example\n"
                @"version: 1\n"),
            @"c": (
                @"#include <stdio.h>\n"
                @"\n"
                @"int main(void) {\n"
                @"    printf(\"Hello, world!\\n\");\n"
                @"    return 0;\n"
                @"}\n"),
            @"objc": (
                @"#import <Foundation/Foundation.h>\n"
                @"\n"
                @"int main(int argc, const char * argv[]) {\n"
                @"    @autoreleasepool {\n"
                @"        NSLog(@\"Hello, World!\");\n"
                @"    }\n"
                @"    return 0;\n"
                @"}\n"),
            @"bash": (
                @"#!/usr/bin/env bash\n"
                @"set -euo pipefail\n"
                @"\n"
                @"echo \"Hello, world!\"\n"),
            @"make": (
                @"\n"
                @"CC      = gcc\n"
                @"CFLAGS  = -Wall -O2\n"
                @"TARGET  = myapp\n"
                @"SRCS    = main.c\n"
                @"OBJS    = $(SRCS:.c=.o)\n"
                @"\n"
                @"all: $(TARGET)\n"
                @"\n"
                @"$(TARGET): $(OBJS)\n"
                @"\t$(CC) $(CFLAGS) -o $@ $^\n"
                @"\n"
                @"%.o: %.c\n"
                @"\t$(CC) $(CFLAGS) -c -o $@ $<\n"
                @"\n"
                @"clean:\n"
                @"\trm -f $(OBJS) $(TARGET)\n"),
        };
    });
    return d;
}

// ---------------------------------------------------------------------------
// MARK: - UDExtensionRecord (private wrapper)
// ---------------------------------------------------------------------------

/// Associates a loaded extension instance with its bundle.
/// Avoids parallel arrays that could become out of sync.
@interface UDExtensionRecord : NSObject
@property (nonatomic, strong, readonly) id<UDExtension> extension;
@property (nonatomic, strong, readonly) NSBundle        *bundle;
/// When it is asked for what it brings a window (VS Code's activationEvents); nil: always.
@property (nonatomic, copy, nullable) NSArray<NSString *> *activationEvents;
- (instancetype)initWithExtension:(id<UDExtension>)ext bundle:(NSBundle *)bundle;
@end

@implementation UDExtensionRecord
- (instancetype)initWithExtension:(id<UDExtension>)ext bundle:(NSBundle *)bundle {
    self = [super init];
    if (!self) return nil;
    _extension = ext;
    _bundle    = bundle;
    return self;
}
@end

// ---------------------------------------------------------------------------
// MARK: - UDLanguageModeRegistry
// ---------------------------------------------------------------------------

@implementation UDLanguageModeRegistry {
    dispatch_queue_t         _queue;
    NSMutableArray           *_modes;             // NSMutableArray<UDLanguageMode *>, ordered
    NSMutableDictionary      *_byIdentifier;      // NSMutableDictionary<NSString *, UDLanguageMode *>
    NSMutableDictionary      *_byExtension;       // NSMutableDictionary<NSString *, NSMutableArray<UDLanguageMode *> *>, in registration order
    NSMutableDictionary      *_byFileName;        // whole names, lowercased, as _byExtension
    // Each folder's files.associations, the user's under "": NSMutableDictionary<NSString *, NSArray<@[glob, regex, identifier]> *>
    NSMutableDictionary      *_associations;
    UDLanguageMode           *_plaintextFallback;
    // Extension records in load order — used for deterministic reverse-order unload.
    NSMutableArray<UDExtensionRecord *> *_loadedExtensions;
    // Modes borrowing another's grammar, till every bundle is loaded: [info, bundle, extension].
    NSMutableArray<NSArray *> *_borrowers;
    // Every extension found, built in and installed: loaded, or why not.
    NSMutableArray<UDExtensionInfo *> *_extensionInfos;
}

+ (instancetype)sharedRegistry {
    static UDLanguageModeRegistry *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[UDLanguageModeRegistry alloc] _initWithBuiltins];
    });
    return instance;
}

// ---------------------------------------------------------------------------
// MARK: - Bundle loading
// ---------------------------------------------------------------------------

/// An extension found (built in, or installed): loaded, unless it can't be
/// (its problem said already), it is disabled, or the same bundle is loaded
/// already; what came of it kept (-extensionInfos).
- (void)_loadExtension:(UDExtensionInfo *)info {
    [_extensionInfos addObject:info];
    if (info.problem) {
        NSLog(@"UDLanguageModeRegistry: %@ not loaded: %@", info.identifier, info.problem);
        return;
    }
    if (info.disabled) return;
    NSString *bundleID = [NSBundle bundleWithPath:info.bundlePath].bundleIdentifier;
    for (UDExtensionInfo *other in _extensionInfos) {
        if (other == info || !other.loaded || !bundleID) continue;
        if ([[NSBundle bundleWithPath:other.bundlePath].bundleIdentifier isEqualToString:bundleID]) {
            info.problem = [NSString stringWithFormat:@"The same bundle (%@) is loaded from %@.", bundleID, other.bundlePath];
            return;
        }
    }
#ifdef _WIN32
    // an installed one's libraries are beside its DLL, in its bundle, where
    // Windows doesn't look (only beside UDCode.exe, and on PATH): that folder
    // searched too while NSBundle loads it. NSBundle must load it itself, not
    // find it loaded: it learns a bundle's classes as it loads its code, and
    // +bundleForClass: (its XIBs) answers from them.
    NSString *executable = [NSBundle bundleWithPath:info.bundlePath].executablePath;
    BOOL searched = NO;
    if (info.location == UDExtensionLocationInstalled && executable) {
        NSString *folder = [[executable stringByDeletingLastPathComponent] stringByReplacingOccurrencesOfString:@"/" withString:@"\\"];
        searched = SetDllDirectoryW((const wchar_t *)UDWideString(folder).bytes);
    }
#endif
    info.problem = [self _loadBundleAtPath:info.bundlePath name:info.displayName];
#ifdef _WIN32
    if (searched) SetDllDirectoryW(NULL);
#endif
    info.loaded = info.problem == nil;
}

- (NSArray<UDExtensionInfo *> *)extensionInfos {
    __block NSArray *infos;
    dispatch_sync(_queue, ^{
        infos = [self->_extensionInfos copy];
    });
    return infos;
}

/// Loads one grammar bundle and registers all language modes it declares.
///
/// The bundle's LanguageInfo.plist must contain a "languageModes" array.  Each
/// element is a dictionary describing one language mode.  The extension's
/// -languageFuncForIdentifier: is called for each mode's identifier to obtain
/// the grammar's C function pointer.
///
/// Extensions that provide zero language modes (e.g. theme bundles) are still
/// loaded and their lifecycle methods are called, but no modes are registered.
- (nullable NSString *)_loadBundleAtPath:(NSString *)bundlePath name:(NSString *)name {
    NSBundle *bundle = [NSBundle bundleWithPath:bundlePath];
    if (!bundle) {
        NSLog(@"UDLanguageModeRegistry: bundle not found: %@", bundlePath);
        return @"It isn't a bundle.";
    }

    // ── Step 1: Read LanguageInfo.plist without loading executable ────────
    NSString *plistPath = [bundle pathForResource:@"LanguageInfo" ofType:@"plist"];
    if (!plistPath) {
        NSLog(@"UDLanguageModeRegistry: LanguageInfo.plist missing in %@",
              bundlePath.lastPathComponent);
        return @"It has no LanguageInfo.plist.";
    }
    NSDictionary *rootInfo = [NSDictionary dictionaryWithContentsOfFile:plistPath];
    if (!rootInfo) {
        NSLog(@"UDLanguageModeRegistry: failed to parse LanguageInfo.plist in %@",
              bundlePath.lastPathComponent);
        return @"Its LanguageInfo.plist can't be read.";
    }

    NSArray *languageModes = rootInfo[@"languageModes"];
    if (![languageModes isKindOfClass:[NSArray class]]) {
        NSLog(@"UDLanguageModeRegistry: LanguageInfo.plist in %@ missing 'languageModes' array",
              bundlePath.lastPathComponent);
        return @"Its LanguageInfo.plist has no languageModes.";
    }

    // ── Step 2: Load bundle executable and get extension instance ─────────
    NSError *loadError = nil;
    if (![bundle loadAndReturnError:&loadError]) {
        NSLog(@"UDLanguageModeRegistry: failed to load %@: %@",
              bundlePath.lastPathComponent, loadError);
        return [NSString stringWithFormat:@"Its code couldn't be loaded (built for another platform, or a library it needs is missing): %@",
                                          loadError.localizedDescription ?: @"no reason given"];
    }

    Class principalClass = bundle.principalClass;
    if (!principalClass) {
        NSLog(@"UDLanguageModeRegistry: no principal class in %@",
              bundlePath.lastPathComponent);
        return @"It has no principal class.";
    }
    if (![principalClass conformsToProtocol:@protocol(UDExtension)]) {
        NSLog(@"UDLanguageModeRegistry: principal class %@ in %@ does not conform to UDExtension",
              NSStringFromClass(principalClass), bundlePath.lastPathComponent);
        return @"Its principal class isn't a UDExtension.";
    }

    id<UDExtension> ext = [[principalClass alloc] init];
    if (!ext) {
        NSLog(@"UDLanguageModeRegistry: failed to init principal class in %@",
              bundlePath.lastPathComponent);
        return @"Its principal class couldn't be made.";
    }

    // Retain the extension and call the load lifecycle hook.
    UDExtensionRecord *record = [[UDExtensionRecord alloc] initWithExtension:ext bundle:bundle];
    NSArray *events = rootInfo[@"activationEvents"];
    if ([events isKindOfClass:[NSArray class]]) record.activationEvents = events;
    [_loadedExtensions addObject:record];
    [ext extensionDidLoad:bundle];
    // its commands' titles and its menus' entries (VS Code's contributes)
    if (rootInfo[@"contributes"]) [[UDCommandRegistry sharedRegistry] addContributions:rootInfo[@"contributes"] source:name];

    // ── Step 3: Register each language mode declared in the plist ─────────
    // (a mode borrowing another's grammar once every bundle is loaded)
    for (NSDictionary *modeInfo in languageModes) {
        if (![modeInfo isKindOfClass:[NSDictionary class]]) continue;
        if ([modeInfo[@"grammarOf"] length]) {
            [_borrowers addObject:@[ modeInfo, bundle, ext ]];
            continue;
        }
        [self _registerModeOf:modeInfo bundle:bundle extension:ext lender:nil];
    }
    return nil;
}

/// The mode @a modeInfo declares, of @a bundle's extension @a ext: its
/// grammar its extension's, or @a lender's (a mode's "grammarOf"), with
/// the lender's queries where it has none of its own.
- (void)_registerModeOf:(NSDictionary *)modeInfo bundle:(NSBundle *)bundle extension:(id)ext lender:(nullable UDLanguageMode *)lender {
    NSString *identifier  = modeInfo[@"identifier"];
    NSString *displayName = modeInfo[@"displayName"];
    NSArray  *extensions  = modeInfo[@"fileExtensions"];
    NSString *lspID       = modeInfo[@"lspLanguageID"];

    if (!identifier.length || !displayName.length) {
        NSLog(@"UDLanguageModeRegistry: mode entry in %@ missing identifier/displayName",
              bundle.bundlePath.lastPathComponent);
        return;
    }

    // Load .scm query files from the bundle's Resources directory.
    NSString *highlightsQuery = nil;
    NSString *indentsQuery    = nil;

    NSString *hiFile = modeInfo[@"highlightsQueryFile"];
    NSString *inFile = modeInfo[@"indentsQueryFile"];

    if (hiFile.length) {
        NSString *qpath = [bundle pathForResource:hiFile.stringByDeletingPathExtension
                                           ofType:hiFile.pathExtension];
        if (qpath) {
            highlightsQuery = [NSString stringWithContentsOfFile:qpath
                                                        encoding:NSUTF8StringEncoding
                                                           error:nil];
        }
    }
    if (inFile.length) {
        NSString *qpath = [bundle pathForResource:inFile.stringByDeletingPathExtension
                                           ofType:inFile.pathExtension];
        if (qpath) {
            indentsQuery = [NSString stringWithContentsOfFile:qpath
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil];
        }
    }

    // Ask the extension for the grammar C function: the lender's, borrowed.
    LanguageFunc langFunc = lender ? lender.languageFunc : (LanguageFunc)[ext languageFuncForIdentifier:identifier];
    if (lender) {
        highlightsQuery = highlightsQuery ?: lender.highlightsQuery;
        indentsQuery = indentsQuery ?: lender.indentsQuery;
    }

    // Ask the extension for the language server command (optional method).
    NSArray<NSString *> *serverCmd = nil;
    if ([ext respondsToSelector:@selector(languageServerCommandForIdentifier:)]) {
        serverCmd = [(id<UDExtension>)ext languageServerCommandForIdentifier:identifier];
    }

    // Ask the extension for a language-specific key handler (optional method).
    id<UDLanguageKeyHandler> keyHandler = nil;
    if ([ext respondsToSelector:@selector(keyHandlerForIdentifier:)]) {
        keyHandler = [(id<UDExtension>)ext keyHandlerForIdentifier:identifier];
    }

    // Load language configuration from the mode entry dict.
    UDLanguageConfiguration *config =
        [UDLanguageConfiguration configurationFromDictionary:modeInfo];

    NSString *defaultText = sDefaultTexts()[identifier] ?: @"";

    UDLanguageMode *mode = [[UDLanguageMode alloc]
        initWithIdentifier:identifier
               displayName:displayName
            fileExtensions:extensions ?: @[]
              languageFunc:langFunc
           highlightsQuery:highlightsQuery
              indentsQuery:indentsQuery
             lspLanguageID:lspID
     languageServerCommand:serverCmd
    defaultNewDocumentText:defaultText
        languageConfiguration:config
                 keyHandler:keyHandler
                  extension:ext];
    mode.reportsParseErrors = [modeInfo[@"reportsParseErrors"] boolValue];
    mode.fileNames = [modeInfo[@"fileNames"] isKindOfClass:[NSArray class]] ? modeInfo[@"fileNames"] : @[];
    mode.firstLine = [modeInfo[@"firstLine"] isKindOfClass:[NSString class]] ? modeInfo[@"firstLine"] : nil;
    mode.languageServerSchemes = [modeInfo[@"languageServerSchemes"] isKindOfClass:[NSArray class]] ? modeInfo[@"languageServerSchemes"] : @[ @"file" ];
    NSString *outlineFile = modeInfo[@"outlineQueryFile"];
    NSString *outlinePath = outlineFile.length ? [bundle pathForResource:outlineFile.stringByDeletingPathExtension
                                                                  ofType:outlineFile.pathExtension] : nil;
    if (outlinePath) mode.outlineQuery = [NSString stringWithContentsOfFile:outlinePath encoding:NSUTF8StringEncoding error:nil];
    else if (lender) mode.outlineQuery = lender.outlineQuery;

    [self _registerModeUnsafe:mode];
}

- (instancetype)_initWithBuiltins {
    self = [super init];
    if (!self) return nil;

    _queue             = dispatch_queue_create("org.underivable.language-mode-registry",
                                               DISPATCH_QUEUE_CONCURRENT);
    _modes             = [NSMutableArray array];
    _byIdentifier      = [NSMutableDictionary dictionary];
    _byExtension       = [NSMutableDictionary dictionary];
    _byFileName        = [NSMutableDictionary dictionary];
    _associations      = [NSMutableDictionary dictionary];
    _loadedExtensions  = [NSMutableArray array];
    _borrowers         = [NSMutableArray array];
    _extensionInfos    = [NSMutableArray array];

    // Plain text — the universal fallback, registered first.
    _plaintextFallback = [[UDLanguageMode alloc]
        initWithIdentifier:@"plaintext"
               displayName:@"Plain Text"
            fileExtensions:@[@"txt", @"text"]
              languageFunc:NULL
           highlightsQuery:nil
              indentsQuery:nil
             lspLanguageID:nil
     languageServerCommand:nil
    defaultNewDocumentText:@""
        languageConfiguration:[UDLanguageConfiguration emptyConfiguration]
                 keyHandler:nil
                  extension:nil];
    [self _registerModeUnsafe:_plaintextFallback];

    // Every grammar bundle in the app's PlugIns folder: UDCodeKit's, and any
    // the app adds of its own (UDQuakeTools' idScript). Or in the folders
    // $UD_PLUGINS_PATH names, as PATH separates them (':', Windows' ';'): a test runner (xctest on
    // GNUstep) is no app. Sorted by name, so the order does not depend on
    // the file system's. LanguageInfo.plist in each bundle is read before
    // any bundle code runs.
    NSString *searchPath = [[NSProcessInfo processInfo] environment][@"UD_PLUGINS_PATH"]
        ?: [[NSBundle mainBundle] builtInPlugInsPath];
    NSMutableArray<UDExtensionInfo *> *found = [NSMutableArray array];
    for (NSString *plugInsPath in [searchPath componentsSeparatedByString:UDPathListSeparator()]) {
        if (plugInsPath.length == 0) continue;
        NSArray<NSString *> *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:plugInsPath error:NULL]
            sortedArrayUsingSelector:@selector(compare:)];
        for (NSString *name in names) {
            if (![name.pathExtension isEqualToString:@"bundle"]) continue;
            [found addObject:[UDInstalledExtensions builtInAtPath:[plugInsPath stringByAppendingPathComponent:name]]];
        }
    }
    // then those installed (~/.udcode/extensions), as VS Code's: one with a
    // built in one's id, or its bundle's, takes its place; those uninstalled
    // removed first, the packages UDCode is shipped with (its
    // Resources/Extensions) installed the first time
    [UDInstalledExtensions removeUninstalled];
    NSString *shipped = [[NSProcessInfo processInfo] environment][@"UD_SHIPPED_EXTENSIONS_PATH"]
        ?: [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent:@"Extensions"];
    [UDExtensionUpdates installShippedPackagesInFolder:shipped];
    for (UDExtensionInfo *installed in [UDInstalledExtensions installed]) {
        NSString *bundleID = [NSBundle bundleWithPath:installed.bundlePath].bundleIdentifier.lowercaseString;
        for (UDExtensionInfo *builtIn in [found copy]) {
            if (builtIn.location != UDExtensionLocationBuiltIn || installed.problem) continue;
            if ([builtIn.identifier isEqualToString:installed.identifier] || (bundleID && [builtIn.identifier isEqualToString:bundleID])) {
                builtIn.problem = [NSString stringWithFormat:@"%@ (installed) takes its place.", installed.identifier];
                [_extensionInfos addObject:builtIn];
                [found removeObject:builtIn];
            }
        }
        [found addObject:installed];
    }
    for (UDExtensionInfo *info in found) [self _loadExtension:info];
    // the modes borrowing another's grammar ("grammarOf"): every bundle's loaded
    for (NSArray *borrower in _borrowers) {
        UDLanguageMode *lender = _byIdentifier[borrower[0][@"grammarOf"]];
        if (!lender) NSLog(@"UDLanguageModeRegistry: %@ borrows the grammar of %@, which no bundle has", borrower[0][@"identifier"],
                           borrower[0][@"grammarOf"]);
        [self _registerModeOf:borrower[0] bundle:borrower[1] extension:borrower[2] lender:lender];
    }
    [_borrowers removeAllObjects];

    return self;
}

// ---------------------------------------------------------------------------
// MARK: - Lifecycle
// ---------------------------------------------------------------------------

- (NSURL *)mainFileOfPackageAtURL:(NSURL *)url {
    for (id<UDExtension> extension in self.extensions) {
        if (![extension respondsToSelector:@selector(mainFileOfPackageAtURL:)]) continue;
        NSURL *file = [extension mainFileOfPackageAtURL:url];
        if (file) return file;
    }
    return nil;
}

- (NSURL *)packageOfFileAtURL:(NSURL *)fileURL {
    if (!fileURL.isFileURL) return nil;
    NSString *path = [fileURL.path stringByStandardizingPath];
    NSString *folder = [path stringByDeletingLastPathComponent];
    while (folder.length > 1) {
        NSURL *package = [NSURL fileURLWithPath:folder isDirectory:YES];
        NSURL *file = [self mainFileOfPackageAtURL:package];
        if ([[file.path stringByStandardizingPath] isEqualToString:path]) return package;
        NSString *up = [folder stringByDeletingLastPathComponent];
        if ([up isEqualToString:folder]) break;
        folder = up;
    }
    return nil;
}

- (NSArray<id<UDExtension>> *)extensions {
    __block NSArray *extensions;
    dispatch_sync(_queue, ^{
        extensions = [self->_loadedExtensions valueForKey:@"extension"];
    });
    return extensions;
}

- (void)registerExtension:(id<UDExtension>)extension {
    [self registerExtension:extension activationEvents:nil];
}

- (void)registerExtension:(id<UDExtension>)extension activationEvents:(NSArray<NSString *> *)events {
    NSBundle *bundle = [NSBundle mainBundle];
    UDExtensionRecord *record = [[UDExtensionRecord alloc] initWithExtension:extension bundle:bundle];
    record.activationEvents = events;
    dispatch_sync(_queue, ^{
        [self->_loadedExtensions addObject:record];
    });
    [extension extensionDidLoad:bundle];
}

/// Whether something under @a folder matches @a parts, a glob's names from
/// @a index on: each name's * and ? within it, "**" any folders between
/// (none too). Hidden folders are not looked in, and a search stops after
/// @a budget entries, as VS Code's gives up.
static BOOL UDFolderMatches(NSString *folder, NSArray<NSString *> *parts, NSUInteger index, NSInteger *budget) {
    if (index >= parts.count) return NO;
    NSString *part = parts[index];
    BOOL last = index + 1 == parts.count;
    if ([part isEqualToString:@"**"]) {
        if (UDFolderMatches(folder, parts, index + 1, budget)) return YES;   // no folders between
    }
    NSPredicate *matches = [NSPredicate predicateWithFormat:@"SELF LIKE %@", part];
    for (NSString *entry in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]) {
        if (--*budget < 0) return NO;
        NSString *path = [folder stringByAppendingPathComponent:entry];
        BOOL directory = NO;
        [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory];
        if ([part isEqualToString:@"**"]) {
            if (directory && ![entry hasPrefix:@"."] && UDFolderMatches(path, parts, index, budget)) return YES;
            continue;
        }
        if (![matches evaluateWithObject:entry]) continue;
        if (last) return YES;
        if (directory && UDFolderMatches(path, parts, index + 1, budget)) return YES;
    }
    return NO;
}

/// Whether a file or folder matching @a glob (VS Code's workspaceContains:
/// "*.qworkspace" at the top, "**/x.json" anywhere) is in @a folder.
static BOOL UDFolderContains(NSString *folder, NSString *glob) {
    NSInteger budget = 10000;
    return UDFolderMatches(folder, [glob componentsSeparatedByString:@"/"], 0, &budget);
}

- (NSArray<id<UDExtension>> *)extensionsActiveInFolder:(NSURL *)folder {
    __block NSArray<UDExtensionRecord *> *records;
    dispatch_sync(_queue, ^{
        records = [self->_loadedExtensions copy];
    });
    NSMutableArray<id<UDExtension>> *active = [NSMutableArray array];
    for (UDExtensionRecord *record in records) {
        BOOL activated = record.activationEvents == nil;
        for (NSString *event in record.activationEvents) {
            if (activated) break;
            if ([event isEqualToString:@"*"]) activated = YES;
            else if ([event hasPrefix:@"workspaceContains:"] && folder.isFileURL) {
                activated = UDFolderContains(folder.path, [event substringFromIndex:@"workspaceContains:".length]);
            }
        }
        if (activated) [active addObject:record.extension];
    }
    return active;
}

- (void)unloadAllExtensions {
    // Notify extensions in reverse load order (last loaded → first unloaded).
    NSArray<UDExtensionRecord *> *reversed =
        [[_loadedExtensions reverseObjectEnumerator] allObjects];

    for (UDExtensionRecord *record in reversed) {
        [record.extension extensionWillUnload:record.bundle];
    }

    // Release all retained extension records.
    // Their -dealloc methods may run at a later, non-deterministic time
    // (see UDExtension.h for details on teardown semantics).
    [_loadedExtensions removeAllObjects];
}

// ---------------------------------------------------------------------------
// MARK: - Registration
// ---------------------------------------------------------------------------

- (void)registerMode:(UDLanguageMode *)mode {
    NSParameterAssert(mode);
    dispatch_barrier_async(_queue, ^{
        [self _registerModeUnsafe:mode];
    });
}

/// Must be called on a context that already holds the barrier (or during init).
- (void)_registerModeUnsafe:(UDLanguageMode *)mode {
    // Replace an existing mode with the same identifier if present.
    UDLanguageMode *existing = _byIdentifier[mode.identifier];
    if (existing) {
        NSUInteger idx = [_modes indexOfObject:existing];
        if (idx != NSNotFound) [_modes removeObjectAtIndex:idx];
        for (NSMutableArray *modes in _byExtension.allValues) [modes removeObjectIdenticalTo:existing];
        for (NSMutableArray *modes in _byFileName.allValues) [modes removeObjectIdenticalTo:existing];
    }

    [_modes addObject:mode];
    _byIdentifier[mode.identifier] = mode;

    for (NSString *ext in mode.fileExtensions) {
        NSString *key = ext.lowercaseString;
        NSMutableArray *modes = _byExtension[key] ?: (_byExtension[key] = [NSMutableArray array]);
        [modes removeObjectIdenticalTo:mode];
        [modes addObject:mode];
    }
    for (NSString *fileName in mode.fileNames) {
        NSString *name = fileName.lowercaseString;
        NSMutableArray *modes = _byFileName[name] ?: (_byFileName[name] = [NSMutableArray array]);
        [modes removeObjectIdenticalTo:mode];
        [modes addObject:mode];
    }
}

/// The beginning of the file at @a fileURL, as text: enough for its first line.
static NSString *UDHeadOfFile(NSURL *fileURL) {
    if (!fileURL.isFileURL) return nil;
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:fileURL.path];
    NSData *head = [file readDataOfLength:1024];
    [file closeFile];
    if (!head.length) return nil;
    return [[NSString alloc] initWithData:head encoding:NSUTF8StringEncoding]
        ?: [[NSString alloc] initWithData:head encoding:NSISOLatin1StringEncoding];
}

// ---------------------------------------------------------------------------
// MARK: - Lookup
// ---------------------------------------------------------------------------

- (UDLanguageMode *)modeForIdentifier:(NSString *)identifier {
    __block UDLanguageMode *result;
    dispatch_sync(_queue, ^{
        result = self->_byIdentifier[identifier] ?: self->_plaintextFallback;
    });
    return result;
}

- (UDLanguageMode *)modeForFileExtension:(NSString *)extension {
    if (!extension.length) return _plaintextFallback;
    __block UDLanguageMode *mode;
    dispatch_sync(_queue, ^{
        mode = [self->_byExtension[extension.lowercaseString] lastObject];
    });
    return mode ?: _plaintextFallback;
}

- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL {
    return [self modeForFileURL:fileURL text:nil];
}

- (UDLanguageMode *)modeForFileURL:(nullable NSURL *)fileURL text:(nullable NSString *)text {
    NSString *path = fileURL.URLByStandardizingPath.path, *name = fileURL.lastPathComponent.lowercaseString;
    __block UDLanguageMode *mode = nil;
    dispatch_sync(_queue, ^{
        NSString *associated = path.length ? [self _associatedIdentifierOfPath:path] : nil;
        if (associated) mode = self->_byIdentifier[associated];
        if (!mode && name.length) mode = [self->_byFileName[name] lastObject];
        if (!mode && name.length) mode = [self _modeOfExtensionOfName:name];
    });
    if (mode) return mode;
    if (!text) text = UDHeadOfFile(fileURL);
    if (text.length) {
        dispatch_sync(_queue, ^{
            for (UDLanguageMode *candidate in self->_modes.reverseObjectEnumerator) {
                if ([candidate isForFirstLineOfText:text]) { mode = candidate; break; }
            }
        });
    }
    return mode ?: _plaintextFallback;
}

/// The last registered mode for the longest extension @a name (lowercased)
/// ends with, as VS Code's ("x.d.ts": "d.ts" before "ts"). On the queue.
- (nullable UDLanguageMode *)_modeOfExtensionOfName:(NSString *)name {
    for (NSUInteger i = 0; i < name.length; i++) {
        if ([name characterAtIndex:i] != '.') continue;
        UDLanguageMode *mode = [_byExtension[[name substringFromIndex:i + 1]] lastObject];
        if (mode) return mode;
    }
    return nil;
}

// ---------------------------------------------------------------------------
// MARK: - files.associations
// ---------------------------------------------------------------------------

/// VS Code's glob as a regular expression, case ignored: * and ? within a
/// name, ** any names (none too), {a,b} either, [...] one of the characters
/// ([!...] none of them). nil: no pattern (a brace not closed).
static NSRegularExpression *UDRegexOfGlob(NSString *glob) {
    NSMutableString *pattern = [NSMutableString stringWithString:@"^"];
    NSUInteger length = glob.length;
    NSInteger braces = 0;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [glob characterAtIndex:i];
        if (c == '*' && i + 1 < length && [glob characterAtIndex:i + 1] == '*') {
            i++;
            if (i + 1 < length && [glob characterAtIndex:i + 1] == '/') {
                i++;
                [pattern appendString:@"(?:.*/)?"];
            } else {
                [pattern appendString:@".*"];
            }
        } else if (c == '*') {
            [pattern appendString:@"[^/]*"];
        } else if (c == '?') {
            [pattern appendString:@"[^/]"];
        } else if (c == '{') {
            braces++;
            [pattern appendString:@"(?:"];
        } else if (c == '}' && braces) {
            braces--;
            [pattern appendString:@")"];
        } else if (c == ',' && braces) {
            [pattern appendString:@"|"];
        } else if (c == '[' && [glob rangeOfString:@"]" options:0 range:NSMakeRange(i + 1, length - i - 1)].location != NSNotFound) {
            NSUInteger close = [glob rangeOfString:@"]" options:0 range:NSMakeRange(i + 1, length - i - 1)].location;
            NSString *set = [glob substringWithRange:NSMakeRange(i + 1, close - i - 1)];
            if ([set hasPrefix:@"!"]) set = [@"^" stringByAppendingString:[set substringFromIndex:1]];
            [pattern appendFormat:@"[%@]", [set stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]];
            i = close;
        } else {
            [pattern appendString:[NSRegularExpression escapedPatternForString:[NSString stringWithCharacters:&c length:1]]];
        }
    }
    if (braces) return nil;
    [pattern appendString:@"$"];
    return [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:NULL];
}

- (void)setFileAssociations:(nullable NSDictionary<NSString *, NSString *> *)associations ofFolderURL:(nullable NSURL *)folderURL {
    NSMutableArray *compiled = [NSMutableArray array];
    for (NSString *glob in associations) {
        NSString *identifier = associations[glob];
        if (![glob isKindOfClass:[NSString class]] || !glob.length || ![identifier isKindOfClass:[NSString class]]) continue;
        NSRegularExpression *regex = UDRegexOfGlob(glob);
        if (regex) [compiled addObject:@[ glob, regex, identifier ]];
    }
    NSString *folder = folderURL ? folderURL.URLByStandardizingPath.path : @"";
    if (folderURL && !folder.length) return;
    dispatch_barrier_sync(_queue, ^{
        self->_associations[folder] = compiled.count ? compiled : nil;
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:UDLanguageModeAssociationsDidChangeNotification object:self];
}

/// The language identifier files.associations give the file at @a path:
/// the user's and the innermost folder's holding it, the folder's for a glob
/// both have (VS Code's settings merged); of those, the longest glob that
/// matches (one with a / against the path, any other against the name).
/// nil: none. On the queue.
- (nullable NSString *)_associatedIdentifierOfPath:(NSString *)path {
    NSString *folder = nil;
    for (NSString *candidate in _associations) {
        if (!candidate.length) continue;
        NSString *prefix = [candidate hasSuffix:@"/"] ? candidate : [candidate stringByAppendingString:@"/"];
        if ([path hasPrefix:prefix] && candidate.length > folder.length) folder = candidate;
    }
    NSMutableArray *associations = [NSMutableArray arrayWithArray:folder ? _associations[folder] : @[]];
    NSMutableSet *globs = [NSMutableSet set];
    for (NSArray *association in associations) [globs addObject:association[0]];
    for (NSArray *association in _associations[@""]) {
        if (![globs containsObject:association[0]]) [associations addObject:association];
    }
    NSString *name = path.lastPathComponent, *matched = nil, *identifier = nil;
    for (NSArray *association in associations) {
        NSString *glob = association[0];
        if (matched && glob.length <= matched.length) continue;
        NSString *target = [glob containsString:@"/"] ? path : name;
        if ([association[1] firstMatchInString:target options:0 range:NSMakeRange(0, target.length)]) {
            matched = glob;
            identifier = association[2];
        }
    }
    return identifier;
}

// ---------------------------------------------------------------------------
// MARK: - Enumeration
// ---------------------------------------------------------------------------

- (NSArray<UDLanguageMode *> *)allModes {
    __block NSArray *result;
    dispatch_sync(_queue, ^{
        result = [self->_modes copy];
    });
    return result;
}

- (NSArray<UDLanguageMode *> *)modesByName {
    return [self.allModes sortedArrayUsingComparator:^NSComparisonResult(UDLanguageMode *a, UDLanguageMode *b) {
        return [a.displayName caseInsensitiveCompare:b.displayName];
    }];
}

@end
