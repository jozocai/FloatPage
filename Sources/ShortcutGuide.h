#pragma once
#import <AppKit/AppKit.h>

void FPShowShortcutGuide(NSWindow *owner);
BOOL FPIsShortcutGuide(NSWindow *window);
void FPReportBorderlessKey(BOOL switched);
// Call before normal shortcut dispatch. YES means the recorder consumed the key.
BOOL FPHandleShortcutRecording(NSEvent *event);
