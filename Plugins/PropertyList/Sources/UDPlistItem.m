/*---------------------------------------------------------------------------------------------
 *  UDPlistItem.m
 *
 *  After PENode.m of Plist Editor (nu-gap/PlistEditor), BSD-2-Clause,
 *  Copyright (c) 2026 Joseph Maloney.
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistItem.h"
#include <math.h>

@interface UDPlistItem ()
@property (nonatomic, weak, readwrite, nullable) UDPlistItem *parent;
@end

@implementation UDPlistItem {
    NSMutableArray<UDPlistItem *> *_items;
}

+ (instancetype)itemOfType:(UDPlistType)type key:(NSString *)key {
    id value = nil;
    switch (type) {
        case UDPlistTypeString:  value = @""; break;
        case UDPlistTypeNumber:  value = @0; break;
        case UDPlistTypeBoolean: value = @NO; break;
        case UDPlistTypeDate:    value = [NSDate dateWithTimeIntervalSinceReferenceDate:floor([NSDate timeIntervalSinceReferenceDate])]; break;
        case UDPlistTypeData:    value = [NSData data]; break;
        default: break;
    }
    return [self itemOfType:type value:value key:key];
}

+ (instancetype)itemOfType:(UDPlistType)type value:(id)value key:(NSString *)key {
    UDPlistItem *item = [[self alloc] init];
    item.type = type;
    item.value = value;
    item.key = key;
    return item;
}

+ (instancetype)itemOfPropertyList:(id)propertyList key:(NSString *)key {
    if ([propertyList isKindOfClass:[NSDictionary class]]) {
        UDPlistItem *item = [self itemOfType:UDPlistTypeDictionary value:nil key:key];
        for (id each in [[propertyList allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)])
            [item addItem:[self itemOfPropertyList:propertyList[each] key:[each description]]];
        return item;
    }
    if ([propertyList isKindOfClass:[NSArray class]]) {
        UDPlistItem *item = [self itemOfType:UDPlistTypeArray value:nil key:key];
        for (id each in propertyList) [item addItem:[self itemOfPropertyList:each key:nil]];
        return item;
    }
    if ([propertyList isKindOfClass:[NSNumber class]])
        return [self itemOfType:[self isBooleanNumber:propertyList] ? UDPlistTypeBoolean : UDPlistTypeNumber value:propertyList key:key];
    if ([propertyList isKindOfClass:[NSDate class]]) return [self itemOfType:UDPlistTypeDate value:propertyList key:key];
    if ([propertyList isKindOfClass:[NSData class]]) return [self itemOfType:UDPlistTypeData value:propertyList key:key];
    return [self itemOfType:UDPlistTypeString value:[propertyList description] key:key];
}

+ (NSString *)nameOfType:(UDPlistType)type {
    switch (type) {
        case UDPlistTypeDictionary: return @"Dictionary";
        case UDPlistTypeArray:      return @"Array";
        case UDPlistTypeString:     return @"String";
        case UDPlistTypeNumber:     return @"Number";
        case UDPlistTypeBoolean:    return @"Boolean";
        case UDPlistTypeDate:       return @"Date";
        case UDPlistTypeData:       return @"Data";
    }
    return @"?";
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _items = [NSMutableArray array];
        _range = _keyRange = _entryRange = NSMakeRange(NSNotFound, 0);
    }
    return self;
}

- (NSArray<UDPlistItem *> *)items {
    return _items;
}

- (BOOL)isContainer {
    return _type == UDPlistTypeDictionary || _type == UDPlistTypeArray;
}

- (void)addItem:(UDPlistItem *)item {
    [self insertItem:item atIndex:_items.count];
}

- (void)insertItem:(UDPlistItem *)item atIndex:(NSUInteger)index {
    item.parent = self;
    if (_type == UDPlistTypeArray) item.key = nil;
    [_items insertObject:item atIndex:MIN(index, _items.count)];
}

- (void)removeItemAtIndex:(NSUInteger)index {
    _items[index].parent = nil;
    [_items removeObjectAtIndex:index];
}

- (void)sortItemsByKey {
    [_items sortUsingComparator:^NSComparisonResult(UDPlistItem *a, UDPlistItem *b) {
        return [a.key ?: @"" caseInsensitiveCompare:b.key ?: @""];
    }];
}

- (UDPlistItem *)itemAtPath:(NSArray<NSNumber *> *)path {
    UDPlistItem *item = self;
    for (NSNumber *index in path) {
        if (index.unsignedIntegerValue >= item.items.count) return nil;
        item = item.items[index.unsignedIntegerValue];
    }
    return item;
}

- (NSArray<NSNumber *> *)path {
    NSMutableArray<NSNumber *> *path = [NSMutableArray array];
    for (UDPlistItem *item = self; item.parent; item = item.parent)
        [path insertObject:@([item.parent.items indexOfObjectIdenticalTo:item]) atIndex:0];
    return path;
}

- (NSString *)keyPath {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UDPlistItem *item = self; item.parent; item = item.parent) {
        NSString *name = item.parent.type == UDPlistTypeArray
            ? [NSString stringWithFormat:@"%lu", (unsigned long)[item.parent.items indexOfObjectIdenticalTo:item]]
            : item.key ?: @"";
        [names insertObject:name atIndex:0];
    }
    return [names componentsJoinedByString:@" › "];
}

- (id)propertyList {
    switch (_type) {
        case UDPlistTypeDictionary: {
            NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
            for (UDPlistItem *item in _items) dictionary[item.key ?: @""] = [item propertyList];
            return dictionary;
        }
        case UDPlistTypeArray: {
            NSMutableArray *array = [NSMutableArray array];
            for (UDPlistItem *item in _items) [array addObject:[item propertyList]];
            return array;
        }
        case UDPlistTypeString:  return _value ?: @"";
        case UDPlistTypeNumber:  return _value ?: @0;
        case UDPlistTypeBoolean: return @([_value boolValue]);
        case UDPlistTypeDate:    return _value ?: [NSDate date];
        case UDPlistTypeData:    return _value ?: [NSData data];
    }
    return @"";
}

- (UDPlistItem *)copyOfItem {
    UDPlistItem *copy = [UDPlistItem itemOfType:_type value:_value key:_key];
    for (UDPlistItem *item in _items) [copy addItem:[item copyOfItem]];
    return copy;
}

- (BOOL)canHaveKey:(NSString *)key {
    for (UDPlistItem *sibling in _parent.items)
        if (sibling != self && [sibling.key isEqualToString:key]) return NO;
    return YES;
}

- (NSString *)unusedKeyLike:(NSString *)base {
    NSSet *keys = [NSSet setWithArray:[_items valueForKey:@"key"]];
    NSString *key = base;
    for (int i = 2; [keys containsObject:key]; i++) key = [NSString stringWithFormat:@"%@ %d", base, i];
    return key;
}

- (NSString *)displayValue {
    switch (_type) {
        case UDPlistTypeDictionary:
        case UDPlistTypeArray:
            return [NSString stringWithFormat:@"%lu %@", (unsigned long)_items.count, _items.count == 1 ? @"item" : @"items"];
        case UDPlistTypeBoolean: return [_value boolValue] ? @"YES" : @"NO";
        case UDPlistTypeNumber:  return [UDPlistItem stringOfNumber:_value ?: @0];
        case UDPlistTypeDate:    return [UDPlistItem ISOStringOfDate:_value ?: [NSDate date]];
        case UDPlistTypeData:    return [NSString stringWithFormat:@"<%@>", [UDPlistItem hexStringOfData:_value ?: [NSData data] grouped:YES]];
        case UDPlistTypeString:  return _value ?: @"";
    }
    return @"";
}

static NSNumber *UDNumberOfText(NSString *text, BOOL lenient) {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trimmed.length) return nil;
    BOOL looksReal = [trimmed rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@".eE"]].location != NSNotFound;
    NSScanner *scanner = [NSScanner scannerWithString:trimmed];
    long long integer;
    if (!looksReal && [scanner scanLongLong:&integer] && scanner.isAtEnd) return @(integer);
    scanner = [NSScanner scannerWithString:trimmed];
    double real;
    if ([scanner scanDouble:&real] && (scanner.isAtEnd || lenient)) {
        if (lenient && real == floor(real) && fabs(real) < 9e15) return @((long long)real);
        return @(real);
    }
    return nil;
}

static BOOL UDIsTruthy(NSString *text) {
    NSString *word = [[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    return [@[ @"yes", @"true", @"1", @"y" ] containsObject:word];
}

- (UDPlistItem *)itemConvertedToType:(UDPlistType)type {
    if (type == _type) return [self copyOfItem];
    UDPlistItem *converted = [UDPlistItem itemOfType:type value:nil key:_key];
    if (type == UDPlistTypeDictionary || type == UDPlistTypeArray) {
        NSUInteger index = 0;
        for (UDPlistItem *item in _items) {
            UDPlistItem *copy = [item copyOfItem];
            if (type == UDPlistTypeDictionary)
                copy.key = [converted unusedKeyLike:_type == UDPlistTypeArray ? [NSString stringWithFormat:@"Item %lu", (unsigned long)index] : (item.key.length ? item.key : @"New item")];
            [converted addItem:copy];
            index++;
        }
        return converted;
    }
    NSString *text = self.isContainer ? @"" : [self displayValue];
    switch (type) {
        case UDPlistTypeString:
            converted.value = _type == UDPlistTypeBoolean ? ([_value boolValue] ? @"YES" : @"NO") : text;
            break;
        case UDPlistTypeNumber:
            converted.value = UDNumberOfText(text, YES) ?: @(_type == UDPlistTypeBoolean && [_value boolValue] ? 1 : 0);
            break;
        case UDPlistTypeBoolean:
            converted.value = @(UDIsTruthy(text));
            break;
        case UDPlistTypeDate:
            converted.value = [UDPlistItem dateOfString:text]
                ?: [NSDate dateWithTimeIntervalSinceReferenceDate:floor([NSDate timeIntervalSinceReferenceDate])];
            break;
        case UDPlistTypeData:
            converted.value = [text dataUsingEncoding:NSUTF8StringEncoding];
            break;
        default:
            break;
    }
    return converted;
}

// MARK: - Values and text

+ (BOOL)isBooleanNumber:(id)number {
    if (![number isKindOfClass:[NSNumber class]]) return NO;
    if ([number isKindOfClass:[@YES class]]) return YES;
    const char *type = [number objCType];
    return type && type[0] == 'B';
}

+ (BOOL)isIntegralNumber:(NSNumber *)number {
    const char *type = number.objCType;
    return !(type && (type[0] == 'f' || type[0] == 'd'));
}

+ (NSString *)stringOfNumber:(NSNumber *)number {
    if ([self isIntegralNumber:number]) return [NSString stringWithFormat:@"%lld", number.longLongValue];
    double real = number.doubleValue;
    if (isnan(real)) return @"nan";
    if (isinf(real)) return real > 0 ? @"+infinity" : @"-infinity";
    NSString *text = [NSString stringWithFormat:@"%.15g", real];
    if (strtod(text.UTF8String, NULL) != real) text = [NSString stringWithFormat:@"%.17g", real];
    if ([text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@".eEn"]].location == NSNotFound)
        text = [text stringByAppendingString:@".0"];
    return text;
}

static NSDateFormatter *UDDateFormatter(NSString *format) {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    formatter.dateFormat = format;
    return formatter;
}

+ (NSString *)ISOStringOfDate:(NSDate *)date {
    return [UDDateFormatter(@"yyyy-MM-dd'T'HH:mm:ss'Z'") stringFromDate:date];
}

+ (NSDate *)dateOfString:(NSString *)string {
    NSString *text = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!text.length) return nil;
    for (NSString *format in @[ @"yyyy-MM-dd'T'HH:mm:ss'Z'", @"yyyy-MM-dd HH:mm:ss Z", @"yyyy-MM-dd'T'HH:mm:ssZ",
                                @"yyyy-MM-dd'T'HH:mm:ssZZZZZ", @"yyyy-MM-dd" ]) {
        NSDate *date = [UDDateFormatter(format) dateFromString:text];
        if (date) return date;
    }
    return nil;
}

+ (NSString *)hexStringOfData:(NSData *)data grouped:(BOOL)grouped {
    const unsigned char *bytes = data.bytes;
    NSMutableString *text = [NSMutableString stringWithCapacity:data.length * 2 + data.length / 4];
    for (NSUInteger i = 0; i < data.length; i++) {
        if (grouped && i > 0 && i % 4 == 0) [text appendString:@" "];
        [text appendFormat:@"%02x", bytes[i]];
    }
    return text;
}

+ (NSData *)dataOfHexString:(NSString *)string {
    NSMutableData *data = [NSMutableData data];
    int high = -1;
    for (NSUInteger i = 0; i < string.length; i++) {
        unichar c = [string characterAtIndex:i];
        if (c == '<' || c == '>' || c == ' ' || c == '\t' || c == '\n' || c == '\r') continue;
        int digit = (c >= '0' && c <= '9') ? c - '0' : (c >= 'a' && c <= 'f') ? c - 'a' + 10 : (c >= 'A' && c <= 'F') ? c - 'A' + 10 : -1;
        if (digit < 0) return nil;
        if (high < 0) high = digit;
        else {
            unsigned char byte = (unsigned char)(high * 16 + digit);
            [data appendBytes:&byte length:1];
            high = -1;
        }
    }
    return high < 0 ? data : nil;
}

+ (id)valueOfText:(NSString *)text type:(UDPlistType)type error:(NSString **)error {
    id value = nil;
    switch (type) {
        case UDPlistTypeString:
            return [text copy];
        case UDPlistTypeNumber:
            value = UDNumberOfText(text, NO);
            if (!value && error) *error = @"A Number is digits, like 13 or 13.5.";
            return value;
        case UDPlistTypeBoolean:
            return @(UDIsTruthy(text));
        case UDPlistTypeDate:
            value = [self dateOfString:text];
            if (!value && error) *error = @"A Date is written as 2026-12-17T10:00:00Z.";
            return value;
        case UDPlistTypeData:
            value = [self dataOfHexString:text];
            if (!value && error) *error = @"Data is pairs of hex digits, like <4e 65 78 74>.";
            return value;
        default:
            return nil;
    }
}

@end

BOOL UDPropertyListsEqual(id a, id b) {
    if ([a isKindOfClass:[NSDictionary class]]) {
        if (![b isKindOfClass:[NSDictionary class]] || [a count] != [b count]) return NO;
        for (id key in a) {
            id other = b[key];
            if (!other || !UDPropertyListsEqual(a[key], other)) return NO;
        }
        return YES;
    }
    if ([a isKindOfClass:[NSArray class]]) {
        if (![b isKindOfClass:[NSArray class]] || [a count] != [b count]) return NO;
        for (NSUInteger i = 0; i < [a count]; i++)
            if (!UDPropertyListsEqual(a[i], b[i])) return NO;
        return YES;
    }
    if ([a isKindOfClass:[NSDate class]])
        return [b isKindOfClass:[NSDate class]] && fabs([a timeIntervalSinceDate:b]) < 1.0;
    if ([a isKindOfClass:[NSNumber class]]) {
        if (![b isKindOfClass:[NSNumber class]]) return NO;
        if ([UDPlistItem isBooleanNumber:a] || [UDPlistItem isBooleanNumber:b]) return [a boolValue] == [b boolValue];
        double x = [a doubleValue], y = [b doubleValue];
        return x == y || fabs(x - y) <= 1e-12 * MAX(fabs(x), fabs(y));
    }
    return [a isEqual:b];
}
