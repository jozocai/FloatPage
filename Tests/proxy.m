// clang -fobjc-arc -framework Foundation -framework WebKit -framework Network \
//     Tests/proxy.m Sources/Proxy.m -o proxy-test
#import "../Sources/Proxy.h"
#import <Network/Network.h>
#include <stdio.h>

static unsigned checks, failures;
#define CHECK(condition) do { \
    ++checks; \
    if (!(condition)) { ++failures; fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); } \
} while (0)

static void validateEndpoints(void) {
    FPProxy *preset = FPProxy.clash;
    CHECK(preset.mode == FPProxyClash && !preset.socks);
    CHECK([preset.host isEqual:@"127.0.0.1"] && preset.port == 7897);
    FPProxy *v6 = [FPProxy customHost:@" [::1] " port:@" 1080\n" socks:YES];
    CHECK(v6.mode == FPProxyCustom && v6.socks && [v6.host isEqual:@"::1"]);
    CHECK([v6.displayName containsString:@"[::1]:1080"]);
    for (NSString *host in @[@"localhost", @"proxy.home.arpa", @"proxy-1.example.",
                             @"192.168.0.1", @"2001:db8:1::2", @"[::ffff:127.0.0.1]"]) {
        CHECK([FPProxy customHost:host port:@"1" socks:NO].port == 1);
        CHECK([FPProxy customHost:host port:@"65535" socks:YES].port == 65535);
    }
    for (NSString *host in @[@"", @" ", @"http://localhost", @"127.0.0.1:7897",
                             @"[::1]:7897", @"[foo]", @"::1::", @"::1\0junk", @"proxy/path",
                             @"name@host", @"user:password@proxy", @"127.0.0.999", @"127.1",
                             @"-host", @"one-.two", @"a..b", @"local host", @"host\nname",
                             [@"a" stringByPaddingToLength:64 withString:@"b" startingAtIndex:0]]) {
        CHECK(![FPProxy customHost:host port:@"7897" socks:NO]);
    }
    for (NSString *port in @[@"", @"0", @"65536", @"-1", @"+1", @"80foo", @"80.1", @"8 0", @"４４３"]) {
        CHECK(![FPProxy customHost:@"localhost" port:port socks:NO]);
    }
}

static void validatePersistence(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSArray *keys = @[@"ProxyMode", @"CustomProxy"];
    NSDictionary *initial = [defaults.dictionaryRepresentation dictionaryWithValuesForKeys:keys];
    @try {
        for (NSString *key in keys) [defaults removeObjectForKey:key];
        CHECK(FPProxy.current.mode == FPProxySystem && !FPProxy.savedCustom);
        [[FPProxy customHost:@"proxy.local" port:@"1080" socks:YES] save];
        FPProxy *loaded = FPProxy.current;
        CHECK(loaded.mode == FPProxyCustom && loaded.socks && loaded.port == 1080);
        CHECK([loaded.host isEqual:@"proxy.local"]);
        [FPProxy.clash save];
        CHECK(FPProxy.current.mode == FPProxyClash && FPProxy.savedCustom.socks);
        [FPProxy.system save];
        CHECK(FPProxy.current.mode == FPProxySystem && FPProxy.savedCustom.port == 1080);
        [defaults setInteger:FPProxyCustom forKey:@"ProxyMode"];
        for (id bad in @[@"not a dictionary", @{}, @{@"host":@7, @"port":@"80", @"socks":@0},
                         @{@"host":@"localhost", @"port":@[], @"socks":@1},
                         @{@"host":@"localhost", @"port":@"80", @"socks":@"yes"},
                         @{@"host":@"localhost", @"port":@"-1", @"socks":@1}]) {
            [defaults setObject:bad forKey:@"CustomProxy"];
            CHECK(!FPProxy.savedCustom && FPProxy.current.mode == FPProxySystem);
        }
        [defaults setObject:@[@"unexpected"] forKey:@"ProxyMode"];
        CHECK(FPProxy.current.mode == FPProxySystem);
    } @finally {
        for (NSString *key in keys) {
            id value = [initial objectForKey:key];
            if (value && value != NSNull.null) [defaults setObject:value forKey:key];
            else [defaults removeObjectForKey:key];
        }
    }
}

// Capture the exact Network.framework configuration without opening sockets.
@interface TestStore : NSObject
@property(nonatomic, copy) NSArray *proxyConfigurations;
@end
@implementation TestStore
@end

static void validateStore(void) {
    TestStore *store = [TestStore new];
    CHECK([FPProxy.system applyToStore:(id)store]);
    for (FPProxy *mode in @[FPProxy.clash, [FPProxy customHost:@"::1" port:@"9050" socks:YES]]) {
        CHECK([mode applyToStore:(id)store] == FPProxy.supported);
        if (FPProxy.supported) {
            CHECK(store.proxyConfigurations.count == 1);
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 140000
            if (@available(macOS 14.0, *)) {
                nw_proxy_config_t proxy = store.proxyConfigurations.firstObject;
                CHECK(proxy && !nw_proxy_config_get_failover_allowed(proxy));
            }
#endif
        }
        CHECK([FPProxy.system applyToStore:(id)store] && !store.proxyConfigurations);
    }
}

int main(void) {
    @autoreleasepool {
        validateEndpoints();
        validatePersistence();
        validateStore();
        printf("Proxy checks: %u passed, %u failed\n", checks - failures, failures);
        return failures ? 1 : 0;
    }
}
