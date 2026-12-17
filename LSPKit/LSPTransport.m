//
//  LSPTransport.m
//  LSPKit
//

#import "LSPTransport.h"
#import "LSPSystem.h"

/// The modes the streams are read in: a menu being tracked or a modal panel
/// does not hold the messages back.
static NSArray<NSString *> *LSPTransportModes(void) {
    return [NSArray arrayWithObjects:NSDefaultRunLoopMode, @"NSModalPanelRunLoopMode",
            @"NSEventTrackingRunLoopMode", nil];
}

@interface LSPTransport () {
    NSMutableData *_buffer;
    NSFileHandle *_readHandle;
    NSFileHandle *_writeHandle;
    NSFileHandle *_errorHandle;
    BOOL _open;
    BOOL _closed;       // the delegate has heard, or was told nothing more
    BOOL _readEnded;
    BOOL _terminated;
}
@end

@implementation LSPTransport

+ (NSDictionary<NSString *, NSString *> *)hostEnvironment {
    return [self hostEnvironmentOf:[[NSProcessInfo processInfo] environment]];
}

+ (NSDictionary<NSString *, NSString *> *)hostEnvironmentOf:(NSDictionary<NSString *, NSString *> *)environment {
    // Windows' names are case-blind, and started from Explorer or the Start
    // menu its PATH is "Path": one PATH, the name everything here reads and
    // sets (a "Path" beside it would be the one a child takes)
    for (NSString *key in [environment allKeys]) {
        if ([key isEqualToString:@"PATH"] || [key caseInsensitiveCompare:@"PATH"] != NSOrderedSame) continue;
        NSMutableDictionary *named = [environment mutableCopy];
        if ([named objectForKey:@"PATH"] == nil) [named setObject:[environment objectForKey:key] forKey:@"PATH"];
        [named removeObjectForKey:key];
        environment = named;
    }
    NSString *hostPath = [environment objectForKey:@"APPIMAGE_HOST_PATH"];
    if (hostPath == nil) return environment;
    NSMutableDictionary *host = [environment mutableCopy];
    [host setObject:hostPath forKey:@"PATH"];
    NSString *libraries = [environment objectForKey:@"APPIMAGE_HOST_LD_LIBRARY_PATH"];
    if ([libraries length]) [host setObject:libraries forKey:@"LD_LIBRARY_PATH"];
    else [host removeObjectForKey:@"LD_LIBRARY_PATH"];
    for (NSString *key in [environment allKeys]) {
        if ([key hasPrefix:@"GNUSTEP_"] || [key hasPrefix:@"APPIMAGE_HOST_"]) [host removeObjectForKey:key];
    }
    [host removeObjectsForKeys:[NSArray arrayWithObjects:@"FONTCONFIG_FILE", @"APPDIR", @"APPIMAGE", @"ARGV0", @"OWD", nil]];
    return host;
}

- (instancetype)initWithLaunchPath:(NSString *)path
                         arguments:(NSArray<NSString *> *)arguments
              currentDirectoryPath:(NSString *)directory {
    self = [super init];
    if (!self) return nil;
    // A process that has ended must not end the app with it: writing to its
    // pipe then fails (and -sendMessage: says so) instead of raising SIGPIPE.
    LSPIgnoreBrokenPipes();
    NSPipe *input = [NSPipe pipe], *output = [NSPipe pipe], *error = [NSPipe pipe];
    _task = [[NSTask alloc] init];
    [_task setStandardInput:input];
    [_task setStandardOutput:output];
    [_task setStandardError:error];
    if (directory) [_task setCurrentDirectoryPath:directory];
    [_task setLaunchPath:path];
    [_task setArguments:arguments];
    [_task setEnvironment:[LSPTransport hostEnvironment]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_taskDidTerminate:)
                                                 name:NSTaskDidTerminateNotification object:_task];
    @try {
        [_task launch];
    } @catch (NSException *e) {
        NSString *reason = [NSString stringWithFormat:@"Could not start %@: %@", path, [e reason]];
        _launchError = [NSError errorWithDomain:NSPOSIXErrorDomain code:ENOENT
                                       userInfo:[NSDictionary dictionaryWithObject:reason forKey:NSLocalizedDescriptionKey]];
        [[NSNotificationCenter defaultCenter] removeObserver:self];
        _task = nil;
        [self performSelector:@selector(_didClose) withObject:nil afterDelay:0 inModes:LSPTransportModes()];
        return self;
    }
    [self _openReading:[output fileHandleForReading] writing:[input fileHandleForWriting]];
    _errorHandle = [error fileHandleForReading];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_errorRead:)
                                                 name:NSFileHandleReadCompletionNotification object:_errorHandle];
    [_errorHandle readInBackgroundAndNotifyForModes:LSPTransportModes()];
    return self;
}

- (instancetype)initWithReadHandle:(NSFileHandle *)readHandle writeHandle:(NSFileHandle *)writeHandle {
    self = [super init];
    if (!self) return nil;
    LSPIgnoreBrokenPipes();
    [self _openReading:readHandle writing:writeHandle];
    return self;
}

- (void)_openReading:(NSFileHandle *)readHandle writing:(NSFileHandle *)writeHandle {
    _buffer = [NSMutableData data];
    _readHandle = readHandle;
    _writeHandle = writeHandle;
    _open = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_read:)
                                                 name:NSFileHandleReadCompletionNotification object:_readHandle];
    [_readHandle readInBackgroundAndNotifyForModes:LSPTransportModes()];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isOpen {
    return _open;
}

#pragma mark Reading

- (void)_read:(NSNotification *)note {
    // The delegate may let go of whoever holds this, at any message.
    __attribute__((objc_precise_lifetime)) LSPTransport *keep = self;
    NSData *data = [[note userInfo] objectForKey:NSFileHandleNotificationDataItem];
    if ([data length] == 0) {
        // The end; a process's also waits for its termination.
        _readEnded = YES;
        if (_task == nil || _terminated) [self _didClose];
        return;
    }
    [self _didReceiveData:data];
    if (_open) [[note object] readInBackgroundAndNotifyForModes:LSPTransportModes()];
}

- (void)_errorRead:(NSNotification *)note {
    NSData *data = [[note userInfo] objectForKey:NSFileHandleNotificationDataItem];
    if ([data length] == 0) return;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    id<LSPTransportDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(transport:didReceiveErrorOutput:)]) {
        [delegate transport:self didReceiveErrorOutput:text ?: @""];
    } else {
        NSLog(@"stderr: %@", text);
    }
    if (_open) [[note object] readInBackgroundAndNotifyForModes:LSPTransportModes()];
}

/// The header fields of a message ("Name: value" lines), by name.
static NSDictionary *LSPParseHeaders(NSData *header) {
    NSString *text = [[NSString alloc] initWithData:header encoding:NSASCIIStringEncoding];
    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    for (NSString *line in [text componentsSeparatedByString:@"\r\n"]) {
        NSRange colon = [line rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *name = [[line substringToIndex:colon.location]
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *value = [[line substringFromIndex:NSMaxRange(colon)]
                           stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        [fields setObject:value forKey:[name lowercaseString]];
    }
    return fields;
}

/// Messages as they arrive: a header ending in a blank line, then
/// Content-Length bytes of JSON. Data may hold part of one, or several.
- (void)_didReceiveData:(NSData *)data {
    [_buffer appendData:data];
    NSData *separator = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    NSData *contentLength = [@"Content-Length:" dataUsingEncoding:NSASCIIStringEncoding];
    while (_open) {
        // a message's header begins with its Content-Length (LSP's, DAP's):
        // what comes before it is no message's, and is passed on, so that the
        // messages after it are read as they are
        NSRange start = [_buffer rangeOfData:contentLength options:0 range:NSMakeRange(0, [_buffer length])];
        if (start.location == NSNotFound) return;
        if (start.location > 0) {
            [self _passOnOutputBetweenMessages:[_buffer subdataWithRange:NSMakeRange(0, start.location)]];
            [_buffer replaceBytesInRange:NSMakeRange(0, start.location) withBytes:NULL length:0];
            continue;
        }
        NSRange end = [_buffer rangeOfData:separator options:0 range:NSMakeRange(0, [_buffer length])];
        if (end.location == NSNotFound) return;
        NSDictionary *headers = LSPParseHeaders([_buffer subdataWithRange:NSMakeRange(0, end.location)]);
        NSUInteger length = (NSUInteger)[[headers objectForKey:@"content-length"] integerValue];
        NSUInteger bodyStart = NSMaxRange(end);
        if ([_buffer length] < bodyStart + length) return;   // the rest is still coming
        NSData *body = [_buffer subdataWithRange:NSMakeRange(bodyStart, length)];
        [_buffer replaceBytesInRange:NSMakeRange(0, bodyStart + length) withBytes:NULL length:0];

        NSError *error = nil;
        NSDictionary *message = [NSJSONSerialization JSONObjectWithData:body options:0 error:&error];
        if (![message isKindOfClass:[NSDictionary class]]) {
            NSLog(@"LSPKit: not a JSON object: %@", error);
            continue;
        }
        [_delegate transport:self didReceiveMessage:message];
    }
}

- (void)_passOnOutputBetweenMessages:(NSData *)data {
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                  ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    if (!text.length) return;
    id<LSPTransportDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(transport:didReceiveOutputBetweenMessages:)]) {
        [delegate transport:self didReceiveOutputBetweenMessages:text];
    } else {
        NSLog(@"LSPKit: not a message: %@", text);
    }
}

#pragma mark Writing

+ (NSData *)frameForMessage:(NSDictionary *)message {
    NSData *json = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    if (json == nil) return nil;
    NSString *header = [NSString stringWithFormat:@"Content-Length: %lu\r\n\r\n", (unsigned long)[json length]];
    NSMutableData *frame = [NSMutableData dataWithData:[header dataUsingEncoding:NSASCIIStringEncoding]];
    [frame appendData:json];
    return frame;
}

- (void)sendMessage:(NSDictionary *)message {
    if (!_open) return;
    NSData *frame = [[self class] frameForMessage:message];
    if (frame == nil) {
        NSLog(@"LSPKit: not JSON: %@", message);
        return;
    }
    @try {
        [_writeHandle writeData:frame];
    } @catch (NSException *e) {
        NSLog(@"LSPKit: the other end is not reading: %@", [e reason]);
    }
}

#pragma mark Closing

- (void)_taskDidTerminate:(NSNotification *)note {
    __attribute__((objc_precise_lifetime)) LSPTransport *keep = self;
    _terminated = YES;
    if (_readEnded) {
        [self _didClose];
    } else {
        // What it wrote before it ended is read first; a child of its own
        // holding the pipe open does not keep it from closing.
        [self performSelector:@selector(_didClose) withObject:nil afterDelay:1 inModes:LSPTransportModes()];
    }
}

- (void)_didClose {
    if (_closed) return;
    _closed = YES;
    [self _closeStreams];
    id<LSPTransportDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(transportDidClose:)]) {
        [delegate transportDidClose:self];
    }
}

- (void)_closeStreams {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    _open = NO;
    @try {
        [_writeHandle closeFile];
        [_readHandle closeFile];
        [_errorHandle closeFile];
    } @catch (NSException *e) {
    }
}

- (void)terminate {
    if ([_task isRunning]) {
        [_task terminate];
    } else if (_task == nil) {
        [self _didClose];
    }
}

- (void)close {
    _closed = YES;
    [self _closeStreams];
    if ([_task isRunning]) [_task terminate];
}

@end
