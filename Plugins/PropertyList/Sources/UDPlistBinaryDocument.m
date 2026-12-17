/*---------------------------------------------------------------------------------------------
 *  UDPlistBinaryDocument.m
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistBinaryDocument.h"
#import "UDPlistItem+Editing.h"

static NSError *UDPlistError(NSString *description) {
    return [NSError errorWithDomain:@"UDPropertyList" code:1 userInfo:@{ NSLocalizedDescriptionKey: description }];
}

@implementation UDPlistBinaryDocument {
    UDPlistItem *_root;
    NSUndoManager *_undoManager;
    NSInteger _changeCount;
}

+ (BOOL)isBinaryPropertyListAtURL:(NSURL *)url {
    if (!url.isFileURL) return NO;
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:url.path];
    NSData *head = [file readDataOfLength:6];
    [file closeFile];
    return head.length == 6 && memcmp(head.bytes, "bplist", 6) == 0;
}

- (instancetype)initWithURL:(NSURL *)url error:(NSError *__autoreleasing *)error {
    self = [super init];
    if (!self) return nil;
    _URL = url;
    _undoManager = [[NSUndoManager alloc] init];
    if (![self _readFile:error]) return nil;
    return self;
}

- (BOOL)_readFile:(NSError *__autoreleasing *)error {
    NSData *data = [NSData dataWithContentsOfURL:_URL options:0 error:error];
    if (!data) return NO;
    id list = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:error];
    if (!list) return NO;
    _root = [UDPlistItem itemOfPropertyList:list key:nil];
    return YES;
}

- (UDPlistItem *)root { return _root; }
- (NSString *)problem { return nil; }
- (NSInteger)problemLine { return 0; }
- (UDPlistFormat)format { return UDPlistFormatBinary; }
- (NSUndoManager *)undoManager { return _undoManager; }
- (BOOL)isEdited { return _changeCount != 0; }

- (void)_changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:UDPlistSourceDidChangeNotification object:self];
    [[NSNotificationCenter defaultCenter] postNotificationName:UDCustomDocumentDidChangeNotification object:self];
}

/// @a root made its items, undoably (as @a name), the items before kept for undo.
- (void)_setRoot:(UDPlistItem *)root named:(NSString *)name {
    UDPlistItem *before = _root;
    [[_undoManager prepareWithInvocationTarget:self] _setRoot:before named:name];
    if (name) [_undoManager setActionName:name];
    _changeCount += _undoManager.isUndoing ? -1 : 1;
    _root = root;
    [self _changed];
}

/// A copy of the items, changed by @a change (given the copy's item at @a
/// path), made them.
- (void)_change:(NSArray<NSNumber *> *)path named:(NSString *)name by:(BOOL (^)(UDPlistItem *item))change {
    UDPlistItem *root = [_root copyOfItem];
    UDPlistItem *item = [root itemAtPath:path];
    if (item && change(item)) [self _setRoot:root named:name];
}

- (void)setKey:(NSString *)key ofItemAtPath:(NSArray<NSNumber *> *)path {
    [self _change:path named:@"Rename Key" by:^BOOL(UDPlistItem *item) {
        if (!item.parent || [item.key isEqualToString:key]) return NO;
        item.key = key;
        return YES;
    }];
}

- (void)setValue:(UDPlistItem *)value ofItemAtPath:(NSArray<NSNumber *> *)path {
    if (!path.count) {
        UDPlistItem *root = [value copyOfItem];
        [self _setRoot:root named:@"Change Type"];
        return;
    }
    [self _change:path named:value.type == [_root itemAtPath:path].type ? @"Change Value" : @"Change Type" by:^BOOL(UDPlistItem *item) {
        UDPlistItem *container = item.parent, *replacement = [value copyOfItem];
        NSUInteger index = [container.items indexOfObjectIdenticalTo:item];
        replacement.key = item.key;
        [container removeItemAtIndex:index];
        [container insertItem:replacement atIndex:index];
        return YES;
    }];
}

- (void)insertItem:(UDPlistItem *)item atIndex:(NSUInteger)index inItemAtPath:(NSArray<NSNumber *> *)path {
    [self _change:path named:@"Add Item" by:^BOOL(UDPlistItem *container) {
        if (!container.isContainer) return NO;
        [container insertItem:[item copyOfItem] atIndex:index];
        return YES;
    }];
}

- (void)removeItemAtPath:(NSArray<NSNumber *> *)path {
    [self _change:path named:@"Delete" by:^BOOL(UDPlistItem *item) {
        if (!item.parent) return NO;
        [item.parent removeItemAtIndex:[item.parent.items indexOfObjectIdenticalTo:item]];
        return YES;
    }];
}

- (void)duplicateItemAtPath:(NSArray<NSNumber *> *)path {
    [self _change:path named:@"Duplicate" by:^BOOL(UDPlistItem *item) {
        UDPlistItem *container = item.parent;
        if (!container) return NO;
        UDPlistItem *copy = [item copyOfItem];
        if (container.type == UDPlistTypeDictionary) copy.key = [container unusedKeyLike:item.key ?: @""];
        [container insertItem:copy atIndex:[container.items indexOfObjectIdenticalTo:item] + 1];
        return YES;
    }];
}

- (void)sortKeysOfItemAtPath:(NSArray<NSNumber *> *)path {
    [self _change:path named:@"Sort Keys" by:^BOOL(UDPlistItem *item) {
        if (item.type != UDPlistTypeDictionary) return NO;
        [item sortItemsByKey];
        return YES;
    }];
}

// MARK: - UDCustomDocument

- (BOOL)saveCustomDocument:(NSError *__autoreleasing *)outError {
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:[_root propertyList] format:NSPropertyListBinaryFormat_v1_0
                                                             options:0 error:outError];
    if (!data || ![data writeToURL:_URL options:NSDataWritingAtomic error:outError]) return NO;
    _changeCount = 0;
    [self _changed];
    return YES;
}

- (BOOL)revertCustomDocument:(NSError *__autoreleasing *)outError {
    if (![self _readFile:outError]) return NO;
    [_undoManager removeAllActions];
    _changeCount = 0;
    [self _changed];
    return YES;
}

- (NSString *)textOfDocument {
    return [_root documentTextInFormat:UDPlistFormatXML];
}

- (BOOL)applyText:(NSString *)text error:(NSError *__autoreleasing *)outError {
    NSError *error = nil;
    id list = [NSPropertyListSerialization propertyListWithData:[text dataUsingEncoding:NSUTF8StringEncoding]
                                                       options:NSPropertyListImmutable format:NULL error:&error];
    if (!list) {
        if (outError) *outError = error ?: UDPlistError(@"The text isn't a property list.");
        return NO;
    }
    [self _setRoot:[UDPlistItem itemOfPropertyList:list key:nil] named:@"Typing"];
    return YES;
}

@end
