#pragma once
#import <AppKit/AppKit.h>

// All lookups, edits and notifications are synchronous on the main thread.
extern NSString *const FPShortcutsDidChange;
NSArray<NSString *> *FPShortcutIDs(void);
NSString *FPShortcutTitle(NSString *identifier);
NSString *FPShortcutGroupName(NSString *identifier);
NSString *FPKeyLabel(NSString *identifier);
NSString *FPKeyHint(NSString *title, NSString *identifier);
NSString *FPRecordShortcut(NSString *identifier, NSEvent *event);
void FPClearShortcut(NSString *identifier);
void FPResetShortcuts(void);
NSString *FPShortcutForEvent(NSEvent *event);
void FPApplyShortcut(NSMenuItem *item, NSString *identifier);
