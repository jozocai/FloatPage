#include "../Sources/Behavior.h"
#include "../Sources/ShortcutKeys.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void check(FPPresentation result, bool hidden, double visible) {
    assert(result.hidden == hidden);
    assert(fabs(result.alpha - (hidden ? 0 : visible)) < 1e-10);
}

int main(void) {
    for (unsigned code = 0; code < 128; ++code) {
        for (unsigned ch = 'A'; ch <= 'Z'; ++ch) {
            assert(FPKeyCharacter(ch, code, true) == ch + 32);
            assert(FPKeyCharacter(ch + 32, code, false) == ch + 32);
        }
        assert(FPKeyCharacter(0, code, false) == FPKeyCharacter(0x6587, code, false));
    }
    assert(FPKeyCharacter(0, 0x26, false) == 'j');
    assert(FPKeyCharacter(0, 0x0b, false) == 'b');
    assert(FPKeyCharacter(0x6587, 0x04, false) == 'h');
    assert(FPKeyCharacter('?', 44, true) == '/');
    assert(FPKeyCharacter('{', 33, true) == '[');
    assert(FPKeyCharacter('}', 30, true) == ']');
    assert(FPKeyCharacter(0, 48, true) == 9);
    assert(FPKeyCharacter(0, 123, false) == FPLeftArrow);
    assert(FPValidShortcutKey(FPLeftArrow) && FPValidShortcutKey('j'));
    assert(!FPValidShortcutKey(0) && !FPValidShortcutKey(' ') && !FPValidShortcutKey(27));
    puts("Keyboard layouts, modifiers and input-method fallback passed");
    assert(FPOpacity(-10) == FPMinOpacity);
    assert(FPOpacity(19.5) == FPMinOpacity);
    assert(FPOpacity(52.9) == 53);
    assert(FPOpacity(103) == 100);
    assert(FPOpacity(NAN) == 100);

    // Hover in/out, adjust while hidden, restore with current opacity.
    check(FPPresent(68, false, false, false, false), false, 0.68);
    check(FPPresent(68, true, true, false, false), false, 0.68);
    check(FPPresent(68, true, false, false, false), true, 0);
    check(FPPresent(41, true, false, false, true), true, 0);
    check(FPPresent(41, true, true, false, true), false, 0.41);
    check(FPPresent(41, true, false, true, false), false, 0.41);
    check(FPPresent(41, true, true, true, true), true, 0);
    check(FPPresent(41, false, false, true, true), false, 0.41);

    for (int percent = FPMinOpacity; percent <= 100; percent++) {
        for (unsigned flags = 0; flags < 16; flags++) {
            bool stealth = flags & 1, inside = flags & 2;
            bool tracking = flags & 4, hidden = flags & 8;
            FPPresentation state = FPPresent(percent, stealth, inside, tracking, hidden);
            if (!stealth) assert(!state.hidden);
            if (stealth && tracking) assert(state.hidden == hidden);
            if (stealth && !tracking) assert(state.hidden != inside);
            check(state, state.hidden, percent / 100.0);
        }
    }
    unsigned closeCases = 0;
    assert(FPCycleTab(0, 0, 1) == -1);
    for (long count = 1; count <= 80; count++) {
        for (long selected = 0; selected < count; selected++) {
            long right = FPCycleTab(count, selected, 1);
            assert(right == (selected + 1 == count ? 0 : selected + 1));
            assert(FPCycleTab(count, right, -1) == selected);
            for (long removed = 0; removed < count; removed++) {
                ++closeCases;
                long next = FPSelectionAfterClosing(count, selected, removed);
                if (count == 1) {
                    assert(next == -1);
                    continue;
                }
                assert(next >= 0 && next < count - 1);
                // Map the chosen slot back to its original page identity.
                long original = next >= removed ? next + 1 : next;
                if (selected != removed) assert(original == selected);
                else if (selected + 1 < count) assert(original == selected + 1);
                else assert(original == selected - 1);
            }
        }
    }
    printf("Tab cycling and %u close cases passed\n", closeCases);
    // Exercise normal, half-screen, phone and borderless content geometry.
    unsigned layouts = 0;
    for (int width = FPMinWidth; width <= 1920; width++) {
        for (int height = FPMinHeight; height <= 1200; height += 13) {
            FPContentLayout normal = FPLayoutForSize(width, height, false);
            FPContentLayout bare = FPLayoutForSize(width, height, true);
            assert(normal.browserTop == FPTabHeight);
            assert(normal.browserHeight + FPTabHeight == height);
            assert(bare.browserTop == 0 && bare.browserHeight == height);
            assert(bare.handleX > 0 && bare.handleX + FPHandleWidth < width);
            assert(fabs(bare.handleX + FPHandleWidth * 0.5 - width * 0.5) <= 0.5);
            assert(FPHandleTop >= 5 && FPHandleTop + FPHandleHeight < height);
            layouts += 2;
        }
    }
    printf("Content geometry: %u layouts passed\n", layouts);
    assert(FPPhoneWidth >= FPMinWidth && FPPhoneWidth < FPDesktopWidth);
    assert(FPMinHeight - FPTabHeight - FPNavigationHeight - FPControlsHeight >= 230);
    puts("Window behavior passed (1296 state combinations plus edge cases)");
    return 0;
}
