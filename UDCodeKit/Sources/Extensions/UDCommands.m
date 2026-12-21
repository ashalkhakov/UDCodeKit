/*---------------------------------------------------------------------------------------------
 *  UDCommands.m
 *--------------------------------------------------------------------------------------------*/

#import "UDCommands.h"

NSString *const UDMenuNewFile = @"file/newFile";
NSString *const UDMenuNewProject = @"file/newProject";
NSString *const UDCommandShowNewFileEntries = @"welcome.showNewFileEntries";
NSString *const UDCommandSourceBuiltIn = @"Built-In";

@implementation UDMenuEntry

- (instancetype)initWithCommand:(NSString *)command title:(NSString *)title group:(NSString *)group
                         source:(NSString *)source order:(NSInteger)order {
    if (!(self = [super init])) return nil;
    _command = [command copy];
    _title = [title copy];
    _group = [group copy];
    _source = [source copy];
    _order = order;
    return self;
}

@end

@implementation UDCommandRegistry {
    NSMutableDictionary<NSString *, UDCommandHandler> *_handlers;
    /// command → its title (shortTitle, else title)
    NSMutableDictionary<NSString *, NSString *> *_titles;
    /// menu → its entries: @{command, group, source, order}
    NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *_menus;
}

+ (UDCommandRegistry *)sharedRegistry {
    static UDCommandRegistry *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[UDCommandRegistry alloc] init]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _handlers = [NSMutableDictionary dictionary];
    _titles = [NSMutableDictionary dictionary];
    _menus = [NSMutableDictionary dictionary];
    return self;
}

- (void)registerCommand:(NSString *)command handler:(UDCommandHandler)handler {
    _handlers[command] = [handler copy];
}

- (BOOL)hasCommand:(NSString *)command {
    return _handlers[command] != nil;
}

- (nullable id)executeCommand:(NSString *)command workbench:(nullable id<UDWorkbench>)workbench arguments:(NSArray *)arguments {
    UDCommandHandler handler = _handlers[command];
    if (!handler) {
        NSLog(@"UDCommandRegistry: command '%@' not found", command);
        return nil;
    }
    return handler(workbench, arguments);
}

- (void)addContributions:(NSDictionary *)contributes source:(NSString *)source {
    if (![contributes isKindOfClass:[NSDictionary class]]) return;
    NSArray *commands = contributes[@"commands"];
    for (NSDictionary *command in [commands isKindOfClass:[NSArray class]] ? commands : @[]) {
        if (![command isKindOfClass:[NSDictionary class]] || ![command[@"command"] isKindOfClass:[NSString class]]) continue;
        NSString *title = [command[@"shortTitle"] length] ? command[@"shortTitle"] : command[@"title"];
        if ([title isKindOfClass:[NSString class]] && title.length) _titles[command[@"command"]] = title;
    }
    NSDictionary *menus = contributes[@"menus"];
    if (![menus isKindOfClass:[NSDictionary class]]) return;
    [menus enumerateKeysAndObjectsUsingBlock:^(NSString *menu, NSArray *items, BOOL *stop) {
        if (![items isKindOfClass:[NSArray class]]) return;
        for (NSDictionary *item in items) {
            if (![item isKindOfClass:[NSDictionary class]] || ![item[@"command"] isKindOfClass:[NSString class]]) continue;
            NSString *group = [item[@"group"] isKindOfClass:[NSString class]] ? item[@"group"] : @"";
            // VS Code's "group@order"
            NSInteger order = 0;
            NSRange at = [group rangeOfString:@"@"];
            if (at.location != NSNotFound) {
                order = [[group substringFromIndex:NSMaxRange(at)] integerValue];
                group = [group substringToIndex:at.location];
            }
            [self _addEntry:@{ @"command": item[@"command"], @"group": group, @"source": source, @"order": @(order) } toMenu:menu];
        }
    }];
}

- (void)appendMenuItemToMenu:(NSString *)menu command:(NSString *)command title:(NSString *)title
                       group:(NSString *)group order:(NSInteger)order {
    _titles[command] = title;
    [self _addEntry:@{ @"command": command, @"group": group, @"source": UDCommandSourceBuiltIn, @"order": @(order) } toMenu:menu];
}

- (void)_addEntry:(NSDictionary *)entry toMenu:(NSString *)menu {
    NSMutableArray *entries = _menus[menu];
    if (!entries) _menus[menu] = entries = [NSMutableArray array];
    for (NSDictionary *each in entries)
        if ([each[@"command"] isEqualToString:entry[@"command"]] && [each[@"source"] isEqualToString:entry[@"source"]]) return;
    [entries addObject:entry];
}

- (NSArray<UDMenuEntry *> *)entriesOfMenu:(NSString *)menu {
    NSMutableArray<UDMenuEntry *> *entries = [NSMutableArray array];
    for (NSDictionary *entry in _menus[menu]) {
        NSString *title = _titles[entry[@"command"]];
        if (!title) continue;
        [entries addObject:[[UDMenuEntry alloc] initWithCommand:entry[@"command"] title:title group:entry[@"group"]
                                                         source:entry[@"source"] order:[entry[@"order"] integerValue]]];
    }
    return entries;
}

@end
