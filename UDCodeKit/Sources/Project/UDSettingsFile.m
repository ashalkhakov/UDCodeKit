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
    return [self setValue:identifier atPath:@[ UDFileAssociationsKey, glob ] error:error];
}

- (BOOL)setValue:(id)value atPath:(NSArray<NSString *> *)path error:(NSError **)error {
    NSString *text = [NSString stringWithContentsOfURL:_URL encoding:NSUTF8StringEncoding error:NULL] ?: @"";
    return [self _writeText:[UDSettingsFile text:text settingValue:value atPath:path] over:text error:error];
}

- (BOOL)setSettings:(NSDictionary *)settings error:(NSError **)error {
    NSString *text = [NSString stringWithContentsOfURL:_URL encoding:NSUTF8StringEncoding error:NULL] ?: @"";
    NSDictionary *now = self.settings;
    NSMutableArray<NSString *> *keys = [[now allKeys] mutableCopy];
    for (NSString *key in settings) {
        if (![keys containsObject:key]) [keys addObject:key];
    }
    NSString *edited = text;
    for (NSString *key in keys) {
        if ([now[key] isEqual:settings[key]]) continue;
        edited = [UDSettingsFile text:edited settingValue:settings[key] atPath:@[ key ]];
        if (!edited) break;
    }
    return [self _writeText:edited over:text error:error];
}

/// @a edited written in place of @a text (nothing when they are the same);
/// nil: @a text could not be edited.
- (BOOL)_writeText:(NSString *)edited over:(NSString *)text error:(NSError **)error {
    if (!edited) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
                                            userInfo:@{ NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ can't be changed: it isn't a settings object.", _URL.path],
                                                        NSFilePathErrorKey: _URL.path }];
        return NO;
    }
    if ([edited isEqualToString:text]) return YES;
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

/// @a value (a property list of JSON's kinds) as JSON text, an object's or
/// an array's entries each on a line of its own, one indent in from
/// @a indent, an object's in its keys' order.
static NSString *UDJSONText(id value, NSString *indent) {
    if ([value isKindOfClass:[NSString class]]) return UDJSONString(value);
    NSString *inner = [indent stringByAppendingString:UDSettingsIndent];
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    if ([value isKindOfClass:[NSDictionary class]]) {
        for (NSString *key in [[value allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            [entries addObject:[NSString stringWithFormat:@"%@%@: %@", inner, UDJSONString(key), UDJSONText(value[key], inner)]];
        }
        return entries.count ? [NSString stringWithFormat:@"{\n%@\n%@}", [entries componentsJoinedByString:@",\n"], indent] : @"{}";
    }
    if ([value isKindOfClass:[NSArray class]]) {
        for (id each in value) [entries addObject:[inner stringByAppendingString:UDJSONText(each, inner)]];
        return entries.count ? [NSString stringWithFormat:@"[\n%@\n%@]", [entries componentsJoinedByString:@",\n"], indent] : @"[]";
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[ value ?: [NSNull null] ] options:0 error:NULL];
    NSString *array = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"[null]";
    return [array substringWithRange:NSMakeRange(1, array.length - 2)];
}

/// @a value inside an object for each of @a path's keys, the last innermost.
static id UDNestedValue(NSArray<NSString *> *path, id value) {
    for (NSString *key in path.reverseObjectEnumerator) value = @{ key: value };
    return value;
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

/// How an entry added to @a object is indented: as its last pair, else one
/// indent in from the object's line.
static NSString *UDEntryIndent(NSString *text, UDSyntaxNode *object) {
    UDSyntaxNode *last = [[object.namedChildren filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == 'pair'"]] lastObject];
    return last ? UDIndentAt(text, last.range.location) : [UDIndentAt(text, object.range.location) stringByAppendingString:UDSettingsIndent];
}

/// @a pair of @a object taken out of @a text, with the comma between it and
/// the pair before it (else after it); the object left empty, "{}".
static NSString *UDTextRemovingPair(NSString *text, UDSyntaxNode *object, UDSyntaxNode *pair) {
    NSArray *pairs = [object.namedChildren filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == 'pair'"]];
    NSUInteger index = [pairs indexOfObjectIdenticalTo:pair];
    NSRange removed;
    if (index > 0) {
        NSUInteger start = NSMaxRange(((UDSyntaxNode *)pairs[index - 1]).range);
        removed = NSMakeRange(start, NSMaxRange(pair.range) - start);
    } else if (index + 1 < pairs.count) {
        removed = NSMakeRange(pair.range.location, ((UDSyntaxNode *)pairs[index + 1]).range.location - pair.range.location);
    } else {
        removed = NSMakeRange(object.range.location + 1, object.range.length - 2);
    }
    return [text stringByReplacingCharactersInRange:removed withString:@""];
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
    return [self text:text settingValue:identifier atPath:@[ UDFileAssociationsKey, glob ]];
}

+ (NSString *)text:(NSString *)text settingValue:(id)value atPath:(NSArray<NSString *> *)path {
    if (!path.count) return nil;
    if (![text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length) {
        return value ? [UDJSONText(UDNestedValue(path, value), @"") stringByAppendingString:@"\n"] : text;
    }
    UDLanguageMode *json = [[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:@"json"];
    UDSyntaxNode *root = [json syntaxTreeOfText:text];
    if (!root || UDHasErrorsButCommas(root, text)) return nil;
    UDSyntaxNode *object = nil;
    for (UDSyntaxNode *node in root.namedChildren) {
        if ([node.type isEqualToString:@"object"]) object = node;
    }
    if (!object) return nil;
    for (NSUInteger i = 0; i < path.count; i++) {
        UDSyntaxNode *pair = UDPairOfObject(object, path[i], text);
        UDSyntaxNode *existing = [pair childForField:@"value"];
        BOOL last = i + 1 == path.count;
        if (!last && [existing.type isEqualToString:@"object"]) {
            object = existing;
            continue;
        }
        if (!value) return pair && last ? UDTextRemovingPair(text, object, pair) : text;
        id its = last ? value : UDNestedValue([path subarrayWithRange:NSMakeRange(i + 1, path.count - i - 1)], value);
        if (existing) return [text stringByReplacingCharactersInRange:existing.range withString:UDJSONText(its, UDIndentAt(text, pair.range.location))];
        NSString *entry = [NSString stringWithFormat:@"%@: %@", UDJSONString(path[i]), UDJSONText(its, UDEntryIndent(text, object))];
        return UDTextAddingEntry(text, object, entry);
    }
    return text;
}

@end
