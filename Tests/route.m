// Run in a macOS 14+ desktop session with a macOS 14+ SDK:
// xcrun clang -fobjc-arc -fblocks -framework AppKit -framework WebKit -framework Foundation -framework Network Sources/Proxy.m Tests/route.m -o route-test
// ./route-test
//
// The mock proxies only inspect CONNECT requests. Neither opens a tunnel,
// forwards data, changes system settings, or needs a running proxy service.
#import "../Sources/Proxy.h"
#import <AppKit/AppKit.h>
#import <Network/Network.h>
#include <arpa/inet.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static BOOL receive(int fd, void *bytes, size_t count) {
    return recv(fd, bytes, count, MSG_WAITALL) == (ssize_t)count;
}

static BOOL requestedTarget(int fd, BOOL socks) {
    struct timeval timeout = { .tv_sec = 2 };
    int enabled = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) ||
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled))) return NO;
    if (!socks) {
        const char expected[] = "CONNECT route.invalid:8443 HTTP/1.";
        char line[sizeof(expected) - 1];
        return receive(fd, line, sizeof(line)) && !strncasecmp(line, expected, sizeof(line));
    }

    // SOCKS5: accept only unauthenticated clients, then check the domain and port.
    uint8_t greeting[2], methods[255], request[5];
    const uint8_t noAuth[] = { 5, 0 };
    if (!receive(fd, greeting, 2) || greeting[0] != 5 || !greeting[1] ||
        !receive(fd, methods, greeting[1]) || !memchr(methods, 0, greeting[1]) ||
        send(fd, noAuth, sizeof(noAuth), 0) != 2) return NO;

    char host[sizeof("route.invalid") - 1];
    uint16_t port;
    return receive(fd, request, sizeof(request)) &&
           request[0] == 5 && request[1] == 1 && request[2] == 0 &&
           request[3] == 3 && request[4] == sizeof(host) &&
           receive(fd, host, sizeof(host)) && !strncasecmp(host, "route.invalid", sizeof(host)) &&
           receive(fd, &port, sizeof(port)) && ntohs(port) == 8443;
}

static BOOL probe(BOOL socks) API_AVAILABLE(macos(14.0)) {
    struct sockaddr_in addr = { .sin_len = sizeof(addr), .sin_family = AF_INET,
                                .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    socklen_t length = sizeof(addr);
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0 || bind(listener, (struct sockaddr *)&addr, length) ||
        listen(listener, 4) || getsockname(listener, (struct sockaddr *)&addr, &length)) {
        perror("Loopback listener");
        if (listener >= 0) close(listener);
        return NO;
    }

    NSString *port = @(ntohs(addr.sin_port)).stringValue;
    FPProxy *proxy = [FPProxy customHost:@"127.0.0.1" port:port socks:socks];
    WKWebsiteDataStore *store = WKWebsiteDataStore.nonPersistentDataStore;
    if (![proxy applyToStore:store] || store.proxyConfigurations.count != 1 ||
        nw_proxy_config_get_failover_allowed(store.proxyConfigurations.firstObject)) {
        fputs("Proxy configuration missing or failover enabled\n", stderr);
        close(listener);
        return NO;
    }

    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = store;
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 360, 240) configuration:config];
    __block BOOL done = NO, matched = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        struct pollfd pending = { .fd = listener, .events = POLLIN };
        BOOL found = NO;
        while (!found && poll(&pending, 1, 15000) > 0 && (pending.revents & POLLIN)) {
            int client = accept(listener, NULL, NULL);
            if (client < 0) break;
            found = requestedTarget(client, socks);
            close(client);
        }
        close(listener);
        dispatch_async(dispatch_get_main_queue(), ^{ matched = found; done = YES; });
    });

    NSURL *url = [NSURL URLWithString:@"https://route.invalid:8443/"];
    [web loadRequest:[NSURLRequest requestWithURL:url]];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    [web stopLoading];
    // Verify reset without sending a request through the user's system proxy.
    BOOL reset = [[FPProxy system] applyToStore:store] && store.proxyConfigurations.count == 0;
    printf("%s: target %s, reset %s\n", socks ? "SOCKS5" : "HTTP CONNECT",
           matched ? "verified" : "not observed", reset ? "verified" : "failed");
    return matched && reset;
}

int main(void) {
    @autoreleasepool {
        if (@available(macOS 14.0, *)) {
            [NSApplication sharedApplication];
            [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
            [NSApp finishLaunching];
            BOOL http = probe(NO);
            BOOL socks = probe(YES);
            return http && socks ? 0 : 1;
        }
        fputs("Requires macOS 14 or newer\n", stderr);
        return 77;
    }
}
