#import <AppKit/AppKit.h>
#import "Browser.h"
#import "Address.h"
#import "FavoritesPanel.h"
#import "FloatingWindow.h"
#import "Behavior.h"
#import "WindowContent.h"
#import "ProxyPanel.h"
#import "ShortcutGuide.h"
#import "Shortcuts.h"

static NSString *const OpacityKey = @"OpacityPercent";
static NSString *const MobileKey = @"UsePhone";
static NSString *const WidthKey = @"DesktopWidth";
static NSString *const ThemeKey = @"ColorMode";

typedef NS_ENUM(NSInteger, FPTheme) { FPThemeSystem, FPThemeLight, FPThemeDark };
static NSMenuItem *Item(NSMenu *menu, NSString *title, NSString *key, id target, SEL action) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    item.target = target;
    [menu addItem:item];
    return item;
}

static NSMenu *Submenu(NSMenu *main, NSString *title) {
    NSMenuItem *item = Item(main, title, @"", nil, NULL);
    item.submenu = [[NSMenu alloc] initWithTitle:title];
    return item.submenu;
}

@interface FPApplication : NSObject <NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, FPBrowserDelegate>
@property(nonatomic, strong) NSMutableArray<FPBrowser *> *tabs;
@property(nonatomic, strong) FPWindowContent *content;
@property(nonatomic, strong) FPBrowser *browser;
@property(nonatomic, strong) FPFloatingWindow *window;
@property(nonatomic, strong) NSStatusItem *status;
@property(nonatomic, strong) NSUserDefaults *defaults;
@property(nonatomic, strong) FPProxy *proxy;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMenuItem *> *shortcutItems;
@property(nonatomic) BOOL pendingDeviceWidth;
@property(nonatomic) FPTheme theme;
@property(nonatomic, strong) WKWebsiteDataStore *store;
@end

@implementation FPApplication
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    _defaults = NSUserDefaults.standardUserDefaults;
    [_defaults registerDefaults:@{OpacityKey:@100, MobileKey:@NO, WidthKey:@(FPDesktopWidth)}];
    [self applyTheme:[_defaults integerForKey:ThemeKey]];
    // Establish the network policy before creating even the first WKWebView.
    _store = WKWebsiteDataStore.defaultDataStore;
    _proxy = FPProxy.current;
    BOOL configured = [_proxy applyToStore:_store];
    if (!configured) _proxy = FPProxy.system;
    _tabs = [NSMutableArray array];
    CGFloat width = [_defaults boolForKey:MobileKey] ? FPPhoneWidth : FPDesktopWidth;
    _window = [[FPFloatingWindow alloc] initWithContentRect:NSMakeRect(0, 0, width, FPDefaultHeight)
                                                 styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                           NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                   backing:NSBackingStoreBuffered defer:NO];
    _window.delegate = self;
    _window.releasedWhenClosed = NO;
    _window.title = @"浮页";
    _window.tabbingMode = NSWindowTabbingModeDisallowed;
    _window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    _window.contentMinSize = NSMakeSize(FPMinWidth, FPMinHeight);
    _window.hidesOnDeactivate = NO;
    _window.opacityPercent = [_defaults integerForKey:OpacityKey];
    [_window center];
    [_window setFrameAutosaveName:@"FloatPageWindow"];
    if ([_defaults boolForKey:MobileKey]) [_window changeWidth:FPPhoneWidth];

    NSSize contentSize = [_window contentRectForFrameRect:_window.frame].size;
    _content = [[FPWindowContent alloc] initWithFrame:NSMakeRect(0, 0, contentSize.width, contentSize.height)];
    _window.contentView = _content;
    __weak typeof(self) weakSelf = self;
    _content.tabBar.onSelect = ^(NSInteger index) { [weakSelf selectTab:index]; };
    _content.tabBar.onClose = ^(NSInteger index) { [weakSelf closeTab:index]; };
    _content.tabBar.onAdd = ^{ [weakSelf newTab:nil]; };
    [self createMenus];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshShortcuts:)
                                              name:FPShortcutsDidChange object:nil];
    [self newTab:nil];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    if (!configured) {
        NSAlert *warning = [NSAlert new];
        warning.messageText = @"未能应用上次的代理";
        warning.informativeText = @"本次启动将跟随系统网络设置。应用内指定代理需要 macOS 14 或更高版本。";
        [warning runModal];
    }
}

#pragma mark - Tab lifecycle

- (void)updateTabBar {
    NSMutableArray *titles = [NSMutableArray arrayWithCapacity:_tabs.count];
    for (FPBrowser *tab in _tabs) [titles addObject:tab.tabTitle];
    [_content.tabBar updateTitles:titles selected:[_tabs indexOfObjectIdenticalTo:_browser]];
    _window.title = FPIsWebURL(_browser.view.web.URL) ? _browser.tabTitle : @"浮页";
}

- (void)layoutBrowser {
    [_content displayBrowser:_browser.view barsHidden:_window.barsHidden];
}

- (void)adaptToPhone:(BOOL)mobile {
    if (_window.styleMask & NSWindowStyleMaskFullScreen) {
        _pendingDeviceWidth = YES;
        return;
    }
    if (mobile && !_browser.mobile) {
        [_defaults setDouble:NSWidth(_window.frame) forKey:WidthKey];
    }
    [_window changeWidth:mobile ? FPPhoneWidth : [_defaults doubleForKey:WidthKey]];
}

- (void)selectTab:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_tabs.count) return;
    FPBrowser *next = _tabs[index];
    if (_browser != next) {
        [_window makeFirstResponder:nil];
        if (_browser && _browser.mobile != next.mobile) [self adaptToPhone:next.mobile];
        _browser = next;
        [self layoutBrowser];
        [_window makeFirstResponder:next.view.web];
        [self updateControls];
    }
    [self updateTabBar];
}

- (FPBrowser *)addTabWithConfiguration:(WKWebViewConfiguration *)config mobile:(BOOL)mobile {
    FPBrowser *tab = [[FPBrowser alloc] initWithMobile:mobile configuration:config];
    tab.delegate = self;
    tab.proxyHint = _proxy.mode == FPProxySystem ? nil : _proxy.displayName;
    FPBrowserView *view = tab.view;
    view.web.appearance = NSApp.appearance;
    view.device.target = self;
    view.device.action = @selector(selectDevice:);
    view.proxyButton.target = self;
    view.proxyButton.action = @selector(toggleProxy:);
    NSMenu *proxyMenu = [[NSMenu alloc] initWithTitle:@"网络代理"];
    [self addNetworkItemsTo:proxyMenu];
    view.proxyButton.menu = proxyMenu;
    view.borderlessButton.target = self;
    view.borderlessButton.action = @selector(toggleBars:);
    view.moreButton.target = self;
    view.moreButton.action = @selector(more:);
    view.stealthButton.target = self;
    view.stealthButton.action = @selector(toggleStealth:);
    view.slider.target = self;
    view.slider.action = @selector(changeOpacity:);
    [_tabs addObject:tab];
    [self selectTab:(NSInteger)_tabs.count - 1];
    return tab;
}

- (void)newTab:(id)sender {
    if (_window.ignoresMouseEvents) [self reveal:nil];
    BOOL mobile = _browser ? _browser.mobile : [_defaults boolForKey:MobileKey];
    FPBrowser *tab = [self addTabWithConfiguration:nil mobile:mobile];
    [tab goHome:nil];
    if (!_window.barsHidden) [tab focusAddress:nil];
}

- (void)closeTab:(NSInteger)index {
    NSInteger count = _tabs.count;
    if (index < 0 || index >= count) return;
    NSInteger selected = [_tabs indexOfObjectIdenticalTo:_browser];
    NSInteger next = FPSelectionAfterClosing(count, selected, index);
    if (next < 0) {
        [_window close];
        return;
    }
    FPBrowser *closing = _tabs[index];
    [_tabs removeObjectAtIndex:index];
    [closing shutdown];
    [self selectTab:next];
}
- (void)closeCurrent:(id)sender { [self closeTab:[_tabs indexOfObjectIdenticalTo:_browser]]; }
- (void)cycleBy:(NSInteger)direction {
    [self selectTab:FPCycleTab(_tabs.count, [_tabs indexOfObjectIdenticalTo:_browser], direction)];
}
- (void)cycle:(NSMenuItem *)sender { [self cycleBy:sender.tag]; }
- (void)browserTitleChanged:(FPBrowser *)browser { [self updateTabBar]; }
- (void)browser:(FPBrowser *)browser openRequestInTab:(NSURLRequest *)request {
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = browser.store;
    FPBrowser *tab = [self addTabWithConfiguration:config mobile:browser.mobile];
    [tab.view.web loadRequest:request];
}
- (WKWebView *)browser:(FPBrowser *)browser createTabWithConfiguration:(WKWebViewConfiguration *)configuration {
    configuration.websiteDataStore = browser.store;
    return [self addTabWithConfiguration:configuration mobile:browser.mobile].view.web;
}
- (void)browserRequestedFreshSession:(FPBrowser *)browser {
    // Keep the route and device unchanged. A separate in-memory WebKit store
    // makes this an isolated comparison without deleting any existing data.
    WKWebsiteDataStore *fresh = WKWebsiteDataStore.nonPersistentDataStore;
    if (![_proxy applyToStore:fresh]) {
        [browser.view showNotice:@"无法沿用当前代理，未打开临时会话。"];
        return;
    }
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = fresh;
    FPBrowser *tab = [self addTabWithConfiguration:config mobile:browser.mobile];
    NSURL *url = [NSURL URLWithString:@"https://www.xiaohongshu.com/explore"];
    [tab.view.web loadRequest:[NSURLRequest requestWithURL:url]];
}
- (void)freshSession:(id)sender { [self browserRequestedFreshSession:_browser]; }
- (void)browserRequestedEditFavorites:(FPBrowser *)browser {
    if (browser == _browser) [self editFavorites:nil];
}
- (void)editFavorites:(id)sender {
    if (NSApp.modalWindow || _window.attachedSheet) return;
    if (FPEditFavorites()) {
        for (FPBrowser *tab in _tabs) [tab refreshFavorites];
    }
}
- (void)browserRequestedClose:(FPBrowser *)browser {
    [self closeTab:[_tabs indexOfObjectIdenticalTo:browser]];
}

#pragma mark - Menus

- (NSMenuItem *)bind:(NSString *)identifier menu:(NSMenu *)menu action:(SEL)action {
    NSMenuItem *item = Item(menu, FPShortcutTitle(identifier), @"", self, action);
    _shortcutItems[identifier] = item;
    FPApplyShortcut(item, identifier);
    return item;
}

- (void)refreshShortcuts:(NSNotification *)note {
    for (NSString *identifier in _shortcutItems) FPApplyShortcut(_shortcutItems[identifier], identifier);
    for (FPBrowser *tab in _tabs) [tab refreshShortcutHints];
    [self updateControls];
    [self updateTabBar];
}

- (void)addSettingsTo:(NSMenu *)menu shortcuts:(BOOL)shortcuts {
    if (shortcuts) {
        [self bind:@"desktop" menu:menu action:@selector(desktop:)].title = @"Mac";
        [self bind:@"phone" menu:menu action:@selector(phone:)].title = @"iPhone";
        [self bind:@"proxy" menu:menu action:@selector(toggleProxy:)];
        [menu addItem:NSMenuItem.separatorItem];
        [self bind:@"borderless" menu:menu action:@selector(toggleBars:)];
    } else {
        Item(menu, @"Mac", @"", self, @selector(desktop:));
        Item(menu, @"iPhone", @"", self, @selector(phone:));
        [menu addItem:NSMenuItem.separatorItem];
        Item(menu, @"无边框模式", @"", self, @selector(toggleBars:));
    }
    [self addPreferencesTo:menu];
}

- (void)addPreferencesTo:(NSMenu *)menu {
    Item(menu, @"编辑常用网站…", @"", self, @selector(editFavorites:));
    NSMenu *appearance = Submenu(menu, @"外观");
    Item(appearance, @"跟随系统", @"", self, @selector(changeTheme:)).tag = FPThemeSystem;
    Item(appearance, @"浅色", @"", self, @selector(changeTheme:)).tag = FPThemeLight;
    Item(appearance, @"深色", @"", self, @selector(changeTheme:)).tag = FPThemeDark;
    [self addNetworkItemsTo:Submenu(menu, @"网络代理")];
}

- (void)addNetworkItemsTo:(NSMenu *)network {
    Item(network, @"跟随系统", @"", self, @selector(useSystem:));
    Item(network, @"Proxy", @"", self, @selector(useSavedProxy:));
    [network addItem:NSMenuItem.separatorItem];
    Item(network, @"编辑地址与端口…", @"", self, @selector(editProxy:));
    if (!FPProxy.supported) {
        [network addItem:NSMenuItem.separatorItem];
        Item(network, @"指定代理需要 macOS 14 或更新版本", @"", nil, NULL).enabled = NO;
    }
}

- (void)createMenus {
    _shortcutItems = [NSMutableDictionary dictionary];
    NSMenu *main = [NSMenu new];
    NSMenu *app = Submenu(main, @"浮页");
    [self bind:@"guide" menu:app action:@selector(showShortcuts:)];
    Item(app, @"关于浮页", @"", NSApp, @selector(orderFrontStandardAboutPanel:));
    [app addItem:NSMenuItem.separatorItem];
    Item(app, @"隐藏浮页", @"h", NSApp, @selector(hide:));
    Item(app, @"退出浮页", @"q", NSApp, @selector(terminate:));

    NSMenu *tabs = Submenu(main, @"标签页");
    [self bind:@"new" menu:tabs action:@selector(newTab:)];
    [self bind:@"close" menu:tabs action:@selector(closeCurrent:)];
    [tabs addItem:NSMenuItem.separatorItem];
    [self bind:@"prev" menu:tabs action:@selector(cycle:)].tag = -1;
    [self bind:@"next" menu:tabs action:@selector(cycle:)].tag = 1;
    [tabs addItem:NSMenuItem.separatorItem];
    tabs.delegate = _content.tabBar;

    NSMenu *edit = Submenu(main, @"编辑");
    Item(edit, @"撤销", @"z", nil, @selector(undo:));
    Item(edit, @"重做", @"Z", nil, @selector(redo:));
    [edit addItem:NSMenuItem.separatorItem];
    Item(edit, @"剪切", @"x", nil, @selector(cut:));
    Item(edit, @"复制", @"c", nil, @selector(copy:));
    Item(edit, @"粘贴", @"v", nil, @selector(paste:));
    Item(edit, @"全选", @"a", nil, @selector(selectAll:));

    NSMenu *browse = Submenu(main, @"浏览");
    [self bind:@"focus" menu:browse action:@selector(focus:)];
    [self bind:@"home" menu:browse action:@selector(home:)];
    [self bind:@"back" menu:browse action:@selector(back:)];
    [self bind:@"forward" menu:browse action:@selector(forward:)];
    [self bind:@"reload" menu:browse action:@selector(reload:)];
    [self bind:@"fresh" menu:browse action:@selector(freshSession:)];
    [self bind:@"external" menu:browse action:@selector(openExternally:)];

    NSMenu *window = Submenu(main, @"窗口");
    [self bind:@"reveal" menu:window action:@selector(reveal:)];
    [self bind:@"stealth" menu:window action:@selector(toggleStealth:)];
    [self bind:@"opaque" menu:window action:@selector(opaque:)];
    [window addItem:NSMenuItem.separatorItem];
    [self addSettingsTo:window shortcuts:YES];
    [window addItem:NSMenuItem.separatorItem];
    Item(window, @"最小化", @"m", _window, @selector(performMiniaturize:));
    NSApp.mainMenu = main;

    _status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSMenu *quick = [[NSMenu alloc] initWithTitle:@"浮页"];
    Item(quick, @"显示浮页并恢复工具栏", @"", self, @selector(reveal:));
    [quick addItem:NSMenuItem.separatorItem];
    Item(quick, @"置顶隐身", @"", self, @selector(toggleStealth:));
    Item(quick, @"恢复不透明", @"", self, @selector(opaque:));
    [quick addItem:NSMenuItem.separatorItem];
    [self addSettingsTo:quick shortcuts:NO];
    [quick addItem:NSMenuItem.separatorItem];
    Item(quick, @"退出浮页", @"", NSApp, @selector(terminate:));
    _status.menu = quick;
}

- (void)popup:(NSMenu *)menu button:(NSButton *)sender {
    _window.trackingSettings = YES;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(sender.frame), NSMaxY(sender.frame))
                            inView:sender.superview];
    _window.trackingSettings = NO;
    [_window applyVisibility];
}

- (void)more:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"更多设置"];
    [self addPreferencesTo:menu];
    FPApplyShortcut(Item(menu, @"快捷键与手势", @"", self, @selector(showShortcuts:)), @"guide");
    [menu addItem:NSMenuItem.separatorItem];
    FPApplyShortcut(Item(menu, @"用临时会话打开小红书", @"", self, @selector(freshSession:)), @"fresh");
    FPApplyShortcut(Item(menu, @"在默认浏览器中打开", @"", self, @selector(openExternally:)), @"external");
    [self popup:menu button:sender];
}

- (void)showShortcuts:(id)sender { FPShowShortcutGuide(_window); }

- (void)applyTheme:(NSInteger)theme {
    _theme = (theme == FPThemeLight || theme == FPThemeDark) ? theme : FPThemeSystem;
    NSAppearance *appearance = nil;
    if (_theme == FPThemeLight) appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    if (_theme == FPThemeDark) appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSApp.appearance = appearance;
    _content.tabBar.needsDisplay = YES;
    for (FPBrowser *tab in _tabs) {
        tab.view.needsDisplay = YES;
        tab.view.web.appearance = appearance;
    }
}

- (void)changeTheme:(NSMenuItem *)sender {
    [self applyTheme:sender.tag];
    [_defaults setInteger:_theme forKey:ThemeKey];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    SEL action = item.action;
    if (action == @selector(editFavorites:)) return !NSApp.modalWindow && !_window.attachedSheet;
    if (action == @selector(changeTheme:)) item.state = item.tag == _theme;
    if (action == @selector(toggleProxy:)) {
        item.state = _proxy.mode != FPProxySystem;
        return FPProxy.supported;
    }
    if (action == @selector(toggleStealth:)) item.state = _window.stealth;
    if (action == @selector(toggleBars:)) {
        item.state = _window.barsHidden;
        return !_window.attachedSheet && !NSApp.modalWindow;
    }
    if (action == @selector(desktop:)) item.state = !_browser.mobile;
    if (action == @selector(phone:)) item.state = _browser.mobile;
    if (action == @selector(useSystem:)) item.state = _proxy.mode == FPProxySystem;
    if (action == @selector(useSavedProxy:)) {
        item.title = [@"Proxy · " stringByAppendingString:self.proxyEndpoint.displayName];
        item.state = _proxy.mode != FPProxySystem;
        return FPProxy.supported;
    }
    if (action == @selector(editProxy:)) return FPProxy.supported && !NSApp.modalWindow && !_window.attachedSheet;
    if (action == @selector(cycle:)) return _tabs.count > 1;
    if (action == @selector(back:)) return _browser.view.web.canGoBack;
    if (action == @selector(forward:)) return _browser.view.web.canGoForward;
    if (action == @selector(openExternally:)) return FPIsWebURL(_browser.view.web.URL);
    return YES;
}

#pragma mark - Network, window and navigation commands

- (FPProxy *)proxyEndpoint {
    return _proxy.mode == FPProxySystem ? FPProxy.savedOrDefault : _proxy;
}

- (void)toggleProxy:(id)sender {
    if (FPProxy.supported) [self selectProxy:(_proxy.mode == FPProxySystem ? self.proxyEndpoint : FPProxy.system)];
}
- (void)useSystem:(id)sender { [self selectProxy:FPProxy.system]; }
- (void)useSavedProxy:(id)sender {
    if (_proxy.mode == FPProxySystem && FPProxy.supported) [self selectProxy:self.proxyEndpoint];
}
- (void)editProxy:(id)sender {
    if (!FPProxy.supported || NSApp.modalWindow || _window.attachedSheet) return;
    [NSApp activateIgnoringOtherApps:YES];
    [self selectProxy:FPEditProxy(self.proxyEndpoint)];
}

- (void)selectProxy:(FPProxy *)proxy {
    if (!proxy) return;
    NSMutableSet<WKWebsiteDataStore *> *stores = [NSMutableSet setWithObject:_store];
    for (FPBrowser *tab in _tabs) [stores addObject:tab.store];
    for (WKWebsiteDataStore *store in stores) {
        if (![proxy applyToStore:store]) {
            for (WKWebsiteDataStore *restore in stores) [_proxy applyToStore:restore];
            [_browser.view showNotice:@"未能切换代理，已保留原设置。"];
            return;
        }
    }
    _proxy = proxy;
    [_proxy save];
    for (FPBrowser *tab in _tabs) {
        tab.proxyHint = _proxy.mode == FPProxySystem ? nil : _proxy.displayName;
    }
    [self updateControls];
    [_browser reloadAfterSettingsChange];
    [_browser.view showNotice:[@"代理设置  " stringByAppendingString:_proxy.displayName]];
}

- (void)updateControls {
    [_browser.view updateStealth:_window.stealth mobile:_browser.mobile proxyName:_proxy.displayName];
    [_browser.view updateProxy:_proxy.mode != FPProxySystem supported:FPProxy.supported
                      endpoint:self.proxyEndpoint.displayName];
    [_browser.view updateOpacity:_window.opacityPercent];
    NSString *label = _window.stealth ? @"浮页 · 置顶隐身" : @"浮页";
    _status.button.image = [NSImage imageWithSystemSymbolName:_window.stealth ? @"eye.slash" : @"paperplane"
                                    accessibilityDescription:label];
    _status.button.toolTip = [NSString stringWithFormat:@"%@ · %@", label, _proxy.displayName];
}

- (void)toggleStealth:(id)sender {
    _window.stealth = !_window.stealth;
    [self updateControls];
    [_browser.view showNotice:_window.stealth ? @"窗口已置顶。鼠标移出时隐藏，移回原位显示。\n点程序坞图标可退出置顶隐身。" : nil];
}

- (void)toggleBars:(id)sender {
    if (_window.attachedSheet || NSApp.modalWindow) return;
    [_window makeFirstResponder:nil];
    _window.barsHidden = !_window.barsHidden;
    [self layoutBrowser];
    [self updateTabBar];
    [_window makeFirstResponder:_browser.view.web];
    NSString *key = FPKeyLabel(@"borderless");
    NSString *restore = key.length ? [NSString stringWithFormat:@"按 %@ 恢复工具栏。", key]
                                   : @"在“窗口”菜单中关闭无边框模式。";
    NSString *hint = (_window.styleMask & NSWindowStyleMaskFullScreen)
        ? restore : [@"拖动顶部短横条移动窗口。" stringByAppendingString:restore];
    [_browser.view showNotice:_window.barsHidden ? hint : nil];
}

- (void)changeOpacity:(NSSlider *)slider {
    _window.opacityPercent = FPOpacity(slider.doubleValue);
    [_browser.view updateOpacity:_window.opacityPercent];
    [_defaults setInteger:_window.opacityPercent forKey:OpacityKey];
}
- (void)opaque:(id)sender {
    _window.opacityPercent = 100;
    [_defaults setInteger:100 forKey:OpacityKey];
    [self updateControls];
}

- (void)setMobile:(BOOL)mobile {
    if (mobile || _browser.mobile) [self adaptToPhone:mobile];
    [_browser switchToMobile:mobile];
    [_defaults setBool:mobile forKey:MobileKey];
    [self updateControls];
}
- (void)selectDevice:(NSSegmentedControl *)sender {
    [self setMobile:sender.selectedSegment == 1];
}
- (void)desktop:(id)sender { [self setMobile:NO]; }
- (void)phone:(id)sender { [self setMobile:YES]; }

- (void)home:(id)sender { [_browser goHome:sender]; }
- (void)back:(id)sender { [_browser goBack:sender]; }
- (void)forward:(id)sender { [_browser goForward:sender]; }
- (void)reload:(id)sender { [_browser reload:sender]; }
- (void)openExternally:(id)sender {
    NSURL *url = _browser.view.web.URL;
    if (FPIsWebURL(url)) [NSWorkspace.sharedWorkspace openURL:url];
}
- (void)focus:(id)sender {
    if (_window.ignoresMouseEvents) [self reveal:nil];
    if (_window.barsHidden) [self toggleBars:nil];
    [_browser focusAddress:sender];
}
- (void)reveal:(id)sender {
    _window.stealth = NO;
    [NSApp unhide:nil];
    if (_window.miniaturized) [_window deminiaturize:nil];
    if (_window.barsHidden) [self toggleBars:nil];
    [_browser.view showNotice:nil];
    [self updateControls];
    if (!_window.screen) [_window center];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    [self reveal:nil];
    return NO;
}
- (void)windowWillEnterFullScreen:(NSNotification *)notification {
    if (!_browser.mobile) [_defaults setDouble:NSWidth(_window.frame) forKey:WidthKey];
}
- (void)windowDidEnterFullScreen:(NSNotification *)notification {
    [self layoutBrowser];
}
- (void)windowDidExitFullScreen:(NSNotification *)notification {
    [_window syncTitleBar];
    [self layoutBrowser];
    if (!_pendingDeviceWidth) return;
    _pendingDeviceWidth = NO;
    [_window changeWidth:_browser.mobile ? FPPhoneWidth : [_defaults doubleForKey:WidthKey]];
}
- (void)windowDidDeminiaturize:(NSNotification *)notification { [_window applyVisibility]; }
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }
- (void)applicationWillTerminate:(NSNotification *)notification {
    _window.stealth = NO;
    [NSNotificationCenter.defaultCenter removeObserver:self name:FPShortcutsDidChange object:nil];
    for (FPBrowser *tab in _tabs) [tab shutdown];
}
@end

// Only commands configured in FloatPage are handled before AppKit/WebKit.
// While recording, a proposed shortcut must never execute its current action.
@interface FPShortcutApplication : NSApplication
@end

@implementation FPShortcutApplication
- (void)sendEvent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && self.active && !self.modalWindow && !self.keyWindow.attachedSheet) {
        if (FPHandleShortcutRecording(event) || [self handleShortcut:event]) return;
    }
    [super sendEvent:event];
}

- (BOOL)handleShortcut:(NSEvent *)event {
    if (![self.delegate isKindOfClass:FPApplication.class]) return NO;
    FPApplication *controller = (FPApplication *)self.delegate;
    FPFloatingWindow *window = controller.window;
    if (!window.visible || window.miniaturized || window.attachedSheet) return NO;
    BOOL guide = FPIsShortcutGuide(self.keyWindow);
    if (self.keyWindow != window && !guide && (self.keyWindow || self.mainWindow != window)) return NO;
    NSString *identifier = FPShortcutForEvent(event);
    if (!identifier) return NO;
    if (event.isARepeat) return YES;
    if (guide && [identifier isEqual:@"close"]) {
        [self.keyWindow performClose:nil];
        return YES;
    }
    if ([identifier isEqual:@"prevAlt"]) identifier = @"prev";
    if ([identifier isEqual:@"nextAlt"]) identifier = @"next";
    if (window.ignoresMouseEvents && ![@[@"borderless", @"stealth", @"reveal", @"opaque",
          @"focus", @"new", @"close", @"guide"] containsObject:identifier]) return YES;
    NSMenuItem *item = controller.shortcutItems[identifier];
    if (!item || ![controller validateMenuItem:item]) return NO;
    [self sendAction:item.action to:item.target from:item];
    return YES;
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = FPShortcutApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) FPApplication *controller = [FPApplication new];
        app.delegate = controller;
        [app run];
    }
    return 0;
}
