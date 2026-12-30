#import "Address.h"

BOOL FPIsWebURL(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString;
    return ([scheme isEqual:@"https"] || [scheme isEqual:@"http"]) && url.host.length > 0;
}

static NSURL *ParseAddress(NSString *text, BOOL allowSearch) {
    NSString *s = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length || s.length > 16384) return nil;

    NSString *lower = s.lowercaseString;
    BOOL explicit = [lower hasPrefix:@"https://"] || [lower hasPrefix:@"http://"];
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSRange delim = [lower rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
    NSString *authority = delim.location == NSNotFound ? lower : [lower substringToIndex:delim.location];
    NSString *host = [authority componentsSeparatedByString:@":"].firstObject;
    BOOL loopback = [host isEqual:@"localhost"] || [host isEqual:@"127.0.0.1"] ||
                    [authority isEqual:@"[::1]"] || [authority hasPrefix:@"[::1]:"];
    BOOL hostLike = loopback || [host containsString:@"."] || [authority hasPrefix:@"["];
    BOOL single = [s rangeOfCharacterFromSet:space].location == NSNotFound;
    BOOL hasPort = [authority rangeOfString:@":[0-9]+$" options:NSRegularExpressionSearch].location != NSNotFound;
    BOOL hasScheme = [lower rangeOfString:@"^[a-z][a-z0-9+.\\-]*:" options:NSRegularExpressionSearch].location != NSNotFound;

    // Never send other URL schemes, local paths or credential URLs to search.
    if (!explicit && ((hasScheme && !(hostLike && hasPort)) || [s hasPrefix:@"/"] ||
                      (single && [authority containsString:@"@"]))) return nil;
    if (explicit || (single && hostLike)) {
        if (!allowSearch && ([s containsString:@"\\"] ||
            [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound)) return nil;
        NSString *prefix = loopback ? @"http://" : @"https://";
        NSString *raw = explicit ? s : [prefix stringByAppendingString:s];
        if (!allowSearch) {
            NSString *rest = [raw substringFromIndex:NSMaxRange([raw rangeOfString:@"://"])];
            NSRange end = [rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
            NSString *server = end.location == NSNotFound ? rest : [rest substringToIndex:end.location];
            if (!server.length || [server hasSuffix:@":"] || [server containsString:@"@"] ||
                [server rangeOfCharacterFromSet:space].location != NSNotFound) return nil;
        }
        raw = [raw stringByReplacingOccurrencesOfString:@" " withString:@"%20"];
        NSURLComponents *parts = [NSURLComponents componentsWithString:raw];
        if (parts.user || parts.password || parts.port.integerValue > 65535 ||
            (parts.port && parts.port.integerValue < 1)) return nil;
        NSURL *url = parts.URL;
        return FPIsWebURL(url) ? url : nil;
    }

    if (!allowSearch) return nil;
    // '+' and '&' in a search (e.g. C++) must remain literal.
    NSString *q = [s stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    if (!q.length) return nil;
    return [NSURL URLWithString:[@"https://www.bing.com/search?q=" stringByAppendingString:q]];
}

NSURL *FPAddress(NSString *text) { return ParseAddress(text, YES); }
NSURL *FPWebsiteAddress(NSString *text) { return ParseAddress(text, NO); }
