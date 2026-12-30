#pragma once
#include <math.h>
#include <stdbool.h>
#include <string.h>

// Each tab owns one zero-initialized guard. Only top-level navigations belong
// here. Call FPResetRedirects for a fresh, user-initiated navigation.
enum { FPRedirectLimit = 4, FPRedirectSeconds = 15 };
typedef struct {
    unsigned lastSite, count;
    double switches[FPRedirectLimit];
} FPRedirectGuard;

static inline void FPResetRedirects(FPRedirectGuard *guard) {
    if (guard) *guard = (FPRedirectGuard){0};
}

// Compare the last two DNS labels, not an arbitrary substring or URL.
static inline unsigned FPRedSiteID(const char *host) {
    if (!host || !*host) return 0;
    size_t length = strlen(host);
    if (host[length - 1] == '.') --length;
    if (!length || length > 253) return 0;

    char lower[254];
    size_t domain = 0, label = 0;
    for (size_t i = 0; i < length; ++i) {
        unsigned char c = (unsigned char)host[i];
        if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
        if (c == '.') {
            if (i == label || i - label > 63 || host[i - 1] == '-') return 0;
            domain = label;
            label = i + 1;
        } else if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
                     (c == '-' && i != label))) {
            return 0;
        }
        lower[i] = (char)c;
    }
    lower[length] = '\0';
    if (!strcmp(lower + domain, "xiaohongshu.com")) return 1;
    if (!strcmp(lower + domain, "rednote.com")) return 2;
    return 0;
}

static inline bool FPIsRedSite(const char *host) {
    return FPRedSiteID(host) != 0;
}

static inline bool FPShouldBlockRedirect(FPRedirectGuard *guard, const char *host, double now) {
    if (!guard) return false;
    unsigned site = FPRedSiteID(host);
    // Once tripped, let recovery pages through without rearming the loop.
    if (guard->count >= FPRedirectLimit) return site != 0;
    if (!site || !isfinite(now)) {
        FPResetRedirects(guard);
        return false;
    }
    if (guard->count && now < guard->switches[guard->count - 1]) FPResetRedirects(guard);
    if (guard->lastSite && site != guard->lastSite) {
        // Rolling window: retain recent switches across the oldest one's expiry.
        unsigned keep = 0;
        for (unsigned i = 0; i < guard->count; ++i) {
            if (now - guard->switches[i] <= FPRedirectSeconds)
                guard->switches[keep++] = guard->switches[i];
        }
        guard->switches[keep] = now;
        guard->count = keep + 1;
    }
    guard->lastSite = site;
    return guard->count == FPRedirectLimit;
}
