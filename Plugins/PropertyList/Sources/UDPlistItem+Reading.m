/*---------------------------------------------------------------------------------------------
 *  UDPlistItem+Reading.m
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistItem+Reading.h"
#import <UDCodeKit/UDSyntaxNode.h>

NSInteger UDLineOfIndex(NSString *text, NSUInteger index) {
    NSInteger line = 1;
    NSUInteger end = MIN(index, text.length);
    for (NSUInteger i = 0; i < end; i++)
        if ([text characterAtIndex:i] == '\n') line++;
    return line;
}

static BOOL UDIsComment(UDSyntaxNode *node) {
    return [node.type hasSuffix:@"_comment"] || [node.type isEqualToString:@"Comment"];
}

/// One reading of a text: what it found wrong first.
@interface UDPlistReader : NSObject {
@public
    NSString *_text;
    NSString *_problem;
    NSUInteger _problemAt;
}
@end

@implementation UDPlistReader

- (id)fail:(NSString *)problem at:(NSUInteger)index {
    if (!_problem) {
        _problem = problem;
        _problemAt = index;
    }
    return nil;
}

- (NSString *)textOf:(UDSyntaxNode *)node {
    return [_text substringWithRange:node.range];
}

/// A key or a value, and its items, from where they are in the text.
- (BOOL)addItem:(UDPlistItem *)item to:(UDPlistItem *)container at:(UDSyntaxNode *)node {
    if (container.type == UDPlistTypeDictionary) {
        for (UDPlistItem *other in container.items) {
            if ([other.key isEqualToString:item.key])
                return [self fail:[NSString stringWithFormat:@"The key “%@” is in this dictionary twice.", item.key] at:node.range.location] != nil;
        }
    }
    [container addItem:item];
    return YES;
}

// MARK: Old-style

- (NSString *)stringOfOpenStep:(UDSyntaxNode *)node {
    UDSyntaxNode *inner = node.namedChildren.firstObject;
    if ([inner.type isEqualToString:@"quoted_string"] || [inner.type isEqualToString:@"single_quoted_string"])
        return [UDPlistItem stringOfQuotedText:[self textOf:inner]];
    return [self textOf:node];
}

/// What is inside a GNUstep typed value: "5" of <*I5>.
- (NSString *)bodyOfTyped:(UDSyntaxNode *)node {
    NSString *text = [self textOf:node];
    if (text.length < 4) return @"";
    NSString *body = [[text substringWithRange:NSMakeRange(3, text.length - 4)]
                      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (body.length >= 2 && [body hasPrefix:@"\""] && [body hasSuffix:@"\""]) body = [body substringWithRange:NSMakeRange(1, body.length - 2)];
    return body;
}

- (UDPlistItem *)itemOfOpenStep:(UDSyntaxNode *)node key:(NSString *)key {
    NSString *type = node.type;
    UDPlistItem *item = nil;
    if ([type isEqualToString:@"dictionary"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeDictionary value:nil key:key];
        for (UDSyntaxNode *entry in node.namedChildren) {
            if (![entry.type isEqualToString:@"dictionary_entry"]) continue;
            if (![self addEntry:entry to:item]) return nil;
        }
    } else if ([type isEqualToString:@"array"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeArray value:nil key:key];
        for (UDSyntaxNode *element in node.namedChildren) {
            if (UDIsComment(element)) continue;
            UDPlistItem *child = [self itemOfOpenStep:element key:nil];
            if (!child) return nil;
            child.entryRange = element.range;
            [item addItem:child];
        }
    } else if ([type isEqualToString:@"string"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeString value:[self stringOfOpenStep:node] key:key];
    } else if ([type isEqualToString:@"number"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeString value:[self textOf:node] key:key];
    } else if ([type isEqualToString:@"data"]) {
        NSString *text = [self textOf:node];
        NSData *data = nil;
        if ([text hasPrefix:@"<["]) {
            NSString *base64 = [[[text substringWithRange:NSMakeRange(2, text.length - 4)]
                                 componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
            data = [[NSData alloc] initWithBase64EncodedString:base64 options:0];
        } else {
            data = [UDPlistItem dataOfHexString:text];
        }
        if (!data) return [self fail:@"The data isn't pairs of hex digits." at:node.range.location];
        item = [UDPlistItem itemOfType:UDPlistTypeData value:data key:key];
    } else if ([type isEqualToString:@"integer"] || [type isEqualToString:@"real"]) {
        NSString *error = nil;
        NSNumber *number = [UDPlistItem valueOfText:[self bodyOfTyped:node] type:UDPlistTypeNumber error:&error];
        if (!number) return [self fail:error at:node.range.location];
        if ([type isEqualToString:@"real"] && [UDPlistItem isIntegralNumber:number]) number = @(number.doubleValue);
        item = [UDPlistItem itemOfType:UDPlistTypeNumber value:number key:key];
    } else if ([type isEqualToString:@"boolean"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeBoolean value:@([[self bodyOfTyped:node] hasPrefix:@"Y"]) key:key];
    } else if ([type isEqualToString:@"date"]) {
        NSDate *date = [UDPlistItem dateOfString:[self bodyOfTyped:node]];
        if (!date) return [self fail:[NSString stringWithFormat:@"“%@” isn't a date.", [self bodyOfTyped:node]] at:node.range.location];
        item = [UDPlistItem itemOfType:UDPlistTypeDate value:date key:key];
    } else {
        return [self fail:@"This isn't a value." at:node.range.location];
    }
    item.range = node.range;
    return item;
}

- (BOOL)addEntry:(UDSyntaxNode *)entry to:(UDPlistItem *)dictionary {
    UDSyntaxNode *keyNode = [entry childForField:@"key"], *valueNode = [entry childForField:@"value"];
    if (!keyNode || !valueNode) return [self fail:@"An entry has no key or no value." at:entry.range.location] != nil;
    NSString *key = [keyNode.type isEqualToString:@"string"] ? [self stringOfOpenStep:keyNode] : [self textOf:keyNode];
    UDPlistItem *item = [self itemOfOpenStep:valueNode key:key];
    if (!item) return NO;
    item.keyRange = keyNode.range;
    item.entryRange = entry.range;
    return [self addItem:item to:dictionary at:keyNode];
}

- (UDPlistItem *)rootOfOpenStep:(UDSyntaxNode *)tree {
    NSMutableArray<UDSyntaxNode *> *values = [NSMutableArray array], *entries = [NSMutableArray array];
    for (UDSyntaxNode *node in tree.namedChildren) {
        if (UDIsComment(node)) continue;
        [[node.type isEqualToString:@"dictionary_entry"] ? entries : values addObject:node];
    }
    if (values.count == 1 && entries.count == 0) return [self itemOfOpenStep:values.firstObject key:nil];
    if (values.count) return [self fail:@"There is more than one value at the top." at:values.lastObject.range.location];
    UDPlistItem *root = [UDPlistItem itemOfType:UDPlistTypeDictionary value:nil key:nil];
    root.braceless = YES;
    root.range = NSMakeRange(0, _text.length);
    for (UDSyntaxNode *entry in entries)
        if (![self addEntry:entry to:root]) return nil;
    return root;
}

// MARK: XML

- (NSString *)nameOfElement:(UDSyntaxNode *)element {
    for (UDSyntaxNode *child in element.children) {
        if ([child.type isEqualToString:@"STag"] || [child.type isEqualToString:@"EmptyElemTag"]) {
            for (UDSyntaxNode *part in child.children)
                if ([part.type isEqualToString:@"Name"]) return [self textOf:part];
        }
    }
    return @"";
}

- (UDSyntaxNode *)contentOfElement:(UDSyntaxNode *)element {
    for (UDSyntaxNode *child in element.children)
        if ([child.type isEqualToString:@"content"]) return child;
    return nil;
}

- (NSArray<UDSyntaxNode *> *)elementsIn:(UDSyntaxNode *)element {
    NSMutableArray *elements = [NSMutableArray array];
    for (UDSyntaxNode *child in [self contentOfElement:element].children)
        if ([child.type isEqualToString:@"element"]) [elements addObject:child];
    return elements;
}

- (NSString *)textOfElement:(UDSyntaxNode *)element {
    UDSyntaxNode *content = [self contentOfElement:element];
    if (!content) return @"";
    NSMutableString *text = [NSMutableString string];
    for (UDSyntaxNode *child in content.children) {
        NSString *part = [self textOf:child];
        if ([child.type isEqualToString:@"CDSect"]) {
            if ([part hasPrefix:@"<![CDATA["] && [part hasSuffix:@"]]>"]) [text appendString:[part substringWithRange:NSMakeRange(9, part.length - 12)]];
        } else if ([child.type isEqualToString:@"CharData"] || [child.type isEqualToString:@"EntityRef"] || [child.type isEqualToString:@"CharRef"]) {
            [text appendString:[UDPlistItem stringOfXMLText:part]];
        }
    }
    return text;
}

- (UDPlistItem *)itemOfElement:(UDSyntaxNode *)element key:(NSString *)key {
    NSString *name = [self nameOfElement:element];
    NSString *trimmed = [[self textOfElement:element] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    UDPlistItem *item = nil;
    if ([name isEqualToString:@"dict"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeDictionary value:nil key:key];
        NSArray<UDSyntaxNode *> *elements = [self elementsIn:element];
        for (NSUInteger i = 0; i < elements.count; i += 2) {
            UDSyntaxNode *keyElement = elements[i];
            if (![[self nameOfElement:keyElement] isEqualToString:@"key"])
                return [self fail:[NSString stringWithFormat:@"A <%@> in a dictionary has no <key> before it.", [self nameOfElement:keyElement]] at:keyElement.range.location];
            if (i + 1 >= elements.count)
                return [self fail:[NSString stringWithFormat:@"The key “%@” has no value.", [self textOfElement:keyElement]] at:keyElement.range.location];
            UDSyntaxNode *valueElement = elements[i + 1];
            UDPlistItem *child = [self itemOfElement:valueElement key:[self textOfElement:keyElement]];
            if (!child) return nil;
            child.keyRange = keyElement.range;
            child.entryRange = NSUnionRange(keyElement.range, valueElement.range);
            if (![self addItem:child to:item at:keyElement]) return nil;
        }
    } else if ([name isEqualToString:@"array"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeArray value:nil key:key];
        for (UDSyntaxNode *child in [self elementsIn:element]) {
            UDPlistItem *value = [self itemOfElement:child key:nil];
            if (!value) return nil;
            value.entryRange = child.range;
            [item addItem:value];
        }
    } else if ([name isEqualToString:@"string"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeString value:[self textOfElement:element] key:key];
    } else if ([name isEqualToString:@"integer"] || [name isEqualToString:@"real"]) {
        NSString *error = nil;
        NSNumber *number = [UDPlistItem valueOfText:trimmed type:UDPlistTypeNumber error:&error];
        if (!number) return [self fail:[NSString stringWithFormat:@"“%@” isn't a number.", trimmed] at:element.range.location];
        if ([name isEqualToString:@"real"] && [UDPlistItem isIntegralNumber:number]) number = @(number.doubleValue);
        item = [UDPlistItem itemOfType:UDPlistTypeNumber value:number key:key];
    } else if ([name isEqualToString:@"true"] || [name isEqualToString:@"false"]) {
        item = [UDPlistItem itemOfType:UDPlistTypeBoolean value:@([name isEqualToString:@"true"]) key:key];
    } else if ([name isEqualToString:@"date"]) {
        NSDate *date = [UDPlistItem dateOfString:trimmed];
        if (!date) return [self fail:[NSString stringWithFormat:@"“%@” isn't a date like 2026-12-17T10:00:00Z.", trimmed] at:element.range.location];
        item = [UDPlistItem itemOfType:UDPlistTypeDate value:date key:key];
    } else if ([name isEqualToString:@"data"]) {
        NSString *base64 = [[trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
        NSData *data = [[NSData alloc] initWithBase64EncodedString:base64 options:0];
        if (!data) return [self fail:@"The <data> isn't base64." at:element.range.location];
        item = [UDPlistItem itemOfType:UDPlistTypeData value:data key:key];
    } else {
        return [self fail:[NSString stringWithFormat:@"<%@> isn't a property list's.", name] at:element.range.location];
    }
    item.range = element.range;
    return item;
}

- (UDPlistItem *)rootOfXML:(UDSyntaxNode *)tree {
    UDSyntaxNode *plist = [tree childForField:@"root"];
    if (!plist) {
        for (UDSyntaxNode *child in tree.children)
            if ([child.type isEqualToString:@"element"]) plist = child;
    }
    if (!plist || ![[self nameOfElement:plist] isEqualToString:@"plist"])
        return [self fail:@"The document doesn't start with <plist>." at:plist ? plist.range.location : 0];
    NSArray<UDSyntaxNode *> *values = [self elementsIn:plist];
    if (values.count != 1)
        return [self fail:values.count ? @"There is more than one value in the <plist>." : @"The <plist> is empty." at:plist.range.location];
    UDPlistItem *root = [self itemOfElement:values.firstObject key:nil];
    root.entryRange = root.range;
    return root;
}

@end

@implementation UDPlistItem (Reading)

+ (UDPlistItem *)rootOfText:(NSString *)text tree:(UDSyntaxNode *)tree format:(UDPlistFormat)format
                     problem:(NSString **)problem line:(NSInteger *)line {
    UDPlistReader *reader = [[UDPlistReader alloc] init];
    reader->_text = text;
    UDPlistItem *root = nil;
    UDSyntaxNode *error = [tree firstError];
    if (error) {
        NSString *what = error.isMissing ? [NSString stringWithFormat:@"A “%@” is missing here.", error.type] : @"The text can't be read here.";
        [reader fail:what at:error.range.location];
    } else {
        root = format == UDPlistFormatXML ? [reader rootOfXML:tree] : [reader rootOfOpenStep:tree];
    }
    if (!root) {
        if (problem) *problem = reader->_problem ?: @"The text can't be read.";
        if (line) *line = UDLineOfIndex(text, reader->_problemAt);
    }
    return root;
}

+ (NSString *)stringOfQuotedText:(NSString *)text {
    NSUInteger length = text.length;
    if (length < 2) return @"";
    NSMutableString *string = [NSMutableString stringWithCapacity:length];
    for (NSUInteger i = 1; i + 1 < length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c != '\\' || i + 2 >= length) {
            [string appendFormat:@"%C", c];
            continue;
        }
        unichar e = [text characterAtIndex:++i];
        switch (e) {
            case 'n': [string appendString:@"\n"]; break;
            case 't': [string appendString:@"\t"]; break;
            case 'r': [string appendString:@"\r"]; break;
            case 'a': [string appendString:@"\a"]; break;
            case 'b': [string appendString:@"\b"]; break;
            case 'f': [string appendString:@"\f"]; break;
            case 'v': [string appendString:@"\v"]; break;
            case 'U': case 'u': {
                unsigned value = 0, digits = 0;
                while (digits < 4 && i + 2 < length) {
                    unichar h = [text characterAtIndex:i + 1];
                    int digit = (h >= '0' && h <= '9') ? h - '0' : (h >= 'a' && h <= 'f') ? h - 'a' + 10 : (h >= 'A' && h <= 'F') ? h - 'A' + 10 : -1;
                    if (digit < 0) break;
                    value = value * 16 + digit;
                    digits++;
                    i++;
                }
                [string appendFormat:@"%C", (unichar)value];
                break;
            }
            default:
                if (e >= '0' && e <= '7') {
                    unsigned value = e - '0', digits = 1;
                    while (digits < 3 && i + 2 < length && [text characterAtIndex:i + 1] >= '0' && [text characterAtIndex:i + 1] <= '7') {
                        value = value * 8 + ([text characterAtIndex:++i] - '0');
                        digits++;
                    }
                    [string appendFormat:@"%C", (unichar)value];
                } else {
                    [string appendFormat:@"%C", e];
                }
        }
    }
    return string;
}

+ (NSString *)stringOfXMLText:(NSString *)text {
    if ([text rangeOfString:@"&"].location == NSNotFound) return text;
    NSMutableString *string = [NSMutableString string];
    NSScanner *scanner = [NSScanner scannerWithString:text];
    scanner.charactersToBeSkipped = nil;
    while (!scanner.isAtEnd) {
        NSString *part = nil;
        if ([scanner scanUpToString:@"&" intoString:&part]) [string appendString:part];
        if (scanner.isAtEnd) break;
        scanner.scanLocation += 1;
        NSString *name = nil;
        [scanner scanUpToString:@";" intoString:&name];
        if (!scanner.isAtEnd) scanner.scanLocation += 1;
        NSDictionary *named = @{ @"amp": @"&", @"lt": @"<", @"gt": @">", @"quot": @"\"", @"apos": @"'" };
        if (named[name]) [string appendString:named[name]];
        else if ([name hasPrefix:@"#x"] || [name hasPrefix:@"#X"]) {
            unsigned value = 0;
            [[NSScanner scannerWithString:[name substringFromIndex:2]] scanHexInt:&value];
            [string appendFormat:@"%C", (unichar)value];
        } else if ([name hasPrefix:@"#"]) {
            [string appendFormat:@"%C", (unichar)[name substringFromIndex:1].intValue];
        } else {
            [string appendFormat:@"&%@;", name ?: @""];
        }
    }
    return string;
}

@end
