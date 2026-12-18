/*---------------------------------------------------------------------------------------------
 *  UDBuildSystem.m
 *--------------------------------------------------------------------------------------------*/

#import "UDBuildSystem.h"
#import "UDLanguageModeRegistry.h"
#import "UDExtension.h"
#import "UDScheme.h"

static NSMutableArray<Class> *UDRegisteredBuildSystems;

@implementation UDBuildSystem

+ (NSArray<Class> *)classes {
    NSMutableArray<Class> *classes = [NSMutableArray array];
    @synchronized ([UDBuildSystem class]) {
        if (UDRegisteredBuildSystems) [classes addObjectsFromArray:UDRegisteredBuildSystems];
    }
    for (id<UDExtension> extension in [UDLanguageModeRegistry sharedRegistry].extensions) {
        if ([extension respondsToSelector:@selector(buildSystemClasses)]) [classes addObjectsFromArray:[extension buildSystemClasses]];
    }
    return classes;
}

+ (void)registerClass:(Class)buildSystemClass {
    @synchronized ([UDBuildSystem class]) {
        if (!UDRegisteredBuildSystems) UDRegisteredBuildSystems = [NSMutableArray array];
        if (![UDRegisteredBuildSystems containsObject:buildSystemClass]) [UDRegisteredBuildSystems addObject:buildSystemClass];
    }
}

+ (NSArray<Class> *)classesBuilding:(UDProject *)project {
    NSMutableArray<Class> *building = [NSMutableArray array];
    for (Class kind in [self classes]) {
        if ([kind buildsProject:project]) [building addObject:kind];
    }
    return building;
}

+ (BOOL)buildsProject:(UDProject *)project {
    return NO;
}

+ (NSString *)name {
    return NSStringFromClass(self);
}

- (instancetype)initWithProject:(UDProject *)project {
    if ((self = [super init])) _project = project;
    return self;
}

- (NSString *)name {
    return [[self class] name];
}

- (NSDictionary *)inferredSettings {
    return @{};
}

- (NSArray<NSString *> *)programs {
    return @[];
}

- (NSArray<UDScheme *> *)schemes {
    NSDictionary *settings = [self inferredSettings] ?: @{};
    NSArray<NSString *> *programs = self.programs;
    if (!programs.count) return @[ [[UDScheme alloc] initWithName:self.name buildSystem:self settings:settings] ];
    NSMutableArray<UDScheme *> *schemes = [NSMutableArray array];
    for (NSString *program in programs) {
        NSMutableDictionary *its = [settings mutableCopy];
        NSMutableDictionary *run = [settings[@"run"] isKindOfClass:[NSDictionary class]] ? [settings[@"run"] mutableCopy] : [NSMutableDictionary dictionary];
        run[@"program"] = program;
        its[@"run"] = run;
        [schemes addObject:[[UDScheme alloc] initWithName:program.lastPathComponent.stringByDeletingPathExtension buildSystem:self settings:its]];
    }
    return schemes;
}

- (NSString *)testCommand {
    return nil;
}

- (BOOL)readLine:(NSString *)line inFolder:(NSString *)folder
      diagnostic:(UDDiagnosticItem **)diagnostic path:(NSString **)path {
    return NO;
}

- (NSArray<UDTestRunner *> *)testRunners {
    return @[];
}

@end
