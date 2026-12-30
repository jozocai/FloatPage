// Run this standalone executable twice, first with --write, then with --read.
#import "../Sources/Favorites.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void checkFailure(NSUInteger row, NSString *name, NSString *url, BOOL nameError) {
    FPWebsiteList *saved = FPFavorites();
    NSMutableArray *draft = [saved mutableCopy];
    [draft replaceObjectAtIndex:0 withObject:@{@"name":@"不应写入", @"url":@"sample.org"}];
    [draft replaceObjectAtIndex:row withObject:@{@"name":name, @"url":url}];
    NSUInteger index = NSNotFound;
    BOOL invalidName = !nameError;
    NSString *message = nil;
    assert(!FPSaveFavorites(draft, &index, &invalidName, &message));
    assert(index == row && invalidName == nameError && message.length);
    assert([FPFavorites() isEqual:saved]);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"app.floatpage.browser"]) return 2;
        if (argc != 2 || (strcmp(argv[1], "--write") && strcmp(argv[1], "--read"))) return 2;
        FPWebsiteList *defaults = FPDefaultFavorites();
        assert(defaults.count == 5);
        if (!strcmp(argv[1], "--write")) {
            assert(FPSaveFavorites(defaults, NULL, NULL, NULL));
            assert([FPFavorites() isEqual:defaults]);
            for (id broken in @[@"text", @[], @[@1, @2, @3, @4, @5]]) {
                [NSUserDefaults.standardUserDefaults setObject:broken forKey:@"StartPageFavorites"];
                assert([FPFavorites() isEqual:defaults]);
            }
            NSMutableArray *draft = [NSMutableArray array];
            for (int i = 0; i < 5; ++i) {
                NSString *url = [NSString stringWithFormat:@"site%d.example.org/news?a=1&b=2#top", i];
                [draft addObject:@{@"name":[NSString stringWithFormat:@"  收藏 %d  ", i], @"url":url}];
            }
            assert(FPSaveFavorites(draft, NULL, NULL, NULL));
        }
        FPWebsiteList *saved = FPFavorites();
        assert(saved.count == 5);
        for (int i = 0; i < 5; ++i) {
            NSDictionary *item = [saved objectAtIndex:i];
            NSString *name = [NSString stringWithFormat:@"收藏 %d", i];
            NSString *url = [NSString stringWithFormat:@"https://site%d.example.org/news?a=1&b=2#top", i];
            assert([[item objectForKey:@"name"] isEqual:name]);
            assert([[item objectForKey:@"url"] isEqual:url]);
        }
        assert(!FPSaveFavorites(@[], NULL, NULL, NULL));
        checkFailure(1, @"  ", @"site.org", YES);
        checkFailure(2, @"多\n行", @"site.org", YES);
        checkFailure(3, [@"x" stringByPaddingToLength:65 withString:@"x" startingAtIndex:0], @"site.org", YES);
        for (NSString *url in @[@"", @"随便搜索", @"test", @"https://", @"http:///foo",
              @"https://bad domain.org", @"https://user:pass@example.org/", @"ftp://host.com",
              @"example.org:0", @"example.org:65536", @"https://example.org:", @"file:///tmp/demo",
              @"javascript:alert(1)", @"data:text/html,test", @"https://example.org/\nother"]) {
            checkFailure(4, @"标题", url, NO);
        }
        if (!strcmp(argv[1], "--read")) {
            NSMutableArray *draft = [saved mutableCopy];
            [draft replaceObjectAtIndex:1 withObject:@{@"name":@"👩🏽‍💻本地", @"url":@" localhost:8080/docs "}];
            assert(FPSaveFavorites(draft, NULL, NULL, NULL));
            assert([[[FPFavorites() objectAtIndex:1] objectForKey:@"name"] isEqual:@"👩🏽‍💻本地"]);
            assert([[[FPFavorites() objectAtIndex:1] objectForKey:@"url"] isEqual:@"http://localhost:8080/docs"]);
            assert(FPSaveFavorites(defaults, NULL, NULL, NULL));
            assert([FPFavorites() isEqual:defaults]);
        }
        [NSUserDefaults.standardUserDefaults synchronize];
        printf("Favorites %s passed\n", argv[1]);
        return 0;
    }
}
