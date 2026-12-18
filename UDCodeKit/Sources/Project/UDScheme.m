/*---------------------------------------------------------------------------------------------
 *  UDScheme.m
 *--------------------------------------------------------------------------------------------*/

#import "UDScheme.h"
#import "UDBuildSystem.h"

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

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@>", NSStringFromClass([self class]), _identifier];
}

@end
