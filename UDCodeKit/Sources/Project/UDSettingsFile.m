/*---------------------------------------------------------------------------------------------
 *  UDSettingsFile.m
 *--------------------------------------------------------------------------------------------*/

#import "UDSettingsFile.h"
#import "UDTasks.h"
#import "UDSyntaxNode.h"
#import "UDLanguageModeRegistry.h"
#import "UDLanguageMode.h"

static NSString * const UDFileAssociationsKey = @"files.associations";
static NSString * const UDSettingsIndent = @"    ";

@implementation UDSettingsFile

+ (instancetype)userSettings {
#if defined(__APPLE__)
    NSString *base = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
#elif defined(_WIN32)
    NSString *base = [[NSProcessInfo processInfo] environment][@"APPDATA"];
#else
    NSString *base = [[NSProcessInfo processInfo] environment][@"XDG_CONFIG_HOME"];
    if (!base.length) base = [NSHomeDirectory() stringByAppendingPathComponent:@".config"];
#endif
    if (!base.length) base = NSHomeDirectory();
    NSString *path = [[[base stringByAppendingPathComponent:@"UDCode"] stringByAppendingPathComponent:@"User"]
                      stringByAppendingPathComponent:@"settings.json"];
    return [[self alloc] initWithURL:[NSURL fileURLWithPath:path]];
}

+ (instancetype)settingsOfFolderURL:(NSURL *)folderURL {
    return [[self alloc] initWithURL:[[folderURL URLByAppendingPathComponent:@".vscode"] URLByAppendingPathComponent:@"settings.json"]];
}

- (instancetype)initWithURL:(NSURL *)url {
    if (!(self = [super init])) return nil;
    _URL = [url copy];
    return self;
}

- (NSDictionary *)settings {
    id settings = [UDTasks objectOfJSONC:[NSData dataWithContentsOfURL:_URL] ?: [NSData data]];
    return [settings isKindOfClass:[NSDictionary class]] ? settings : @{};
}

- (NSDictionary<NSString *, NSString *> *)fileAssociations {
    id associations = self.settings[UDFileAssociationsKey];
    return [associations isKindOfClass:[NSDictionary class]] ? associations : @{};
}

- (BOOL)setFileAssociation:(NSString *)identifier forGlob:(NSString *)glob error:(NSError **)error {
    NSString *text = [NSString stringWithContentsOfURL:_URL encoding:NSUTF8StringEncoding error:NULL] ?: @"";
    NSString *edited = [UDSettingsFile text:text settingFileAssociation:identifier forGlob:glob];
    if (!edited) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
                                            userInfo:@{ NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ can't be changed: it isn't a settings object.", _URL.path],
                                                        NSFilePathErrorKey: _URL.path }];
        return NO;
    }
    NSURL *folder = _URL.URLByDeletingLastPathComponent;
    if (![[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) return NO;
    return [edited writeToURL:_URL atomically:YES encoding:NSUTF8StringEncoding error:error];
}

// ---------------------------------------------------------------------------
// MARK: - Editing the text
// ---------------------------------------------------------------------------

/// @a value as a JSON string, a / as itself (as VS Code writes it).
static NSString *UDJSONString(NSString *value) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:NULL];
    NSString *array = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *string = [array substringWithRange:NSMakeRange(1, array.length - 2)];
    return [string stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"];
}

/// The string a JSON string node's text stands for.
static NSString *UDStringOfNode(UDSyntaxNode *node, NSString *text) {
    if (![node.type isEqualToString:@"string"]) return nil;
    NSString *json = [NSString stringWithFormat:@"[%@]", [text substringWithRange:node.range]];
    NSArray *array = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    return [array isKindOfClass:[NSArray class]] && [array.firstObject isKindOfClass:[NSString class]] ? array.firstObject : nil;
}

/// The pair of @a object whose key is @a key; nil: none.
static UDSyntaxNode *UDPairOfObject(UDSyntaxNode *object, NSString *key, NSString *text) {
    for (UDSyntaxNode *pair in object.namedChildren) {
        if ([pair.type isEqualToString:@"pair"] && [UDStringOfNode([pair childForField:@"key"], text) isEqualToString:key]) return pair;
    }
    return nil;
}

/// Whether @a node's text is a comma alone (an ERROR node's, for JSONC's
/// trailing comma, which the JSON grammar has no place for).
static BOOL UDIsComma(UDSyntaxNode *node, NSString *text) {
    NSString *own = node ? [text substringWithRange:node.range] : @"";
    return [[own stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] isEqualToString:@","];
}

/// Whether @a node's errors are trailing commas only.
static BOOL UDHasErrorsButCommas(UDSyntaxNode *node, NSString *text) {
    if (!node.hasError) return NO;
    if (node.missing) return YES;
    if (node.error) return !UDIsComma(node, text);
    for (UDSyntaxNode *child in node.children) {
        if (UDHasErrorsButCommas(child, text)) return YES;
    }
    return NO;
}

/// The blank space at the start of the line @a location is on, up to it.
static NSString *UDIndentAt(NSString *text, NSUInteger location) {
    NSUInteger start = [text lineRangeForRange:NSMakeRange(location, 0)].location;
    NSUInteger end = start;
    while (end < location && ([text characterAtIndex:end] == ' ' || [text characterAtIndex:end] == '\t')) end++;
    return [text substringWithRange:NSMakeRange(start, end - start)];
}

/// @a entry ("key": value) added to @a object in @a text, after its last
/// pair (and its comma, if it has one), indented as that pair; an empty
/// object's on a line of its own, one indent in.
static NSString *UDTextAddingEntry(NSString *text, UDSyntaxNode *object, NSString *entry) {
    NSArray *pairs = [object.namedChildren filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == 'pair'"]];
    UDSyntaxNode *last = [pairs lastObject];
    NSMutableString *edited = [text mutableCopy];
    if (last) {
        NSString *indent = UDIndentAt(text, last.range.location);
        NSUInteger index = [object.children indexOfObjectIdenticalTo:last];
        UDSyntaxNode *next = index + 1 < object.children.count ? object.children[index + 1] : nil;
        if (UDIsComma(next, text)) {
            [edited insertString:[NSString stringWithFormat:@"\n%@%@,", indent, entry] atIndex:NSMaxRange(next.range)];
        } else {
            [edited insertString:[NSString stringWithFormat:@",\n%@%@", indent, entry] atIndex:NSMaxRange(last.range)];
        }
        return edited;
    }
    NSString *outer = UDIndentAt(text, object.range.location);
    NSRange inside = NSMakeRange(object.range.location + 1, object.range.length - 2);
    NSString *between = [text substringWithRange:inside];
    NSString *added = [NSString stringWithFormat:@"\n%@%@%@", outer, UDSettingsIndent, entry];
    if (![between stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length) {
        [edited replaceCharactersInRange:inside withString:[added stringByAppendingFormat:@"\n%@", outer]];
    } else {
        [edited insertString:added atIndex:inside.location];
    }
    return edited;
}

+ (NSString *)text:(NSString *)text settingFileAssociation:(NSString *)identifier forGlob:(NSString *)glob {
    NSString *entry = [NSString stringWithFormat:@"%@: %@", UDJSONString(glob), UDJSONString(identifier)];
    if (![text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length) {
        return [NSString stringWithFormat:@"{\n%@%@: {\n%@%@%@\n%@}\n}\n", UDSettingsIndent, UDJSONString(UDFileAssociationsKey),
                                          UDSettingsIndent, UDSettingsIndent, entry, UDSettingsIndent];
    }
    UDLanguageMode *json = [[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:@"json"];
    UDSyntaxNode *root = [json syntaxTreeOfText:text];
    if (!root || UDHasErrorsButCommas(root, text)) return nil;
    UDSyntaxNode *settings = nil;
    for (UDSyntaxNode *node in root.namedChildren) {
        if ([node.type isEqualToString:@"object"]) settings = node;
    }
    if (!settings) return nil;
    UDSyntaxNode *associations = UDPairOfObject(settings, UDFileAssociationsKey, text);
    UDSyntaxNode *value = [associations childForField:@"value"];
    if (![value.type isEqualToString:@"object"]) {
        UDSyntaxNode *last = associations ?: [[settings.namedChildren filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == 'pair'"]] lastObject];
        NSString *indent = last ? UDIndentAt(text, last.range.location)
                                : [UDIndentAt(text, settings.range.location) stringByAppendingString:UDSettingsIndent];
        NSString *object = [NSString stringWithFormat:@"{\n%@%@%@\n%@}", indent, UDSettingsIndent, entry, indent];
        if (value) {
            return [text stringByReplacingCharactersInRange:value.range withString:object];
        }
        return UDTextAddingEntry(text, settings, [NSString stringWithFormat:@"%@: %@", UDJSONString(UDFileAssociationsKey), object]);
    }
    UDSyntaxNode *existing = [UDPairOfObject(value, glob, text) childForField:@"value"];
    if (existing) return [text stringByReplacingCharactersInRange:existing.range withString:UDJSONString(identifier)];
    return UDTextAddingEntry(text, value, entry);
}

@end
