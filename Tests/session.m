// In a macOS desktop session, run from the project root:
// xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit Sources/{Browser,BrowserView,Address,Favorites,Shortcuts}.m Tests/session.m -o session-test
// ./session-test
// No navigation. Two disposable in-memory stores model the old and fresh logins.
#import "../Sources/Browser.h"
#import "../Sources/Behavior.h"
#include <stdio.h>

static FPBrowser *temporaryTab(void) {
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    return [[FPBrowser alloc] initWithMobile:YES configuration:config];
}

static BOOL checkCookie(FPBrowser *tab, NSString *expected, BOOL write) {
    WKWebsiteDataStore *store = tab.view.web.configuration.websiteDataStore;
    // Fail before reading or writing if a regression selected the regular store.
    if (!store || store.persistent || store != tab.store) return NO;
    WKHTTPCookieStore *jar = store.httpCookieStore;
    NSString *name = @"fp_session_probe";
    __block BOOL done = NO, matched = NO;
    void (^readBack)(void) = ^{
        [jar getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
            NSString *value = nil;
            for (NSHTTPCookie *cookie in cookies) {
                if ([cookie.name isEqual:name]) value = cookie.value;
            }
            matched = expected ? [expected isEqual:value] : value == nil;
            done = YES;
        }];
    };
    if (write) {
        NSHTTPCookie *cookie = [NSHTTPCookie cookieWithProperties:@{
            NSHTTPCookieDomain:@"session.invalid", NSHTTPCookiePath:@"/",
            NSHTTPCookieName:name, NSHTTPCookieValue:expected
        }];
        if (!cookie) return NO;
        [jar setCookie:cookie completionHandler:readBack];
    } else {
        readBack();
    }
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!done && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.025]];
    }
    return done && matched;
}

static BOOL checkDevices(FPBrowser *tab) {
    NSString *ua = tab.view.web.customUserAgent;
    if (!tab.mobile || NSWidth(tab.view.bounds) != FPPhoneWidth ||
        ![ua containsString:@"iPhone; CPU iPhone OS 18_5 "] ||
        ![ua containsString:@"Version/18.5 Mobile/"]) return NO;
    [tab switchToMobile:NO];
    if (tab.mobile || tab.view.web.customUserAgent.length) return NO;
    [tab switchToMobile:YES];
    return tab.mobile && [tab.view.web.customUserAgent isEqual:ua] && [tab.tabTitle hasPrefix:@"临时 · "];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        [NSApp finishLaunching];
        FPBrowser *regular = [[FPBrowser alloc] initWithMobile:NO configuration:nil];
        FPBrowser *prior = temporaryTab(), *fresh = temporaryTab();
        BOOL labels = regular.store.persistent && ![regular.tabTitle hasPrefix:@"临时"] &&
                      [fresh.tabTitle hasPrefix:@"临时 · "] && !regular.view.web.customUserAgent.length;
        BOOL isolated = prior.store != fresh.store && checkCookie(prior, @"previous", YES) &&
                        checkCookie(fresh, nil, NO) && checkCookie(fresh, @"new", YES) &&
                        checkCookie(prior, @"previous", NO);
        BOOL devices = checkDevices(fresh) && checkCookie(fresh, @"new", NO);
        [fresh shutdown];
        [prior shutdown];
        [regular shutdown];
        printf("Session labels: %s, cookie isolation: %s, device switching: %s\n",
               labels ? "OK" : "FAIL", isolated ? "OK" : "FAIL", devices ? "OK" : "FAIL");
        return labels && isolated && devices ? 0 : 1;
    }
}
