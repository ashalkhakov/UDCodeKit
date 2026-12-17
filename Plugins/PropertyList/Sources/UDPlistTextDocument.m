/*---------------------------------------------------------------------------------------------
 *  UDPlistTextDocument.m
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistTextDocument.h"
#import "UDPlistItem+Reading.h"
#import "UDPlistItem+Editing.h"
#import <UDCodeKit/UDCodeKit.h>

NSNotificationName const UDPlistSourceDidChangeNotification = @"UDPlistSourceDidChangeNotification";

@implementation UDPlistTextDocument {
    UDPlistItem *_root;
    NSString *_problem;
    NSInteger _problemLine;
    UDPlistFormat _format;
}

+ (BOOL)editsDocument:(UDCodeDocument *)document {
    NSString *mode = document.languageMode.identifier, *extension = document.URL.pathExtension.lowercaseString;
    if ([mode isEqualToString:@"property-list"]) return [@[ @"plist", @"strings" ] containsObject:extension];
    return [mode isEqualToString:@"xml"] && [extension isEqualToString:@"plist"];
}

- (instancetype)initWithDocument:(UDCodeDocument *)document {
    self = [super init];
    if (!self) return nil;
    _document = document;
    [self _read];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_textDidChange:)
                                                 name:UDTextModelDidChangeNotification object:document.textModel];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UDPlistFormat)format { return _format; }

/// XML when @a text starts as an XML list does (<?xml, <!DOCTYPE, <plist,
/// after a byte order mark and blank space); else OpenStep's.
static UDPlistFormat UDPlistFormatOfText(NSString *text) {
    NSCharacterSet *blank = [NSCharacterSet characterSetWithCharactersInString:@"\uFEFF \t\r\n"];
    NSUInteger start = [text rangeOfCharacterFromSet:blank.invertedSet].location;
    if (start == NSNotFound) return UDPlistFormatOpenStep;
    NSRange rest = NSMakeRange(start, text.length - start);
    for (NSString *prefix in @[ @"<?xml", @"<!DOCTYPE", @"<plist" ])
        if ([text rangeOfString:prefix options:NSAnchoredSearch | NSCaseInsensitiveSearch range:rest].location != NSNotFound) return UDPlistFormatXML;
    return UDPlistFormatOpenStep;
}

- (UDPlistItem *)root { return _root; }
- (NSString *)problem { return _problem; }
- (NSInteger)problemLine { return _problemLine; }

- (NSUndoManager *)undoManager {
    return _document.textModel.undoManager;
}

- (void)_read {
    NSString *text = [_document.textModel getValue];
    _format = UDPlistFormatOfText(text);
    UDLanguageMode *grammar = [[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:_format == UDPlistFormatXML ? @"xml" : @"property-list"];
    UDSyntaxNode *tree = [grammar syntaxTreeOfText:text];
    NSString *problem = nil;
    NSInteger line = 0;
    _root = tree ? [UDPlistItem rootOfText:text tree:tree format:self.format problem:&problem line:&line] : nil;
    _problem = tree ? problem : @"The property list grammar isn't loaded.";
    _problemLine = line;
}

- (void)_textDidChange:(NSNotification *)note {
    [self _read];
    [[NSNotificationCenter defaultCenter] postNotificationName:UDPlistSourceDidChangeNotification object:self];
}

/// @a changes made to the text, as one undoable edit named @a name.
- (void)_make:(NSArray<UDPlistTextChange *> *)changes named:(NSString *)name {
    if (!changes.count) return;
    UDTextModel *model = _document.textModel;
    NSMutableArray<UDTextModelEdit *> *edits = [NSMutableArray array];
    for (UDPlistTextChange *change in changes) {
        UDPosition start = [model getPositionAt:(NSInteger)change.range.location];
        UDPosition end = [model getPositionAt:(NSInteger)NSMaxRange(change.range)];
        [edits addObject:[[UDTextModelEdit alloc] initWithRange:PTRangeMake(start.line, start.column, end.line, end.column) text:change.text]];
    }
    [model applyEdits:edits];
    [model.undoManager setActionName:name];
}

- (NSString *)_text {
    return [_document.textModel getValue];
}

- (void)setKey:(NSString *)key ofItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_root itemAtPath:path];
    if (!item || [item.key isEqualToString:key]) return;
    [self _make:[item changesSettingKey:key inText:[self _text] format:self.format] named:@"Rename Key"];
}

- (void)setValue:(UDPlistItem *)value ofItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_root itemAtPath:path];
    if (!item) return;
    [self _make:[item changesSettingValue:value inText:[self _text] format:self.format]
          named:value.type == item.type ? @"Change Value" : @"Change Type"];
}

- (void)insertItem:(UDPlistItem *)item atIndex:(NSUInteger)index inItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *container = [_root itemAtPath:path];
    if (!container.isContainer) return;
    [self _make:[container changesInsertingItem:item atIndex:index inText:[self _text] format:self.format] named:@"Add Item"];
}

- (void)removeItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_root itemAtPath:path];
    if (!item.parent) return;
    [self _make:[item changesRemovingInText:[self _text] format:self.format] named:@"Delete"];
}

- (void)duplicateItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_root itemAtPath:path];
    if (!item.parent) return;
    NSString *key = item.parent.type == UDPlistTypeDictionary ? [item.parent unusedKeyLike:item.key ?: @""] : nil;
    [self _make:[item changesDuplicatingWithKey:key inText:[self _text] format:self.format] named:@"Duplicate"];
}

- (void)sortKeysOfItemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = [_root itemAtPath:path];
    [self _make:[item changesSortingKeysInText:[self _text] format:self.format] named:@"Sort Keys"];
}

@end
