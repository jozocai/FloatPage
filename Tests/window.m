// Run from the project root in a macOS desktop session:
// xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit Sources/{FloatingWindow,WindowContent,BrowserView,TabBar,Shortcuts}.m Tests/window.m -o window-test
// ./window-test
// No window is ordered on screen. No page is loaded.
#import "../Sources/WindowContent.h"
#import "../Sources/FloatingWindow.h"
#import "../Sources/BrowserView.h"
#import "../Sources/TabBar.h"
#import "../Sources/Behavior.h"
#import "../Sources/Shortcuts.h"
#include <stdio.h>

static unsigned checks, failures;

static void check(BOOL ok, const char *what) {
    ++checks;
    if (!ok) {
        ++failures;
        fprintf(stderr, "FAILED: %s\n", what);
    }
}

static FPBrowserView *browser(void) {
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    NSRect frame = NSMakeRect(0, 0, FPDesktopWidth, FPDefaultHeight - FPTabHeight);
    return [[FPBrowserView alloc] initWithFrame:frame webView:web];
}

// AppKit's hitTest: takes a point in the receiver's superview coordinates.
// Start at the content root so any unwanted overlay also fails the test.
static BOOL reachable(FPWindowContent *root, NSView *control, NSPoint point) {
    if (!control || control.hidden || NSIsEmptyRect(control.bounds)) return NO;
    NSView *hit = [root hitTest:[root convertPoint:point toView:root.superview]];
    return hit == control || [hit isDescendantOf:control];
}

static BOOL click(FPWindowContent *root, NSButton *button) {
    if (!button.enabled || !button.action) return NO;
    NSPoint center = NSMakePoint(NSMidX(button.bounds), NSMidY(button.bounds));
    NSPoint point = [button convertPoint:center toView:root];
    return reachable(root, button, point) && [button sendAction:button.action to:button.target];
}

static void checkTabs(FPWindowContent *root, NSString *title, NSInteger index) {
    FPTabBar *tabs = root.tabBar;
    NSButton *plus = nil, *active = nil;
    for (NSView *view in tabs.subviews) {
        if (![view isKindOfClass:NSButton.class]) continue;
        NSButton *button = (NSButton *)view;
        if ([button.accessibilityLabel hasPrefix:@"新建标签页"]) plus = button;
        if (button.tag == index && [button.title isEqual:title]) active = button;
    }
    __block NSInteger chosen = -1;
    __block int added = 0;
    tabs.onSelect = ^(NSInteger selected) { chosen = selected; };
    tabs.onAdd = ^{ ++added; };
    check(click(root, plus) && added == 1, "new tab button receives the click");
    check([active.accessibilityLabel hasPrefix:@"当前标签页"], "active title marked as selected");
    check(click(root, active) && chosen == index, "selected title is visible and clickable");
}

static void checkToolbar(FPWindowContent *root, FPBrowserView *view, BOOL hidden) {
    NSArray<NSControl *> *buttons = @[view.stealthButton, view.device,
        view.proxyButton, view.borderlessButton, view.slider, view.moreButton];
    for (NSControl *control in buttons) {
        check(control.superview == view && control.hidden == hidden, "bottom control follows borderless state");
    }
    NSTextField *percent = nil;
    NSImageView *icon = nil;
    for (NSView *child in view.subviews) {
        if ([child isKindOfClass:NSTextField.class] && [((NSTextField *)child).stringValue hasSuffix:@"%"])
            percent = (NSTextField *)child;
        if ([child isKindOfClass:NSImageView.class]) icon = (NSImageView *)child;
    }
    check(percent && percent.hidden == hidden, "opacity percentage follows borderless state");
    if (hidden) {
        check(!icon || icon.hidden, "opacity icon hidden in borderless mode");
        check(reachable(root, view.web, NSMakePoint(NSMidX(root.bounds), NSMaxY(root.bounds) - 22)),
              "web page receives clicks in the former bottom row");
        return;
    }

    NSRect row = NSMakeRect(0, NSHeight(view.bounds) - FPControlsHeight, NSWidth(view.bounds), FPControlsHeight);
    NSMutableArray<NSView *> *visible = [NSMutableArray arrayWithArray:buttons];
    if (percent) [visible addObject:percent];
    if (icon && !icon.hidden) [visible addObject:icon];
    for (NSUInteger i = 0; i < visible.count; ++i) {
        NSRect frame = visible[i].frame;
        check(!NSIsEmptyRect(frame) && NSContainsRect(row, frame), "each control fits within the 44 pt toolbar");
        for (NSUInteger j = 0; j < i; ++j) {
            check(!NSIntersectsRect(frame, visible[j].frame), "bottom controls do not overlap");
        }
    }
    for (NSControl *control in buttons) {
        // Hit each device segment separately, away from the center divider.
        NSInteger parts = control == view.device ? 2 : 1;
        for (NSInteger i = 0; i < parts; ++i) {
            NSPoint center = NSMakePoint((i + 0.5) * NSWidth(control.bounds) / parts, NSMidY(control.bounds));
            check(reachable(root, control, [control convertPoint:center toView:root]),
                  "bottom control receives pointer events");
        }
    }
    CGFloat length = NSWidth(view.slider.frame);
    check(length >= 65 && length <= 90, "compact opacity slider is 65–90 pt long");
    NSString *value = [NSString stringWithFormat:@"%ld%%", (long)view.slider.integerValue];
    check([percent.stringValue isEqual:value], "visible percentage matches the slider");
}

static void checkToolbarState(FPBrowserView *view) {
    check(view.device.segmentCount == 2 && [[view.device labelForSegment:0] isEqual:@"Mac"] &&
          [[view.device labelForSegment:1] isEqual:@"iPhone"], "Mac and iPhone available directly");
    [view refreshShortcutHints];
    check(view.borderlessButton.image && [view.borderlessButton.toolTip isEqual:
          FPKeyHint(@"进入无边框模式", @"borderless")], "borderless icon and configured shortcut");
    check([[view.device toolTipForSegment:0] isEqual:FPKeyHint(@"使用 Mac 桌面模式", @"desktop")] &&
          [[view.device toolTipForSegment:1] isEqual:FPKeyHint(@"使用 iPhone 模式", @"phone")],
          "device hints follow the keyboard settings");
    check([view.address.toolTip isEqual:FPKeyHint(@"搜索或输入网址", @"focus")] &&
          [view.backButton.toolTip isEqual:FPKeyHint(@"后退", @"back")] &&
          [view.forwardButton.toolTip isEqual:FPKeyHint(@"前进", @"forward")] &&
          [view.homeButton.toolTip isEqual:FPKeyHint(@"回到开始页", @"home")] &&
          [view.reloadButton.toolTip isEqual:FPKeyHint(@"重新载入", @"reload")],
          "navigation hints follow the keyboard settings");
    [view updateStealth:NO mobile:NO proxyName:@"跟随系统"];
    NSString *endpoint = @"SOCKS5 · 127.0.0.1:9050";
    [view updateProxy:NO supported:NO endpoint:endpoint];
    check(view.device.selectedSegment == 0, "Mac mode selected");
    check(!view.proxyButton.enabled && [view.proxyButton.toolTip containsString:@"macOS 14"],
          "unsupported proxy control is disabled with a system requirement");
    [view updateProxy:NO supported:YES endpoint:endpoint];
    check(view.proxyButton.enabled && [view.proxyButton.title isEqual:@"Proxy"] &&
          [view.proxyButton.toolTip containsString:@"已关闭"] && [view.proxyButton.toolTip containsString:endpoint],
          "disabled Proxy remembers which endpoint will be enabled");
    NSColor *offTint = view.proxyButton.contentTintColor;
    [view updateStealth:YES mobile:YES proxyName:endpoint];
    [view updateProxy:YES supported:YES endpoint:endpoint];
    [view refreshShortcutHints];
    check(view.device.selectedSegment == 1 && [view.moreButton.toolTip containsString:endpoint],
          "iPhone selection and proxy summary reflect the current settings");
    check([view.proxyButton.toolTip hasPrefix:FPKeyHint(@"Proxy 已开启，点击恢复跟随系统", @"proxy")] &&
          [view.proxyButton.toolTip containsString:endpoint] && ![view.proxyButton.contentTintColor isEqual:offTint],
          "Proxy on state has a distinct tint and tooltip after shortcut refresh");
    for (NSNumber *percent in @[@(FPMinOpacity), @73, @100]) {
        [view updateOpacity:percent.integerValue];
        check(view.slider.integerValue == percent.integerValue &&
              [view.slider.toolTip hasSuffix:[percent.stringValue stringByAppendingString:@"%"]],
              "opacity value and tooltip update together");
    }
}

static void checkLayout(FPWindowContent *root, FPBrowserView *view,
                        BOOL hidden, NSString *title, NSInteger index) {
    [root layoutSubtreeIfNeeded];
    CGFloat w = NSWidth(root.bounds), h = NSHeight(root.bounds);
    CGFloat top = hidden ? 0 : FPTabHeight;
    check(root.flipped && root.window.contentView == root, "flipped content root retained");
    check(view.superview == root && !view.hidden, "active browser attached");
    check(view.clipsToBounds && root.tabBar.clipsToBounds, "background painting is clipped");
    check([root.subviews indexOfObject:view] < [root.subviews indexOfObject:root.tabBar],
          "tab row stays above the active webpage");
    check(NSEqualRects(view.frame, NSMakeRect(0, top, w, h - top)), "browser covers remaining area");
    check(root.tabBar.hidden == hidden && view.barsHidden == hidden, "bar visibility matches");
    check(view.address.hidden == hidden && view.stealthButton.hidden == hidden, "toolbars follow tabs");
    checkToolbar(root, view, hidden);
    NSView *handle = nil;
    for (NSView *child in root.subviews) {
        if ([child isKindOfClass:NSClassFromString(@"FPDragHandle")]) handle = child;
    }
    if (hidden) {
        check(!(root.window.styleMask & NSWindowStyleMaskTitled), "borderless style active");
        check(NSEqualRects(view.web.frame, view.bounds), "web view fills borderless content");
        check(reachable(root, handle, NSMakePoint(w / 2, 13)), "top drag handle receives mouse events");
        check(reachable(root, view.web, NSMakePoint(w / 2 + FPHandleWidth, 13)),
              "the page still receives clicks beside the drag handle");
        return;
    }
    check((root.window.styleMask & NSWindowStyleMaskTitled) != 0, "window title restored");
    check(!handle || handle.hidden, "drag handle does not overlap tabs");
    check(NSEqualRects(root.tabBar.frame, NSMakeRect(0, 0, w, FPTabHeight)), "tab strip at top");
    NSRect page = NSMakeRect(0, FPNavigationHeight, w,
                             h - top - FPNavigationHeight - FPControlsHeight);
    check(NSEqualRects(view.web.frame, page), "web view stays between toolbars");
    checkTabs(root, title, index);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        NSRect frame = NSMakeRect(0, 0, FPDesktopWidth, FPDefaultHeight);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
        FPFloatingWindow *window = [[FPFloatingWindow alloc] initWithContentRect:frame
            styleMask:style backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.tabbingMode = NSWindowTabbingModeDisallowed;
        window.contentMinSize = NSMakeSize(FPMinWidth, FPMinHeight);
        window.opacityPercent = 100;
        FPWindowContent *root = [[FPWindowContent alloc] initWithFrame:frame];
        window.contentView = root;
        FPBrowserView *first = browser(), *second = browser();
        [root displayBrowser:first barsHidden:NO];
        [root.tabBar updateTitles:@[@"浮页"] selected:0];
        checkLayout(root, first, NO, @"浮页", 0);
        for (int on = 0; on < 2; ++on) {
            [first updateStealth:on mobile:NO proxyName:@"跟随系统"];
            NSButton *pin = first.stealthButton;
            check(pin.image && pin.imagePosition == NSImageOnly && !pin.title.length,
                  "stealth toggle is icon-only");
            check(pin.accessibilityLabel.length && pin.toolTip.length, "stealth label and hint retained");
            check([pin.toolTip isEqual:FPKeyHint(on ? @"退出置顶隐身" : @"置顶并在鼠标移出时隐藏", @"stealth")],
                  "stealth shortcut follows the keyboard settings");
        }

        NSMutableArray<NSString *> *titles = [NSMutableArray array];
        for (int i = 0; i < 12; ++i) [titles addObject:[NSString stringWithFormat:@"第 %d 页", i + 1]];
        [root displayBrowser:second barsHidden:NO];
        check(!first.superview, "previous browser removed");
        [root.tabBar updateTitles:titles selected:11];
        checkToolbarState(second);
        [window setContentSize:NSMakeSize(FPMinWidth, FPMinHeight)];
        check(NSWidth(root.bounds) == FPMinWidth, "window resized to minimum width");
        checkLayout(root, second, NO, titles.lastObject, 11);
        for (NSNumber *width in @[@375, @(FPPhoneWidth), @393, @430]) {
            [second updateOpacity:73];
            [window setContentSize:NSMakeSize(width.doubleValue, FPDefaultHeight)];
            check(NSWidth(root.bounds) == width.doubleValue, "compact window width applied");
            checkLayout(root, second, NO, titles.lastObject, 11);
        }
        [second updateStealth:NO mobile:NO proxyName:@"跟随系统"];
        [second updateProxy:NO supported:YES endpoint:@"HTTP CONNECT · 127.0.0.1:7897"];
        check(second.device.selectedSegment == 0 && [second.proxyButton.toolTip containsString:@"已关闭"],
              "desktop selection and proxy state restored");
        [window setContentSize:NSMakeSize(760, 540)];
        checkLayout(root, second, NO, titles.lastObject, 11);

        window.barsHidden = YES;
        [root displayBrowser:second barsHidden:window.barsHidden];
        checkLayout(root, second, YES, nil, 0);
        [window setContentSize:NSMakeSize(FPPhoneWidth, FPDefaultHeight)];
        checkLayout(root, second, YES, nil, 0);
        [root displayBrowser:first barsHidden:window.barsHidden];
        check(!second.superview, "previous browser removed in borderless mode");
        [root.tabBar updateTitles:titles selected:0];
        checkLayout(root, first, YES, nil, 0);
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"标签页"];
        [menu addItem:NSMenuItem.separatorItem];
        menu.delegate = root.tabBar;
        [menu update];
        [menu update];
        check(menu.numberOfItems == (NSInteger)titles.count + 1, "tab menu has one entry per page");
        check([[menu itemAtIndex:1].title isEqual:titles.firstObject], "first tab available in borderless menu");
        window.barsHidden = NO;
        [root displayBrowser:first barsHidden:window.barsHidden];
        checkLayout(root, first, NO, titles.firstObject, 0);
        [window close];
        printf("Window checks: %u passed, %u failed\n", checks - failures, failures);
        return failures ? 1 : 0;
    }
}
