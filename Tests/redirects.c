#include "../Sources/RedirectGuard.h"
#include <assert.h>
#include <stdio.h>

static const char *const xhs = "www.xiaohongshu.com";
static const char *const red = "www.rednote.com";

static void domains(void) {
    const char *accepted[] = {
        "xiaohongshu.com", "rednote.com.", "M.XiaoHongShu.COM.", "WWW.REDNOTE.COM",
        "a-b.42.rednote.com", "edith.xiaohongshu.com"
    };
    const char *other[] = {
        NULL, "", ".", "..", "example.com", "notrednote.com", "notxiaohongshu.com.",
        "rednote.com.example.com", "xiaohongshu.com.cn", "rednote.com..",
        ".rednote.com", "a..rednote.com", "rednote.com:443", "user@a.rednote.com",
        "https://www.xiaohongshu.com", "www.rednote.com/login", "127.0.0.1"
    };
    for (size_t i = 0; i < sizeof accepted / sizeof *accepted; ++i) assert(FPIsRedSite(accepted[i]));
    for (size_t i = 0; i < sizeof other / sizeof *other; ++i) assert(!FPIsRedSite(other[i]));
}

static void callbacks(void) {
    FPRedirectGuard tab = {0}, secondTab = {0};
    assert(!FPShouldBlockRedirect(&tab, xhs, 0));
    assert(!FPShouldBlockRedirect(&tab, red, 0.1));
    // Policy and server callbacks may report the same destination repeatedly.
    for (int i = 0; i < 50; ++i)
        assert(!FPShouldBlockRedirect(&tab, i % 2 ? red : "REDNOTE.COM.", 0.2));
    assert(!FPShouldBlockRedirect(&tab, "m.xiaohongshu.com", 0.3));
    assert(!FPShouldBlockRedirect(&tab, xhs, 0.3));
    assert(!FPShouldBlockRedirect(&tab, red, 0.4));
    assert(FPShouldBlockRedirect(&tab, xhs, 0.5));
    assert(!FPShouldBlockRedirect(&secondTab, xhs, 0.5));
    assert(!FPShouldBlockRedirect(&tab, NULL, 0.6)); // Local recovery screen.
    assert(FPShouldBlockRedirect(&tab, red, 200));
    FPResetRedirects(&tab);
    assert(!FPShouldBlockRedirect(&tab, red, 201));
}

static void rollingWindow(void) {
    FPRedirectGuard tab = {0};
    assert(!FPShouldBlockRedirect(&tab, red, 0));
    assert(!FPShouldBlockRedirect(&tab, xhs, 1));
    assert(!FPShouldBlockRedirect(&tab, red, 14));
    assert(!FPShouldBlockRedirect(&tab, xhs, 15));
    assert(!FPShouldBlockRedirect(&tab, red, 16.01)); // The first switch expired.
    assert(FPShouldBlockRedirect(&tab, xhs, 17)); // The other switches remain.

    FPResetRedirects(&tab);
    for (int i = 0; i < 5; ++i)
        assert(FPShouldBlockRedirect(&tab, i % 2 ? xhs : red, i * 5) == (i == 4));
    FPResetRedirects(&tab);
    for (int i = 0; i < 100; ++i)
        assert(!FPShouldBlockRedirect(&tab, i % 2 ? xhs : red, i * 5.01));
}

static void interruptedChains(void) {
    FPRedirectGuard tab = {0};
    for (int i = 0; i < 100; ++i) {
        double now = i;
        assert(!FPShouldBlockRedirect(&tab, xhs, now));
        assert(!FPShouldBlockRedirect(&tab, red, now));
        assert(!FPShouldBlockRedirect(&tab, xhs, now));
        assert(!FPShouldBlockRedirect(&tab, red, now));
        if (i % 2) FPResetRedirects(&tab);
        else assert(!FPShouldBlockRedirect(&tab, "login.example.org", now));
    }
}

int main(void) {
    domains();
    callbacks();
    rollingWindow();
    interruptedChains();
    puts("Redirect host matching, duplicate callbacks, rolling window, recovery and resets passed");
    return 0;
}
