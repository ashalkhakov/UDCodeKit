/*---------------------------------------------------------------------------------------------
 *  UDPlistItem+Editing.m
 *
 *  Its writers after PEPlistText.m of Plist Editor (nu-gap/PlistEditor),
 *  BSD-2-Clause, Copyright (c) 2026 Joseph Maloney.
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistItem+Editing.h"

@implementation UDPlistTextChange

+ (instancetype)changeOfRange:(NSRange)range text:(NSString *)text {
    UDPlistTextChange *change = [[self alloc] init];
    change->_range = range;
    change->_text = [text copy];
    return change;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ → “%@”", NSStringFromRange(_range), _text];
}

@end

NSString *UDTextWithChanges(NSString *text, NSArray<UDPlistTextChange *> *changes) {
    NSArray *ordered = [changes sortedArrayUsingComparator:^NSComparisonResult(UDPlistTextChange *a, UDPlistTextChange *b) {
        return a.range.location < b.range.location ? NSOrderedDescending : a.range.location > b.range.location ? NSOrderedAscending : NSOrderedSame;
    }];
    NSMutableString *result = [text mutableCopy];
    for (UDPlistTextChange *change in ordered) [result replaceCharactersInRange:change.range withString:change.text];
    return result;
}

// MARK: - Lines

static BOOL UDIsBlank(unichar c) {
    return c == ' ' || c == '\t' || c == '\r';
}

static NSUInteger UDLineStart(NSString *text, NSUInteger index) {
    while (index > 0 && [text characterAtIndex:index - 1] != '\n') index--;
    return index;
}

/// Where the line @a index is on ends: its newline's index, or the text's end.
static NSUInteger UDLineEnd(NSString *text, NSUInteger index) {
    while (index < text.length && [text characterAtIndex:index] != '\n') index++;
    return index;
}

static BOOL UDStartsLine(NSString *text, NSUInteger index) {
    for (NSUInteger i = UDLineStart(text, index); i < index; i++)
        if (!UDIsBlank([text characterAtIndex:i])) return NO;
    return YES;
}

static NSString *UDIndentOfLine(NSString *text, NSUInteger index) {
    NSUInteger start = UDLineStart(text, index), end = start;
    while (end < text.length && UDIsBlank([text characterAtIndex:end])) end++;
    return [text substringWithRange:NSMakeRange(start, end - start)];
}

/// @a range, with its lines when nothing else is on them.
static NSRange UDWholeLines(NSString *text, NSRange range) {
    if (!UDStartsLine(text, range.location)) return range;
    NSUInteger end = NSMaxRange(range);
    while (end < text.length && UDIsBlank([text characterAtIndex:end])) end++;
    if (end < text.length && [text characterAtIndex:end] != '\n') return range;
    if (end < text.length) end++;
    NSUInteger start = UDLineStart(text, range.location);
    return NSMakeRange(start, end - start);
}

/// One step of the text's indentation: a tab, or as many spaces as its
/// least indented line has; @a fallback when nothing is indented.
static NSString *UDIndentUnit(NSString *text, NSString *fallback) {
    NSUInteger best = NSNotFound;
    NSUInteger i = 0, length = text.length;
    while (i < length) {
        NSUInteger start = i, spaces = 0;
        while (i < length && [text characterAtIndex:i] == ' ') { i++; spaces++; }
        if (i < length && [text characterAtIndex:i] == '\t' && i == start) return @"\t";
        if (spaces > 0 && i < length && [text characterAtIndex:i] != '\n' && spaces < best) best = spaces;
        while (i < length && [text characterAtIndex:i] != '\n') i++;
        i++;
    }
    return best == NSNotFound ? fallback : [@"" stringByPaddingToLength:best withString:@" " startingAtIndex:0];
}

// MARK: - Writing values

static NSString *UDXMLEscape(NSString *string) {
    NSMutableString *escaped = [NSMutableString stringWithString:string ?: @""];
    [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:NSMakeRange(0, escaped.length)];
    return escaped;
}

static NSString *UDOpenStepLiteral(UDPlistItem *item, NSString *indent, NSString *unit);
static NSString *UDXMLLiteral(UDPlistItem *item, NSString *indent, NSString *unit);

static NSString *UDOpenStepEntry(UDPlistItem *item, NSString *indent, NSString *unit) {
    return [NSString stringWithFormat:@"%@ = %@;", [UDPlistItem openStepStringOf:item.key ?: @""], UDOpenStepLiteral(item, indent, unit)];
}

static NSString *UDXMLEntry(UDPlistItem *item, NSString *indent, NSString *unit) {
    return [NSString stringWithFormat:@"<key>%@</key>\n%@%@", UDXMLEscape(item.key), indent, UDXMLLiteral(item, indent, unit)];
}

static NSString *UDOpenStepLiteral(UDPlistItem *item, NSString *indent, NSString *unit) {
    NSString *inner = [indent stringByAppendingString:unit];
    switch (item.type) {
        case UDPlistTypeDictionary: {
            if (!item.items.count) return @"{}";
            NSMutableString *text = [NSMutableString stringWithString:@"{\n"];
            for (UDPlistItem *child in item.items) [text appendFormat:@"%@%@\n", inner, UDOpenStepEntry(child, inner, unit)];
            [text appendFormat:@"%@}", indent];
            return text;
        }
        case UDPlistTypeArray: {
            if (!item.items.count) return @"()";
            NSMutableString *text = [NSMutableString stringWithString:@"(\n"];
            NSUInteger i = 0;
            for (UDPlistItem *child in item.items)
                [text appendFormat:@"%@%@%@\n", inner, UDOpenStepLiteral(child, inner, unit), ++i < item.items.count ? @"," : @""];
            [text appendFormat:@"%@)", indent];
            return text;
        }
        case UDPlistTypeString:
            return [UDPlistItem openStepStringOf:item.value ?: @""];
        case UDPlistTypeNumber:
            return [NSString stringWithFormat:@"<*%@%@>", [UDPlistItem isIntegralNumber:item.value ?: @0] ? @"I" : @"R",
                    [UDPlistItem stringOfNumber:item.value ?: @0]];
        case UDPlistTypeBoolean:
            return [item.value boolValue] ? @"<*BY>" : @"<*BN>";
        case UDPlistTypeDate: {
            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
            formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss Z";
            return [NSString stringWithFormat:@"<*D%@>", [formatter stringFromDate:item.value ?: [NSDate date]]];
        }
        case UDPlistTypeData:
            return [NSString stringWithFormat:@"<%@>", [UDPlistItem hexStringOfData:item.value ?: [NSData data] grouped:YES]];
    }
    return @"\"\"";
}

static NSString *UDXMLLiteral(UDPlistItem *item, NSString *indent, NSString *unit) {
    NSString *inner = [indent stringByAppendingString:unit];
    switch (item.type) {
        case UDPlistTypeDictionary: {
            if (!item.items.count) return @"<dict/>";
            NSMutableString *text = [NSMutableString stringWithString:@"<dict>\n"];
            for (UDPlistItem *child in item.items) [text appendFormat:@"%@%@\n", inner, UDXMLEntry(child, inner, unit)];
            [text appendFormat:@"%@</dict>", indent];
            return text;
        }
        case UDPlistTypeArray: {
            if (!item.items.count) return @"<array/>";
            NSMutableString *text = [NSMutableString stringWithString:@"<array>\n"];
            for (UDPlistItem *child in item.items) [text appendFormat:@"%@%@\n", inner, UDXMLLiteral(child, inner, unit)];
            [text appendFormat:@"%@</array>", indent];
            return text;
        }
        case UDPlistTypeString:
            return [NSString stringWithFormat:@"<string>%@</string>", UDXMLEscape(item.value)];
        case UDPlistTypeNumber: {
            NSNumber *number = item.value ?: @0;
            NSString *tag = [UDPlistItem isIntegralNumber:number] ? @"integer" : @"real";
            return [NSString stringWithFormat:@"<%@>%@</%@>", tag, [UDPlistItem stringOfNumber:number], tag];
        }
        case UDPlistTypeBoolean:
            return [item.value boolValue] ? @"<true/>" : @"<false/>";
        case UDPlistTypeDate:
            return [NSString stringWithFormat:@"<date>%@</date>", [UDPlistItem ISOStringOfDate:item.value ?: [NSDate date]]];
        case UDPlistTypeData:
            return [NSString stringWithFormat:@"<data>%@</data>", [(NSData *)(item.value ?: [NSData data]) base64EncodedStringWithOptions:0]];
    }
    return @"<string/>";
}

@implementation UDPlistItem (Editing)

+ (NSString *)openStepStringOf:(NSString *)string {
    static NSCharacterSet *notBare;
    if (!notBare) notBare = [[NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_./-"] invertedSet];
    if (string.length && [string rangeOfCharacterFromSet:notBare].location == NSNotFound
        && ![string hasPrefix:@"//"] && ![string hasPrefix:@"/*"])
        return string;
    NSMutableString *quoted = [NSMutableString stringWithString:@"\""];
    for (NSUInteger i = 0; i < string.length; i++) {
        unichar c = [string characterAtIndex:i];
        switch (c) {
            case '\\': [quoted appendString:@"\\\\"]; break;
            case '"':  [quoted appendString:@"\\\""]; break;
            case '\n': [quoted appendString:@"\\n"]; break;
            case '\t': [quoted appendString:@"\\t"]; break;
            case '\r': [quoted appendString:@"\\r"]; break;
            default:
                if (c < 0x20) [quoted appendFormat:@"\\%03o", c];
                else [quoted appendFormat:@"%C", c];
        }
    }
    [quoted appendString:@"\""];
    return quoted;
}

- (NSString *)documentTextInFormat:(UDPlistFormat)format {
    if (format == UDPlistFormatXML)
        return [NSString stringWithFormat:@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                @"<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
                @"<plist version=\"1.0\">\n%@\n</plist>\n", UDXMLLiteral(self, @"", @"\t")];
    return [UDOpenStepLiteral(self, @"", @"  ") stringByAppendingString:@"\n"];
}

static NSString *UDUnitOf(NSString *text, UDPlistFormat format) {
    return UDIndentUnit(text, format == UDPlistFormatXML ? @"\t" : @"  ");
}

- (NSArray<UDPlistTextChange *> *)changesSettingKey:(NSString *)key inText:(NSString *)text format:(UDPlistFormat)format {
    if (self.keyRange.location == NSNotFound) return @[];
    NSString *written = format == UDPlistFormatXML ? [NSString stringWithFormat:@"<key>%@</key>", UDXMLEscape(key)]
                                                   : [UDPlistItem openStepStringOf:key];
    return @[ [UDPlistTextChange changeOfRange:self.keyRange text:written] ];
}

- (NSArray<UDPlistTextChange *> *)changesSettingValue:(UDPlistItem *)value inText:(NSString *)text format:(UDPlistFormat)format {
    if (self.range.location == NSNotFound) return @[];
    NSString *indent = UDIndentOfLine(text, self.range.location), *unit = UDUnitOf(text, format);
    NSString *written = format == UDPlistFormatXML ? UDXMLLiteral(value, indent, unit) : UDOpenStepLiteral(value, indent, unit);
    return @[ [UDPlistTextChange changeOfRange:self.range text:written] ];
}

/// @a entry (as UDOpenStepEntry or UDXMLEntry writes it with @a indent)
/// among its items at @a index.
- (NSArray<UDPlistTextChange *> *)_changesInsertingEntry:(NSString *(^)(NSString *indent))entry atIndex:(NSUInteger)index
                                                   inText:(NSString *)text format:(UDPlistFormat)format {
    NSArray<UDPlistItem *> *items = self.items;
    BOOL xml = format == UDPlistFormatXML, array = self.type == UDPlistTypeArray;
    NSString *separator = array && !xml ? @"," : @"";
    if (items.count && index < items.count) {
        NSUInteger at = items[index].entryRange.location;
        if (index > 0 && UDStartsLine(text, at) && UDStartsLine(text, items[index - 1].entryRange.location)) {
            UDPlistItem *previous = items[index - 1];
            NSUInteger end = NSMaxRange(previous.entryRange);
            if (array && !xml) {
                while (end < text.length && [text characterAtIndex:end] != ',') end++;
                end = MIN(end + 1, text.length);
            }
            NSUInteger lineEnd = UDLineEnd(text, end);
            if (lineEnd < at) {
                NSString *indent = UDIndentOfLine(text, previous.entryRange.location);
                return @[ [UDPlistTextChange changeOfRange:NSMakeRange(lineEnd, 0) text:[NSString stringWithFormat:@"\n%@%@%@", indent, entry(indent), separator]] ];
            }
        }
        if (UDStartsLine(text, at)) {
            NSString *indent = UDIndentOfLine(text, at);
            return @[ [UDPlistTextChange changeOfRange:NSMakeRange(at, 0) text:[NSString stringWithFormat:@"%@%@\n%@", entry(indent), separator, indent]] ];
        }
        return @[ [UDPlistTextChange changeOfRange:NSMakeRange(at, 0) text:[NSString stringWithFormat:@"%@%@ ", entry(@""), separator]] ];
    }
    if (items.count) {
        UDPlistItem *last = items.lastObject;
        NSUInteger end = NSMaxRange(array && !xml ? last.range : last.entryRange);
        if (UDStartsLine(text, last.entryRange.location)) {
            NSString *indent = UDIndentOfLine(text, last.entryRange.location);
            if (array && !xml)
                return @[ [UDPlistTextChange changeOfRange:NSMakeRange(end, 0) text:[NSString stringWithFormat:@",\n%@%@", indent, entry(indent)]] ];
            NSUInteger lineEnd = UDLineEnd(text, end);
            return @[ [UDPlistTextChange changeOfRange:NSMakeRange(lineEnd, 0) text:[NSString stringWithFormat:@"\n%@%@", indent, entry(indent)]] ];
        }
        return @[ [UDPlistTextChange changeOfRange:NSMakeRange(end, 0) text:[NSString stringWithFormat:@"%@ %@", separator, entry(@"")]] ];
    }
    if (self.isBraceless) {
        NSString *before = text.length && ![text hasSuffix:@"\n"] ? @"\n" : @"";
        return @[ [UDPlistTextChange changeOfRange:NSMakeRange(text.length, 0) text:[NSString stringWithFormat:@"%@%@\n", before, entry(@"")]] ];
    }
    NSString *base = UDIndentOfLine(text, self.range.location), *inner = [base stringByAppendingString:UDUnitOf(text, format)];
    if (xml) {
        NSString *tag = array ? @"array" : @"dict";
        return @[ [UDPlistTextChange changeOfRange:self.range
                                               text:[NSString stringWithFormat:@"<%@>\n%@%@\n%@</%@>", tag, inner, entry(inner), base, tag]] ];
    }
    NSRange between = NSMakeRange(self.range.location + 1, self.range.length - 2);
    return @[ [UDPlistTextChange changeOfRange:between text:[NSString stringWithFormat:@"\n%@%@\n%@", inner, entry(inner), base]] ];
}

- (NSArray<UDPlistTextChange *> *)changesInsertingItem:(UDPlistItem *)item atIndex:(NSUInteger)index
                                                 inText:(NSString *)text format:(UDPlistFormat)format {
    NSString *unit = UDUnitOf(text, format);
    BOOL xml = format == UDPlistFormatXML, dictionary = self.type == UDPlistTypeDictionary;
    return [self _changesInsertingEntry:^NSString *(NSString *indent) {
        if (dictionary) return xml ? UDXMLEntry(item, indent, unit) : UDOpenStepEntry(item, indent, unit);
        return xml ? UDXMLLiteral(item, indent, unit) : UDOpenStepLiteral(item, indent, unit);
    } atIndex:index inText:text format:format];
}

- (NSArray<UDPlistTextChange *> *)changesRemovingInText:(NSString *)text format:(UDPlistFormat)format {
    UDPlistItem *container = self.parent;
    if (!container || self.entryRange.location == NSNotFound) return @[];
    NSRange range = self.entryRange;
    if (container.type == UDPlistTypeArray && format != UDPlistFormatXML) {
        NSUInteger after = NSMaxRange(range);
        while (after < text.length && (UDIsBlank([text characterAtIndex:after]) || [text characterAtIndex:after] == '\n')) after++;
        if (after < text.length && [text characterAtIndex:after] == ',') {
            range = NSMakeRange(range.location, after + 1 - range.location);
        } else {
            NSUInteger before = range.location;
            while (before > 0 && (UDIsBlank([text characterAtIndex:before - 1]) || [text characterAtIndex:before - 1] == '\n')) before--;
            if (before > 0 && [text characterAtIndex:before - 1] == ',')
                return @[ [UDPlistTextChange changeOfRange:NSMakeRange(before - 1, NSMaxRange(range) - before + 1) text:@""] ];
        }
    }
    NSRange lines = UDWholeLines(text, range);
    if (NSEqualRanges(lines, range)) {
        NSUInteger end = NSMaxRange(range);
        while (end < text.length && UDIsBlank([text characterAtIndex:end])) end++;
        range.length = end - range.location;
    }
    return @[ [UDPlistTextChange changeOfRange:lines.length > range.length ? lines : range text:@""] ];
}

- (NSArray<UDPlistTextChange *> *)changesDuplicatingWithKey:(NSString *)key inText:(NSString *)text format:(UDPlistFormat)format {
    UDPlistItem *container = self.parent;
    if (!container || self.entryRange.location == NSNotFound) return @[];
    NSString *copy;
    if (container.type == UDPlistTypeDictionary) {
        NSString *written = format == UDPlistFormatXML ? [NSString stringWithFormat:@"<key>%@</key>", UDXMLEscape(key)]
                                                       : [UDPlistItem openStepStringOf:key ?: @""];
        NSUInteger afterKey = NSMaxRange(self.keyRange);
        copy = [written stringByAppendingString:[text substringWithRange:NSMakeRange(afterKey, NSMaxRange(self.entryRange) - afterKey)]];
    } else {
        copy = [text substringWithRange:self.entryRange];
    }
    NSUInteger index = [container.items indexOfObjectIdenticalTo:self];
    return [container _changesInsertingEntry:^NSString *(NSString *indent) { return copy; } atIndex:index + 1 inText:text format:format];
}

- (NSArray<UDPlistTextChange *> *)changesSortingKeysInText:(NSString *)text format:(UDPlistFormat)format {
    NSArray<UDPlistItem *> *items = self.items;
    if (self.type != UDPlistTypeDictionary || items.count < 2) return @[];
    NSArray<UDPlistItem *> *sorted = [items sortedArrayUsingComparator:^NSComparisonResult(UDPlistItem *a, UDPlistItem *b) {
        return [a.key ?: @"" caseInsensitiveCompare:b.key ?: @""];
    }];
    if ([sorted isEqualToArray:items]) return @[];
    BOOL onLines = YES;
    for (UDPlistItem *item in items) onLines = onLines && UDStartsLine(text, item.entryRange.location);
    if (!onLines) {
        NSRange all = NSUnionRange(items.firstObject.entryRange, items.lastObject.entryRange);
        NSMutableArray *entries = [NSMutableArray array];
        for (UDPlistItem *item in sorted) [entries addObject:[text substringWithRange:item.entryRange]];
        return @[ [UDPlistTextChange changeOfRange:all text:[entries componentsJoinedByString:@" "]] ];
    }
    // Each entry's lines, with the lines above it since the one before.
    NSUInteger start = self.isBraceless ? 0 : UDLineEnd(text, self.range.location) + 1;
    start = MIN(start, UDLineStart(text, items.firstObject.entryRange.location));
    NSMutableDictionary<NSValue *, NSString *> *segments = [NSMutableDictionary dictionary];
    NSUInteger from = start, end = start;
    for (UDPlistItem *item in items) {
        end = UDLineEnd(text, NSMaxRange(item.entryRange));
        NSString *segment = [text substringWithRange:NSMakeRange(from, end - from)];
        segments[[NSValue valueWithNonretainedObject:item]] = [segment stringByAppendingString:@"\n"];
        from = MIN(end + 1, text.length);
    }
    NSMutableString *written = [NSMutableString string];
    for (UDPlistItem *item in sorted) [written appendString:segments[[NSValue valueWithNonretainedObject:item]]];
    [written deleteCharactersInRange:NSMakeRange(written.length - 1, 1)];
    return @[ [UDPlistTextChange changeOfRange:NSMakeRange(start, end - start) text:written] ];
}

@end
