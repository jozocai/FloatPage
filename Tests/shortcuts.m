// Run from the project root in a macOS desktop session. The test opens one foreground window.
// xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit -framework Network Sources/{Address,Browser,BrowserView,Favorites,FavoritesPanel,FloatingWindow,Proxy,ProxyPanel,ShortcutGuide,Shortcuts,TabBar,WindowContent}.m Tests/shortcuts.m -o shortcuts-test && ./shortcuts-test
#import <AppKit/AppKit.h>
#include <stdio.h>
#define main FPAppMain
#import "../Sources/main.m"
#undef main

// Use the real launch sequence, menus and event dispatcher. Load a local page
// and capture the More menu before AppKit starts its blocking tracking loop.
@interface FPShortcutTest : FPApplication
@property(nonatomic, strong) NSMenu *moreMenu;
@end

@implementation FPShortcutTest
- (void)popup:(NSMenu *)menu button:(NSButton *)sender {
    self.moreMenu = menu;
}

- (void)newTab:(id)sender {
    [self.window setFrameAutosaveName:@""];
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    FPBrowser *tab = [self addTabWithConfiguration:configuration mobile:NO];
    [tab.view.web loadHTMLString:@"<!doctype html><title>Shortcut test</title><body contenteditable>Local test</body>"
                         baseURL:nil];
}
@end

static unsigned checks, failures;
static void check(BOOL success, const char *what) {
    ++checks;
    if (!success) {
        ++failures;
        fprintf(stderr, "FAILED: %s\n", what);
    }
}

enum { ANSI_B = 0x0B, ANSI_J = 0x26, ANSI_H = 0x04, ANSI_K = 0x28 };

static void sendKey(NSWindow *window, unsigned short code, NSString *key, BOOL shift,
                    BOOL repeat, NSEventType type) {
    NSEventModifierFlags flags = NSEventModifierFlagCommand | (shift ? NSEventModifierFlagShift : 0);
    NSString *letter = shift ? key.uppercaseString : key.lowercaseString;
    NSEvent *event = [NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
                                   timestamp:NSProcessInfo.processInfo.systemUptime
                                windowNumber:window.windowNumber context:nil
                                  characters:letter charactersIgnoringModifiers:letter
                                   isARepeat:repeat keyCode:code];
    [NSApp sendEvent:event];
}

static NSEventModifierFlags menuModifiers(SEL action, NSString *key) {
    for (NSMenuItem *section in NSApp.mainMenu.itemArray) {
        for (NSMenuItem *item in section.submenu.itemArray) {
            if (item.action != action || ![item.keyEquivalent.lowercaseString isEqual:key]) continue;
            // AppKit can encode Shift in the character itself or in the modifier mask.
            NSEventModifierFlags mask = item.keyEquivalentModifierMask;
            if ([item.keyEquivalent isEqual:key.uppercaseString]) mask |= NSEventModifierFlagShift;
            return mask;
        }
    }
    return 0;
}

static BOOL barsMatch(FPApplication *app, BOOL hidden) {
    BOOL titled = (app.window.styleMask & NSWindowStyleMaskTitled) != 0;
    return app.tabs.count == 1 && app.window.barsHidden == hidden && titled != hidden &&
           app.content.tabBar.hidden == hidden && app.browser.view.barsHidden == hidden &&
           app.browser.view.address.hidden == hidden && app.browser.view.borderlessButton.hidden == hidden;
}

static void checkCycle(FPApplication *app, BOOL address) {
    FPBrowserView *view = app.browser.view;
    if (address) [app.browser focusAddress:nil];
    else [app.window makeFirstResponder:view.web];
    NSResponder *responder = app.window.firstResponder;
    if (address) {
        check(view.address.currentEditor && responder == view.address.currentEditor, "address editor has focus");
    } else {
        check(responder == view.web || ([responder isKindOfClass:NSView.class] &&
              [(NSView *)responder isDescendantOf:view.web]), "WebKit has focus");
    }
    check(barsMatch(app, NO), "one titled tab before the shortcut");
    for (int press = 0; press < 2; ++press) {
        check(NSApp.active && NSApp.keyWindow == app.window, "the test window remains frontmost");
        sendKey(app.window, ANSI_J, @"j", NO, NO, NSEventTypeKeyDown);
        sendKey(app.window, ANSI_J, @"j", NO, NO, NSEventTypeKeyUp);
        check(barsMatch(app, press == 1) && !app.window.stealth,
              "Command-J leaves the window style and stealth unchanged");
        for (int shift = 0; shift <= 1; ++shift) {
            sendKey(app.window, ANSI_B, @"b", shift, NO, NSEventTypeKeyDown);
            check(barsMatch(app, press == 1) && !app.window.stealth,
                  "neither Command-B nor Shift-Command-B toggles the frame");
            sendKey(app.window, ANSI_B, @"b", shift, NO, NSEventTypeKeyUp);
            check(barsMatch(app, press == 1), "releasing B does not toggle the frame");
        }
        BOOL hidden = press == 0;
        sendKey(app.window, ANSI_J, @"j", YES, NO, NSEventTypeKeyDown);
        check(barsMatch(app, hidden) && !app.window.stealth,
              hidden ? "borderless shortcut hides the frame" : "borderless shortcut restores the frame");
        sendKey(app.window, ANSI_J, @"j", YES, YES, NSEventTypeKeyDown);
        check(barsMatch(app, hidden), "holding the borderless shortcut does not toggle again");
        sendKey(app.window, ANSI_J, @"j", YES, NO, NSEventTypeKeyUp);
        check(barsMatch(app, hidden), "key release preserves the window style");
    }
}

static NSButton *shortcutButton(NSView *view, NSString *identifier) {
    if ([view isKindOfClass:NSButton.class] && [view.identifier isEqual:identifier]) return (NSButton *)view;
    for (NSView *child in view.subviews) {
        NSButton *b = shortcutButton(child, identifier);
        if (b) return b;
    }
    return nil;
}

static void recordSpecial(NSWindow *guide, unsigned short code) {
    NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:guide.windowNumber context:nil
        characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:code];
    [NSApp sendEvent:e];
}

static void checkCustomBindings(FPApplication *app, NSWindow *guide) {
    NSButton *button = shortcutButton(guide.contentView, @"borderless");
    check(button && [button.title isEqual:@"⇧⌘J"], "editable command starts with the default binding");
    [button performClick:nil];
    check(guide.keyWindow, "recorder takes focus");
    sendKey(guide, ANSI_H, @"h", YES, NO, NSEventTypeKeyDown);
    check(!app.window.stealth && [FPKeyLabel(@"borderless") isEqual:@"⇧⌘J"],
          "a conflict neither executes the command nor changes the mapping");
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyDown);
    check(barsMatch(app, NO) && [button.title isEqual:@"⇧⌘K"] &&
          [app.browser.view.borderlessButton.toolTip containsString:@"⇧⌘K"] &&
          menuModifiers(@selector(toggleBars:), @"k") != 0 && menuModifiers(@selector(toggleBars:), @"j") == 0,
          "recording updates the panel, tooltip and menu without executing");
    sendKey(guide, ANSI_J, @"j", YES, NO, NSEventTypeKeyDown);
    check(barsMatch(app, NO), "the old key was released");
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyDown);
    check(barsMatch(app, YES), "new binding hides the frame while the guide has focus");
    sendKey(guide, ANSI_K, @"k", YES, YES, NSEventTypeKeyDown);
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, YES), "holding the custom shortcut does not toggle twice");
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyDown);
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, NO), "new binding restores controls");
    [button performClick:nil];
    recordSpecial(guide, 53);
    check([FPKeyLabel(@"borderless") isEqual:@"⇧⌘K"], "Escape cancels recording");
    [button performClick:nil];
    recordSpecial(guide, 51);
    check(!FPKeyLabel(@"borderless").length && menuModifiers(@selector(toggleBars:), @"k") == 0 &&
          ![app.browser.view.borderlessButton.toolTip containsString:@"⌘"], "Delete clears the binding");
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyDown);
    sendKey(guide, ANSI_K, @"k", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, NO), "cleared binding no longer toggles the frame");
    FPResetShortcuts();
    check([button.title isEqual:@"⇧⌘J"] && [app.browser.view.borderlessButton.toolTip containsString:@"⇧⌘J"],
          "reset restores all visible hints");
}

static BOOL containsProxyEntry(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.action == @selector(toggleProxy:) || item.action == @selector(editProxy:) ||
            [item.title localizedCaseInsensitiveContainsString:@"Proxy"] ||
            [item.title containsString:@"代理"] || [item.title containsString:@"地址与端口"] ||
            [item.title containsString:@"SOCKS5"] || [item.title containsString:@"HTTP CONNECT"] ||
            containsProxyEntry(item.submenu)) return YES;
    }
    return NO;
}

static void checkProxyControls(FPShortcutTest *app) {
    NSButton *button = app.browser.view.proxyButton;
    [app.browser.view.moreButton performClick:nil];
    check(app.moreMenu.numberOfItems && !containsProxyEntry(app.moreMenu), "no proxy in More");
    check(app.status.menu.numberOfItems && !containsProxyEntry(app.status.menu), "no proxy in the status menu");
    NSMenu *window = [NSApp.mainMenu itemWithTitle:@"窗口"].submenu;
    check(window.numberOfItems && !containsProxyEntry(window) && !app.shortcutItems[@"proxy"],
          "no proxy in the Window menu or menu shortcut table");
    check(button.action == @selector(toggleProxy:) && button.target == app && button.enabled == FPProxy.supported,
          "the toolbar toggles Proxy on supported systems");
    if (!FPProxy.supported) {
        check(!button.menu.numberOfItems && [button.toolTip containsString:@"macOS 14"],
              "older systems show the OS requirement without offering an unusable editor");
        return;
    }
    NSMenuItem *edit = [button.menu itemWithTitle:@"编辑地址与端口…"];
    check(button.menu.numberOfItems == 1 && edit.action == @selector(editProxy:) &&
          edit.target == app && [app validateMenuItem:edit],
          "right-click exposes only the port and address editor");
    NSEvent *key = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagCommand | NSEventModifierFlagShift
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:app.window.windowNumber
        context:nil characters:@"K" charactersIgnoringModifiers:@"K" isARepeat:NO keyCode:ANSI_K];
    check(!FPRecordShortcut(@"proxy", key) && [button.toolTip containsString:@"⇧⌘K"],
          "a custom Proxy shortcut reaches the toolbar");
    check(menuModifiers(@selector(toggleProxy:), @"k") == 0, "recording never creates a menu item");
    [button performClick:nil];
    check(app.proxy.mode != FPProxySystem && app.proxy.socks && app.proxy.port == 19050,
          "a click restores the custom proxy");
    [button performClick:nil];
    check(app.proxy.mode == FPProxySystem && [button.toolTip containsString:@"19050"],
          "a second click restores system routing and retains the saved port");
    for (int hidden = 0; hidden <= 1; ++hidden) {
        if (hidden) [app toggleBars:nil];
        for (int press = 0; press < 2; ++press) {
            sendKey(app.window, ANSI_K, @"k", YES, NO, NSEventTypeKeyDown);
            sendKey(app.window, ANSI_K, @"k", YES, YES, NSEventTypeKeyDown);
            sendKey(app.window, ANSI_K, @"k", YES, NO, NSEventTypeKeyUp);
            check(barsMatch(app, hidden) && button.hidden == hidden,
                  "the Proxy shortcut preserves toolbar visibility");
            check(press ? app.proxy.mode == FPProxySystem : app.proxy.socks && app.proxy.port == 19050,
                  "the shortcut toggles Proxy once, even in borderless mode");
        }
    }
    [app toggleBars:nil];
    FPResetShortcuts();
}

static void checkShortcuts(FPShortcutTest *app) {
    check([NSApp isKindOfClass:FPShortcutApplication.class], "production event dispatcher is installed");
    NSEventModifierFlags modifiers = NSEventModifierFlagShift | NSEventModifierFlagCommand;
    check(menuModifiers(@selector(toggleBars:), @"j") == modifiers, "borderless menu uses Shift-Command-J");
    check(menuModifiers(@selector(toggleBars:), @"b") == 0, "no B binding for the borderless menu");
    check(menuModifiers(@selector(toggleStealth:), @"h") == modifiers, "stealth menu uses Shift-Command-H");
    NSEvent *unbound = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:modifiers timestamp:NSProcessInfo.processInfo.systemUptime
        windowNumber:app.window.windowNumber context:nil characters:@"B" charactersIgnoringModifiers:@"B"
        isARepeat:NO keyCode:ANSI_B];
    check(![NSApp.mainMenu performKeyEquivalent:unbound] && barsMatch(app, NO),
          "Shift-Command-B has no menu binding");
    for (int press = 0; press < 2; press++) {
        NSEvent *menuEvent = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:modifiers timestamp:NSProcessInfo.processInfo.systemUptime
            windowNumber:app.window.windowNumber context:nil characters:@"J" charactersIgnoringModifiers:@"J"
            isARepeat:NO keyCode:ANSI_J];
        check([NSApp.mainMenu performKeyEquivalent:menuEvent] && barsMatch(app, press == 0),
              "the native menu path toggles Shift-Command-J without the custom dispatcher");
    }
    checkCycle(app, NO);
    checkCycle(app, YES);
    // Input methods can omit the characters or produce a non-Latin character.
    [app showShortcuts:nil];
    NSWindow *guide = nil;
    for (NSWindow *panel in NSApp.windows) if (FPIsShortcutGuide(panel)) guide = panel;
    check(guide.visible && shortcutButton(guide.contentView, @"borderless"),
          "the shortcut guide exposes the editable borderless binding");
    check(shortcutButton(guide.contentView, @"proxy") != nil,
          "the shortcut guide still exposes the editable Proxy binding");
    sendKey(app.window, ANSI_B, @"文", YES, NO, NSEventTypeKeyDown);
    sendKey(app.window, ANSI_B, @"文", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, NO), "physical B with non-Latin input leaves the frame unchanged");
    sendKey(app.window, ANSI_J, @"", YES, NO, NSEventTypeKeyDown);
    sendKey(app.window, ANSI_J, @"", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, YES), "physical J works without a character");
    sendKey(app.window, ANSI_J, @"文", YES, NO, NSEventTypeKeyDown);
    sendKey(app.window, ANSI_J, @"文", YES, NO, NSEventTypeKeyUp);
    check(barsMatch(app, NO), "physical J restores the frame with a non-Latin input method");
    checkCustomBindings(app, guide);
    [guide close];
    [app.window makeKeyAndOrderFront:nil];
    checkProxyControls(app);
    for (int press = 0; press < 2; ++press) {
        sendKey(app.window, ANSI_H, @"h", YES, NO, NSEventTypeKeyDown);
        sendKey(app.window, ANSI_H, @"h", YES, NO, NSEventTypeKeyUp);
        check(app.window.stealth == (press == 0) && barsMatch(app, NO),
              "Shift-Command-H toggles only stealth");
    }
}

int main(void) {
    @autoreleasepool {
        // Use a separate command-line executable, with process-only preferences.
        if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"app.floatpage.browser"]) return 2;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults removeVolatileDomainForName:NSArgumentDomain];
        NSDictionary *fixture = @{@"host":@"127.0.0.1", @"port":@"19050", @"socks":@YES};
        [defaults setVolatileDomain:@{@"ProxyMode":@(FPProxySystem), @"CustomProxy":fixture,
                                      MobileKey:@NO, OpacityKey:@100} forName:NSArgumentDomain];

        FPResetShortcuts();
        [FPShortcutApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        FPShortcutTest *app = [FPShortcutTest new];
        NSApp.delegate = app;
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
        [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *timer) {
            WKWebView *web = app.browser.view.web;
            BOOL ready = NSApp.active && app.window.keyWindow && !web.loading &&
                         [web.title isEqual:@"Shortcut test"];
            if (!ready && deadline.timeIntervalSinceNow > 0) return;
            [timer invalidate];
            check(ready, "foreground window and offline document ready within 15 seconds");
            if (ready) checkShortcuts(app);
            [NSApp stop:nil];
            // A timer can stop the application while it is waiting for its next event.
            [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:YES];
        }];
        [NSApp run];
        [app applicationWillTerminate:[NSNotification notificationWithName:NSApplicationWillTerminateNotification
                                                                      object:NSApp]];
        [app.window orderOut:nil];
        printf("Shortcut checks: %u passed, %u failed\n", checks - failures, failures);
        return failures || !checks ? 1 : 0;
    }
}
