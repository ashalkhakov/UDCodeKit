/*---------------------------------------------------------------------------------------------
 *  UDPlistKeyInfo.m
 *
 *  After PEKeyInfo.m of Plist Editor (nu-gap/PlistEditor), BSD-2-Clause,
 *  Copyright (c) 2026 Joseph Maloney.
 *--------------------------------------------------------------------------------------------*/

#import "UDPlistKeyInfo.h"

@interface UDPlistIssue ()
@property (nonatomic, copy, readwrite) NSString *text;
@property (nonatomic, copy, readwrite, nullable) NSString *fixTitle;
@property (nonatomic, readwrite, getter=isNote) BOOL note;
@property (nonatomic, copy) NSArray<NSNumber *> *path;
@property (nonatomic, copy, nullable) void (^fix)(id<UDPlistSource> source, NSArray<NSNumber *> *path);
@end

@implementation UDPlistIssue

- (void)fixInSource:(id<UDPlistSource>)source {
    if (_fix) _fix(source, _path);
}

@end

static NSDictionary<NSString *, NSString *> *UDKeyDescriptions(void) {
    static NSDictionary *descriptions;
    if (!descriptions) descriptions = @{
        @"GSTheme": @"The GNUstep theme every app loads at start, a bundle in Library/Themes.",
        @"GSBackHandlesWindowDecorations": @"YES: the window manager draws title bars and borders. NO: GNUstep draws them itself.",
        @"GSSuppressAppIcon": @"1 hides the app icon window GNUstep shows for each running app, for desktops where a Dock shows the apps.",
        @"GSAppOwnsMiniwindow": @"Whether an app draws its own miniwindow when a window is minimized. 0 leaves that to the desktop.",
        @"NSUseRunningCopy": @"1: opening an app that is already running brings that copy forward instead of starting another.",
        @"NSFont": @"The system font for controls and text, by PostScript name.",
        @"NSFontSize": @"The system font's size in points.",
        @"GSFileBrowserHideDotFiles": @"YES hides files whose names start with a dot in Open and Save panels.",
        @"GSFilenameExtensionDisplayMode": @"When Open and Save panels show file name extensions.",
        @"NSPrincipalClass": @"The class the bundle's code starts with: its principal class.",
        @"NSMainNibFile": @"The interface file loaded as the app starts, without its extension.",
        @"NSExecutable": @"The executable's name in the bundle (GNUstep's).",
        @"CFBundleExecutable": @"The executable's name in the bundle.",
        @"CFBundleIdentifier": @"The bundle's identifier, in reverse DNS form (org.example.App).",
        @"CFBundleName": @"The bundle's short name.",
        @"CFBundleShortVersionString": @"The version people see (1.2.3).",
        @"CFBundleVersion": @"The build number.",
        @"CFBundleIconFile": @"The icon file in the bundle's resources.",
        @"ApplicationName": @"The app's name, as GNUstep's About panel shows it.",
        @"ApplicationDescription": @"What the app is, in a line (GNUstep's About panel).",
        @"ApplicationRelease": @"The app's version (GNUstep's About panel).",
        @"Authors": @"Who wrote the app (GNUstep's About panel).",
        @"Copyright": @"The app's copyright line (GNUstep's About panel).",
        @"NSHumanReadableCopyright": @"The copyright line the About panel shows.",
        @"NSIcon": @"The app's icon file (GNUstep's).",
        @"NSTypes": @"The kinds of documents the app opens (GNUstep's).",
        @"CFBundleDocumentTypes": @"The kinds of documents the app opens.",
    };
    return descriptions;
}

static BOOL UDIsLeaf(UDPlistItem *item) {
    return !item.isContainer;
}

/// The first value an array has twice: both indexes.
static BOOL UDFindDuplicate(UDPlistItem *array, NSUInteger *first, NSUInteger *second, NSString **value) {
    NSMutableDictionary<NSString *, NSNumber *> *seen = [NSMutableDictionary dictionary];
    NSUInteger index = 0;
    for (UDPlistItem *item in array.items) {
        if (UDIsLeaf(item)) {
            NSString *key = [NSString stringWithFormat:@"%ld:%@", (long)item.type, [item displayValue]];
            NSNumber *at = seen[key];
            if (at) {
                *first = at.unsignedIntegerValue;
                *second = index;
                *value = [item displayValue];
                return YES;
            }
            seen[key] = @(index);
        }
        index++;
    }
    return NO;
}

@implementation UDPlistKeyInfo

+ (NSString *)descriptionOfItem:(UDPlistItem *)item {
    NSDictionary *descriptions = UDKeyDescriptions();
    NSString *description = item.key ? descriptions[item.key] : nil;
    if (description) return description;
    UDPlistItem *array = item.parent;
    if (array.type == UDPlistTypeArray && array.key && descriptions[array.key])
        return [NSString stringWithFormat:@"An entry of %@. %@", array.key, descriptions[array.key]];
    return nil;
}

+ (NSArray<UDPlistIssue *> *)issuesOfItem:(UDPlistItem *)item {
    NSMutableArray<UDPlistIssue *> *issues = [NSMutableArray array];
    if (item.type == UDPlistTypeString && ([item.value isEqualToString:@"YES"] || [item.value isEqualToString:@"NO"])) {
        UDPlistIssue *issue = [[UDPlistIssue alloc] init];
        issue.text = [NSString stringWithFormat:@"Kept as the text “%@”. Apps read it as %@, but a Boolean makes the type clear.",
                      item.value, [item.value isEqualToString:@"YES"] ? @"true" : @"false"];
        issue.fixTitle = @"Make Boolean";
        issue.path = [item path];
        UDPlistItem *converted = [item itemConvertedToType:UDPlistTypeBoolean];
        issue.fix = ^(id<UDPlistSource> source, NSArray<NSNumber *> *path) { [source setValue:converted ofItemAtPath:path]; };
        [issues addObject:issue];
    }
    NSUInteger first, second;
    NSString *value;
    if (item.type == UDPlistTypeArray && UDFindDuplicate(item, &first, &second, &value)) {
        UDPlistIssue *issue = [[UDPlistIssue alloc] init];
        issue.text = [NSString stringWithFormat:@"“%@” is listed twice (items %lu and %lu).", value, (unsigned long)first, (unsigned long)second];
        issue.fixTitle = @"Remove Duplicate";
        issue.path = [[item path] arrayByAddingObject:@(second)];
        issue.fix = ^(id<UDPlistSource> source, NSArray<NSNumber *> *path) { [source removeItemAtPath:path]; };
        [issues addObject:issue];
    }
    if (item.parent.type == UDPlistTypeDictionary && item.key) {
        NSArray<UDPlistItem *> *siblings = item.parent.items;
        NSUInteger index = [siblings indexOfObjectIdenticalTo:item];
        for (NSUInteger later = index + 1; index != NSNotFound && later < siblings.count; later++) {
            if (![siblings[later].key isEqualToString:item.key]) continue;
            UDPlistIssue *issue = [[UDPlistIssue alloc] init];
            issue.text = [NSString stringWithFormat:@"Ignored: “%@” is set again later in this dictionary (item %lu), and apps read that value.",
                          item.key, (unsigned long)later];
            issue.fixTitle = @"Remove This One";
            issue.path = [item path];
            issue.fix = ^(id<UDPlistSource> source, NSArray<NSNumber *> *path) { [source removeItemAtPath:path]; };
            [issues addObject:issue];
            break;
        }
    }
    if (item.type == UDPlistTypeString && item.parent.type == UDPlistTypeDictionary && [item.key hasPrefix:@"NSWindow Frame "]) {
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        for (NSString *part in [item.value componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]])
            if (part.length) [parts addObject:part];
        if (parts.count >= 4) {
            UDPlistIssue *issue = [[UDPlistIssue alloc] init];
            issue.note = YES;
            issue.text = [NSString stringWithFormat:@"Window frame: %@ × %@ at %@, %@%@.", parts[2], parts[3], parts[0], parts[1],
                          parts.count >= 8 ? [NSString stringWithFormat:@", saved on a %@ × %@ screen", parts[6], parts[7]] : @""];
            [issues addObject:issue];
        }
    }
    return issues;
}

+ (BOOL)itemHasWarning:(UDPlistItem *)item {
    for (UDPlistIssue *issue in [self issuesOfItem:item])
        if (!issue.isNote) return YES;
    return NO;
}

@end
