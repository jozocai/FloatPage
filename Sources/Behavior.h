// Display policy shared by the AppKit controller and the portable tests.
#pragma once
#include <stdbool.h>
#include <math.h>

enum {
    FPMinOpacity = 20, FPMinWidth = 360, FPMinHeight = 354,
    FPDesktopWidth = 474, FPPhoneWidth = 390, FPDefaultHeight = 630,
    FPTabHeight = 34, FPNavigationHeight = 42, FPControlsHeight = 44,
    FPHandleWidth = 60, FPHandleHeight = 16, FPHandleTop = 5
};

// All vertical coordinates start at the top of the content view.
typedef struct {
    double browserTop, browserHeight, handleX;
} FPContentLayout;

static inline FPContentLayout FPLayoutForSize(double width, double height, bool borderless) {
    double top = borderless ? 0 : FPTabHeight;
    return (FPContentLayout){top, fmax(0, height - top), floor((width - FPHandleWidth) / 2)};
}

typedef struct {
    bool hidden;
    double alpha;
} FPPresentation;

static inline double FPClamp(double value, double low, double high) {
    return fmin(high, fmax(low, value));
}

static inline int FPOpacity(double percent) {
    return isfinite(percent) ? (int)round(FPClamp(percent, FPMinOpacity, 100)) : 100;
}

// Maintain the chosen opacity independently from the temporary invisible state.
// Don't interrupt a drag that started inside the window, or reveal one during
// a drag that started in another app.
static inline FPPresentation FPPresent(int opacity, bool stealth, bool inside,
                                       bool tracking, bool wasHidden) {
    bool hide = stealth && (tracking ? wasHidden : !inside);
    return (FPPresentation){hide, hide ? 0 : FPOpacity(opacity) / 100.0};
}

// The tab on the right takes a closed tab's place, except at the end.
// Closing a background tab keeps the same foreground page.
static inline long FPSelectionAfterClosing(long count, long selected, long removed) {
    if (count <= 1) return -1;
    if (removed < selected || selected == count - 1) return selected - 1;
    return selected;
}

static inline long FPCycleTab(long count, long selected, long direction) {
    return count > 0 ? (selected + direction + count) % count : -1;
}
