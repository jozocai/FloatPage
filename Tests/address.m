// clang -fobjc-arc -framework Foundation Tests/address.m Sources/Address.m -o address-test
#import "../Sources/Address.h"
#include <stdio.h>

static unsigned checks, failures;

static void expect(BOOL ok, NSString *input, NSString *expected, NSString *actual) {
    ++checks;
    if (ok) return;
    ++failures;
    fprintf(stderr, "FAIL: %.100s → %s (expected %s)\n",
            input.UTF8String, actual ? actual.UTF8String : "nil", expected.UTF8String);
}

static void address(NSString *input, NSString *expected) {
    NSURL *url = FPAddress(input);
    // Some Foundation implementations serialize the empty root path as "/".
    BOOL same = [url.absoluteString isEqual:expected] ||
        ([url.path isEqual:@"/"] && [url.absoluteString isEqual:[expected stringByAppendingString:@"/"]]);
    expect(FPIsWebURL(url) && same, input, expected, url.absoluteString);
}

static void search(NSString *input, NSString *query) {
    NSString *prefix = @"https://www.bing.com/search?q=";
    NSString *result = FPAddress(input).absoluteString;
    NSString *encoded = [result hasPrefix:prefix] ? [result substringFromIndex:prefix.length] : nil;
    NSCharacterSet *reserved = [NSCharacterSet characterSetWithCharactersInString:@" +&#=?"];
    expect([encoded.stringByRemovingPercentEncoding isEqual:query] &&
           [encoded rangeOfCharacterFromSet:reserved].location == NSNotFound,
           input, [@"Bing search for " stringByAppendingString:query], result);
}

int main(void) {
    @autoreleasepool {
        address(@"  example.com\n", @"https://example.com");
        address(@"example.com:8443/a?x=1&y=2#top", @"https://example.com:8443/a?x=1&y=2#top");
        address(@"http://example.com/a b", @"http://example.com/a%20b");
        address(@"https://example.com/a%20b", @"https://example.com/a%20b");
        address(@"localhost:3000/path", @"http://localhost:3000/path");
        address(@"127.0.0.1/?x=1", @"http://127.0.0.1/?x=1");
#ifdef GNUSTEP
        // GNUstep 1.31 NSURLComponents fails to create both URLs even from literal strings.
        puts("Skipped 2 macOS checks (GNUstep cannot round-trip IPv6 or a query without a path)");
#else
        address(@"127.0.0.1?x=1", @"http://127.0.0.1?x=1");
        address(@"[::1]:8080/", @"http://[::1]:8080/");
#endif
        address(@"https://localhost:8888/", @"https://localhost:8888/");
        address(@"192.168.1.2:65535", @"https://192.168.1.2:65535");

        search(@"  浮页  浏览器\n", @"浮页  浏览器");
        search(@"C++ & Swift #1? a=b 50%", @"C++ & Swift #1? a=b 50%");
        search(@"version 2.3", @"version 2.3");
        search(@"hello", @"hello");

        for (NSString *input in @[@"", @" \t\n", @"https://", @"http:///path",
                                  @"example.com:0", @"example.com:65536",
                                  @"https://name:password@example.com/", @"name@example.com",
                                  @"/Users/guest/Documents/private.txt", @"file:///Users/guest",
                                  @"ftp://example.com", @"mailto:test@example.com",
                                  @"JaVaScRiPt:alert(1)", @"data:text/html,hello",
                                  [@"x" stringByPaddingToLength:16385 withString:@"x" startingAtIndex:0]]) {
            NSURL *url = FPAddress(input);
            expect(url == nil, input, @"rejection", url.absoluteString);
        }
        for (NSString *input in @[@"file:///tmp/test", @"about:blank", @"https:/path", @"relative"]) {
            expect(!FPIsWebURL([NSURL URLWithString:input]), input, @"non-web URL", @"web URL");
        }
        printf("Address checks: %u passed, %u failed\n", checks - failures, failures);
        return failures ? 1 : 0;
    }
}
