/*---------------------------------------------------------------------------------------------
 *  UDSchemeRunOptions.m
 *--------------------------------------------------------------------------------------------*/

#import "UDSchemeRunOptions.h"
#import "UDProject.h"

@implementation UDSchemeOption

+ (instancetype)argument:(NSString *)text enabled:(BOOL)enabled {
    UDSchemeOption *option = [[self alloc] init];
    option.value = text;
    option.enabled = enabled;
    return option;
}

+ (instancetype)variable:(NSString *)name value:(NSString *)value enabled:(BOOL)enabled {
    UDSchemeOption *option = [self argument:value enabled:enabled];
    option.name = name;
    return option;
}

- (instancetype)init {
    if ((self = [super init])) _value = @"";
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    UDSchemeOption *copy = [[[self class] allocWithZone:zone] init];
    copy.name = _name;
    copy.value = _value;
    copy.enabled = _enabled;
    return copy;
}

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[UDSchemeOption class]]) return NO;
    UDSchemeOption *option = other;
    return option.enabled == _enabled && [option.value isEqualToString:_value]
        && ((!option.name && !_name) || [option.name isEqualToString:_name]);
}

- (NSUInteger)hash {
    return _value.hash ^ _name.hash;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@%@%@%@>", _enabled ? @"" : @"off: ", _name ?: @"", _name ? @"=" : @"", _value];
}

@end

@implementation UDSchemeAction

+ (instancetype)actionWithTitle:(NSString *)title script:(NSString *)script {
    UDSchemeAction *action = [[self alloc] init];
    action.title = title;
    action.script = script;
    return action;
}

- (instancetype)init {
    if ((self = [super init])) {
        _title = @"Run Script";
        _script = @"";
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    return [[self class] actionWithTitle:_title script:_script];
}

- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[UDSchemeAction class]] && [[other title] isEqualToString:_title]
        && [[other script] isEqualToString:_script];
}

- (NSUInteger)hash {
    return _script.hash;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %@>", _title, _script];
}

@end

@implementation UDSchemeRunOptions

- (instancetype)init {
    if ((self = [super init])) {
        _arguments = [NSMutableArray array];
        _environment = [NSMutableArray array];
        _executableTitle = @"Executable";
        _takesArguments = YES;
    }
    return self;
}

- (NSArray<NSString *> *)enabledArgumentWords {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (UDSchemeOption *argument in _arguments) {
        if (argument.enabled) [words addObjectsFromArray:[UDProject argumentsOfCommandLine:argument.value]];
    }
    return words;
}

- (NSDictionary<NSString *, NSString *> *)enabledEnvironment {
    NSMutableDictionary<NSString *, NSString *> *environment = [NSMutableDictionary dictionary];
    for (UDSchemeOption *variable in _environment) {
        if (variable.enabled && variable.name.length) environment[variable.name] = variable.value;
    }
    return environment;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@ %@ arguments %@ environment %@ pre-actions %@>", NSStringFromClass([self class]),
            _executableTitle, _executable, _arguments, _environment, _preActions];
}

@end
