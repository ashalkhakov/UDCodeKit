/*---------------------------------------------------------------------------------------------
 *  UDScheme.m
 *--------------------------------------------------------------------------------------------*/

#import "UDScheme.h"
#import "UDBuildSystem.h"
#import "UDProject.h"
#import "UDSchemeRunOptions.h"

@implementation UDScheme

- (instancetype)initWithName:(NSString *)name buildSystem:(UDBuildSystem *)buildSystem settings:(NSDictionary *)settings {
    if (!(self = [super init])) return nil;
    _name = [name copy];
    _buildSystem = buildSystem;
    _identifier = [NSString stringWithFormat:@"%@: %@", buildSystem.name ?: @"", name];
    _settings = [settings copy] ?: @{};
    return self;
}

- (NSString *)program {
    NSDictionary *run = [_settings[@"run"] isKindOfClass:[NSDictionary class]] ? _settings[@"run"] : nil;
    id program = run[@"program"];
    return [program isKindOfClass:[NSString class]] && [program length] ? program : nil;
}

- (BOOL)runs {
    return self.program != nil;
}

- (UDSchemeRunOptions *)runOptions {
    UDSchemeRunOptions *options = [[UDSchemeRunOptions alloc] init];
    NSDictionary *run = [self.buildSystem.project settingsOfScheme:self][@"run"];
    if (![run isKindOfClass:[NSDictionary class]]) return options;
    id arguments = run[@"arguments"];
    if ([arguments isKindOfClass:[NSString class]]) arguments = [UDProject argumentsOfCommandLine:arguments];
    if ([arguments isKindOfClass:[NSArray class]]) {
        for (id word in arguments) {
            if ([word isKindOfClass:[NSString class]]) [options.arguments addObject:[UDSchemeOption argument:[UDProject quotedArgument:word] enabled:YES]];
        }
    }
    NSDictionary *environment = [run[@"environment"] isKindOfClass:[NSDictionary class]] ? run[@"environment"] : @{};
    for (NSString *name in [environment.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        id value = environment[name];
        if ([name isKindOfClass:[NSString class]] && [value isKindOfClass:[NSString class]])
            [options.environment addObject:[UDSchemeOption variable:name value:value enabled:YES]];
    }
    return options;
}

- (BOOL)saveRunOptions:(UDSchemeRunOptions *)options error:(NSError **)error {
    UDProject *project = self.buildSystem.project;
    NSMutableDictionary *section = [[project settingsOfScheme:self] mutableCopy];
    NSMutableDictionary *run = [section[@"run"] isKindOfClass:[NSDictionary class]] ? [section[@"run"] mutableCopy] : [NSMutableDictionary dictionary];
    NSArray<NSString *> *words = options.enabledArgumentWords;
    NSDictionary *environment = options.enabledEnvironment;
    if (words.count) run[@"arguments"] = words;
    else [run removeObjectForKey:@"arguments"];
    if (environment.count) run[@"environment"] = environment;
    else [run removeObjectForKey:@"environment"];
    if (run.count) section[@"run"] = run;
    else [section removeObjectForKey:@"run"];
    return [project setSettings:section ofScheme:self error:error];
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@>", NSStringFromClass([self class]), _identifier];
}

@end
