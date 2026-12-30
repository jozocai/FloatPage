// Keyboard layout characters take priority. IMEs can return no character,
// a control character or a non-Latin character even with Command held.
#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <string.h>

enum { FPUpArrow = 0xf700, FPDownArrow, FPLeftArrow, FPRightArrow };
static inline unsigned FPKeyCharacter(unsigned ch, unsigned code, bool shifted) {
    if (ch == 9 || ch == 25 || (code == 48 && (!ch || ch > 127))) return 9;
    if (ch >= FPUpArrow && ch <= FPRightArrow) return ch;
    if (ch >= 'A' && ch <= 'Z') return ch - 'A' + 'a';
    if (ch >= 32 && ch < 127) {
        if (shifted) {
            const char *shift = "~!@#$%^&*()_+{}|:\"<>?";
            const char *p = strchr(shift, (int)ch);
            if (p) return "`1234567890-=[]\\;',./"[p - shift];
        }
        return ch;
    }
    // macOS virtual key codes for ANSI positions and the four arrow keys.
    static const char ansi[] = "asdfhgzxcv\0bqwer" "yt123465=97-80]o" "u[ip\0lj'k;\\,/nm." "\0\0`";
    if (code < sizeof ansi - 1) return ansi[code];
    switch (code) {
        case 123: return FPLeftArrow;
        case 124: return FPRightArrow;
        case 125: return FPDownArrow;
        case 126: return FPUpArrow;
        default: return 0;
    }
}

static inline bool FPValidShortcutKey(unsigned ch) {
    return (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') ||
           (ch && ch < 128 && strchr("`-=[]\\;',./", (int)ch)) ||
           ch == 9 || (ch >= FPUpArrow && ch <= FPRightArrow);
}
