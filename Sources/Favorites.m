#import "Favorites.h"
#import "Address.h"

static NSString *const FavoritesKey = @"StartPageFavorites";

FPWebsiteList *FPDefaultFavorites(void) {
    return @[
        @{@"name": @"Google",   @"url": @"https://www.google.com/"},
        @{@"name": @"哔哩哔哩", @"url": @"https://www.bilibili.com/"},
        @{@"name": @"知乎",     @"url": @"https://www.zhihu.com/"},
        @{@"name": @"小红书",   @"url": @"https://www.xiaohongshu.com/explore"},
        @{@"name": @"大众点评", @"url": @"https://www.dianping.com/"}
    ];
}

static FPWebsiteList *Normalize(FPWebsiteList *sites, NSUInteger *index, BOOL *invalidName, NSString **error) {
    if (![sites isKindOfClass:NSArray.class] || sites.count != FPDefaultFavorites().count) {
        if (index) *index = 0;
        if (invalidName) *invalidName = YES;
        if (error) *error = @"请填写五个常用网站。";
        return nil;
    }
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:sites.count];
    for (NSUInteger i = 0; i < sites.count; i++) {
        NSDictionary *site = [sites objectAtIndex:i];
        if (![site isKindOfClass:NSDictionary.class]) site = nil;
        NSString *name = [site objectForKey:@"name"];
        NSString *raw = [site objectForKey:@"url"];
        if (![name isKindOfClass:NSString.class]) name = nil;
        name = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        // Preserve joiners in emoji while keeping the label on a single line.
        BOOL badName = !name.length || name.length > 64 || [name containsString:@"\t"] ||
            [name rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound;
        NSURL *url = [raw isKindOfClass:NSString.class] ? FPWebsiteAddress(raw) : nil;
        if (badName || !url) {
            if (index) *index = i;
            if (invalidName) *invalidName = badName;
            if (error) *error = badName ? @"请输入简短的单行网站名称（最多 64 个字符）。"
                                        : @"请输入有效域名或 HTTP、HTTPS 网址，请勿包含账号和密码。";
            return nil;
        }
        [result addObject:@{@"name": name, @"url": url.absoluteString}];
    }
    return [result copy];
}

FPWebsiteList *FPFavorites(void) {
    id saved = [NSUserDefaults.standardUserDefaults objectForKey:FavoritesKey];
    return Normalize(saved, NULL, NULL, NULL) ?: FPDefaultFavorites();
}

BOOL FPSaveFavorites(FPWebsiteList *sites, NSUInteger *invalidIndex, BOOL *invalidName, NSString **error) {
    FPWebsiteList *normalized = Normalize(sites, invalidIndex, invalidName, error);
    if (!normalized) return NO;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([normalized isEqual:FPDefaultFavorites()]) [defaults removeObjectForKey:FavoritesKey];
    else [defaults setObject:normalized forKey:FavoritesKey];
    return YES;
}
