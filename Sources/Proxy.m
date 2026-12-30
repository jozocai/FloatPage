#import "Proxy.h"
#import <Network/Network.h>
#include <arpa/inet.h>

static NSString *const ModeKey = @"ProxyMode";
static NSString *const CustomKey = @"CustomProxy";

static NSString *Trim(NSString *text) {
    if (![text isKindOfClass:NSString.class]) return nil;
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

// A bare host, never a URL, a user:password pair or an embedded port.
static NSString *ValidatedHost(NSString *value) {
    NSString *host = Trim(value);
    if (!host.length || host.length > 254 || ![host canBeConvertedToEncoding:NSASCIIStringEncoding] ||
        [host rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;

    if ([host containsString:@":"]) {
        if ([host hasPrefix:@"["] && [host hasSuffix:@"]"])
            host = [host substringWithRange:NSMakeRange(1, host.length - 2)];
        struct in6_addr address;
        return inet_pton(AF_INET6, host.UTF8String, &address) == 1 ? host : nil;
    }
    if ([host rangeOfString:@"^[0-9.]+$" options:NSRegularExpressionSearch].location != NSNotFound) {
        struct in_addr address;
        return inet_pton(AF_INET, host.UTF8String, &address) == 1 ? host : nil;
    }
    NSString *name = [host hasSuffix:@"."] ? [host substringToIndex:host.length - 1] : host;
    if (name.length > 253) return nil;
    for (NSString *label in [name componentsSeparatedByString:@"."]) {
        if (!label.length || label.length > 63 || [label hasPrefix:@"-"] || [label hasSuffix:@"-"] ||
            [label rangeOfString:@"[^a-zA-Z0-9-]" options:NSRegularExpressionSearch].location != NSNotFound)
            return nil;
    }
    return host;
}

@implementation FPProxy
- (instancetype)initWithMode:(FPProxyMode)mode host:(NSString *)host port:(NSInteger)port socks:(BOOL)socks {
    self = [super init];
    if (!self) return nil;
    _mode = mode;
    _host = [host copy];
    _port = port;
    _socks = socks;
    return self;
}

+ (BOOL)supported {
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 140000
    if (@available(macOS 14.0, *)) return YES;
#endif
    return NO;
}

+ (instancetype)system {
    return [[self alloc] initWithMode:FPProxySystem host:@"" port:0 socks:NO];
}

+ (instancetype)defaultProxy {
    return [[self alloc] initWithMode:FPProxyCustom host:@"127.0.0.1" port:7897 socks:NO];
}

+ (instancetype)savedOrDefault {
    return self.savedCustom ?: self.defaultProxy;
}

+ (BOOL)isValidPort:(NSString *)port {
    NSString *number = Trim(port);
    return number.length > 0 && number.length <= 5 &&
           [number rangeOfString:@"[^0-9]" options:NSRegularExpressionSearch].location == NSNotFound &&
           number.integerValue >= 1 && number.integerValue <= 65535;
}

+ (instancetype)customHost:(NSString *)host port:(NSString *)port socks:(BOOL)socks {
    NSString *name = ValidatedHost(host);
    if (!name || ![self isValidPort:port]) return nil;
    return [[self alloc] initWithMode:FPProxyCustom host:name port:Trim(port).integerValue socks:socks];
}

- (NSString *)displayName {
    if (_mode == FPProxySystem) return @"跟随系统";
    NSString *label = _socks ? @"SOCKS5" : @"HTTP CONNECT";
    NSString *name = [_host containsString:@":"] ? [NSString stringWithFormat:@"[%@]", _host] : _host;
    return [NSString stringWithFormat:@"%@ · %@:%ld", label, name, (long)_port];
}

+ (instancetype)savedCustom {
    NSDictionary *profile = [NSUserDefaults.standardUserDefaults dictionaryForKey:CustomKey];
    NSNumber *socks = profile[@"socks"];
    if (![socks isEqual:@(YES)] && ![socks isEqual:@(NO)]) return nil;
    return [self customHost:profile[@"host"] port:profile[@"port"] socks:socks.boolValue];
}

+ (instancetype)current {
    id mode = [NSUserDefaults.standardUserDefaults objectForKey:ModeKey];
    // Honor a running local preset on upgrade without overwriting a saved custom endpoint.
    if ([mode isEqual:@1]) return self.defaultProxy;
    if ([mode isEqual:@(FPProxyCustom)]) return self.savedCustom ?: self.system;
    return self.system;
}

- (void)save {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    // Preserve the last custom endpoint when temporarily switching away.
    if (_mode == FPProxyCustom) {
        [defaults setObject:@{@"host":_host, @"port":@(_port).stringValue, @"socks":@(_socks)}
                     forKey:CustomKey];
    }
    [defaults setInteger:_mode forKey:ModeKey];
}

- (BOOL)applyToStore:(WKWebsiteDataStore *)store {
    if (!store) return NO;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 140000
    if (@available(macOS 14.0, *)) {
        if (_mode == FPProxySystem) {
            store.proxyConfigurations = nil;
            return YES;
        }
        if (_mode != FPProxyCustom ||
            !ValidatedHost(_host) || _port < 1 || _port > 65535) return NO;
        nw_endpoint_t endpoint = nw_endpoint_create_host(_host.UTF8String, @(_port).stringValue.UTF8String);
        if (!endpoint) return NO;
        nw_proxy_config_t proxy = _socks ? nw_proxy_config_create_socksv5(endpoint)
                                         : nw_proxy_config_create_http_connect(endpoint, NULL);
        if (!proxy) return NO;
        nw_proxy_config_set_failover_allowed(proxy, false);
        store.proxyConfigurations = @[proxy];
        return YES;
    }
#endif
    // Older WebKit versions always use the system's network settings.
    return _mode == FPProxySystem;
}
@end
