#pragma once
#import <AppKit/AppKit.h>

void FPShowShortcutGuide(NSWindow *owner);
BOOL FPIsShortcutGuide(NSWindow *window);
// Call before normal shortcut dispatch. YES means the recorder consumed the key.
BOOL FPHandleShortcutRecording(NSEvent *event);
