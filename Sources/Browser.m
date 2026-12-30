#import "Browser.h"
#import "Address.h"
#import "Favorites.h"
#import "Behavior.h"
#import "RedirectGuard.h"
#import "Shortcuts.h"

static NSString *const PhoneAgent =
    @"Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 "
     "(KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1";

static NSString *ReloadInstruction(void) {
    NSString *key = FPKeyLabel(@"reload");
    return key.length ? [NSString stringWithFormat:@"按 %@ ", key] : @"点击刷新按钮";
}

static void *PageContext = &PageContext;
static NSArray<NSString *> *ObservedKeys(void) {
    return @[@"URL", @"title", @"canGoBack", @"canGoForward", @"loading", @"estimatedProgress"];
}

@interface FPBrowser () <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, NSTextFieldDelegate>
@property(nonatomic, strong) NSURL *startURL;
@property(nonatomic, strong) NSURL *pausePage;
@property(nonatomic, strong) NSURL *originalGET;
@property(nonatomic, strong) NSMapTable<WKBackForwardListItem *, NSURL *> *recoveryTargets;
@property(nonatomic) BOOL redirectsPaused;
@property(nonatomic) BOOL closed;
@property(nonatomic, strong) NSURL *retryURL;
@property(nonatomic) BOOL pendingGET;
@property(nonatomic) BOOL committedGET;
@property(nonatomic, weak) WKNavigation *activeNavigation;
@property(nonatomic, weak) WKNavigation *refreshAfterNavigation;
@property(nonatomic, strong) WKUserContentController *bridge;
@end

@implementation FPBrowser {
    FPRedirectGuard _redirects;
}

- (instancetype)initWithMobile:(BOOL)mobile configuration:(WKWebViewConfiguration *)configuration {
    self = [super init];
    if (!self) return nil;
    _mobile = mobile;
    _recoveryTargets = [NSMapTable weakToStrongObjectsMapTable];
    _pausePage = [NSBundle.mainBundle URLForResource:@"Redirect" withExtension:@"html"];
    _startURL = [NSBundle.mainBundle URLForResource:@"Start" withExtension:@"html"];
    WKWebViewConfiguration *config = configuration ?: [WKWebViewConfiguration new];
    if (!configuration) config.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
    _store = config.websiteDataStore;
    // Popup configurations can inherit the opener's message handlers.
    config.userContentController = [WKUserContentController new];
    config.applicationNameForUserAgent = @"Version/18.5 Safari/605.1.15";
    config.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    _bridge = config.userContentController;
    [_bridge addScriptMessageHandler:self name:@"openAddress"];
    [_bridge addScriptMessageHandler:self name:@"editFavorites"];
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    web.navigationDelegate = self;
    web.UIDelegate = self;
    web.allowsBackForwardNavigationGestures = YES;
    web.customUserAgent = mobile ? PhoneAgent : nil;
    NSRect frame = NSMakeRect(0, 0, mobile ? FPPhoneWidth : FPDesktopWidth, FPDefaultHeight);
    _view = [[FPBrowserView alloc] initWithFrame:frame webView:web];
    _view.address.delegate = self;
    _view.address.target = self;
    _view.address.action = @selector(submit:);
    _view.backButton.target = self;
    _view.backButton.action = @selector(goBack:);
    _view.forwardButton.target = self;
    _view.forwardButton.action = @selector(goForward:);
    _view.reloadButton.target = self;
    _view.reloadButton.action = @selector(reload:);
    _view.homeButton.target = self;
    _view.homeButton.action = @selector(goHome:);
    for (NSString *key in ObservedKeys()) {
        [web addObserver:self forKeyPath:key options:0 context:PageContext];
    }
    return self;
}

- (void)shutdown {
    _closed = YES;
    _delegate = nil;
    WKWebView *web = _view.web;
    web.navigationDelegate = nil;
    web.UIDelegate = nil;
    for (NSString *key in ObservedKeys()) {
        [web removeObserver:self forKeyPath:key context:PageContext];
    }
    [_bridge removeScriptMessageHandlerForName:@"openAddress"];
    [_bridge removeScriptMessageHandlerForName:@"editFavorites"];
    [web stopLoading];
}

- (void)switchToMobile:(BOOL)mobile {
    if (_mobile == mobile) return;
    _mobile = mobile;
    _view.web.customUserAgent = mobile ? PhoneAgent : nil;
    [self reloadAfterSettingsChange];
}

- (void)updateLocalShortcutHint {
    NSURL *url = _view.web.URL;
    BOOL start = [_startURL isEqual:url];
    if (_closed || !url.isFileURL || (!start && ![_pausePage isEqual:url])) return;

    NSString *hint = start ? FPKeyHint(@"置顶隐身", @"stealth")
                           : [ReloadInstruction() stringByAppendingString:@"重试原地址。"];
    // Navigation can change after the native URL check. Verify the document
    // again in WebKit and pass the label as data, never as JavaScript source.
    [_view.web callAsyncJavaScript:
        @"if (location.protocol !== 'file:' || location.href !== expectedURL) return;"
         "const node = document.getElementById(elementID);"
         "if (node) node.textContent = hint;"
        arguments:@{@"expectedURL":url.absoluteString, @"elementID":start ? @"stealthKey" : @"reloadKey",
                    @"hint":hint}
        inFrame:nil inContentWorld:WKContentWorld.defaultClientWorld completionHandler:nil];
}

- (void)refreshShortcutHints {
    [_view refreshShortcutHints];
    [self updateLocalShortcutHint];
}

- (void)refreshFavorites {
    if (_closed || ![_startURL isEqual:_view.web.URL]) return;
    // A navigation may commit after the URL check. Never give another page
    // the user's saved sites, or interpolate user input into script source.
    [_view.web callAsyncJavaScript:
        @"if (location.protocol === 'file:' && location.href === expectedURL && "
         "typeof window.setFavorites === 'function') window.setFavorites(sites);"
        arguments:@{@"expectedURL":_startURL.absoluteString, @"sites":FPFavorites()}
        inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}

- (void)reloadAfterSettingsChange {
    if (_redirectsPaused) return; // Stay on the recovery page until the user retries.
    WKWebView *web = _view.web;
    if (_retryURL) {
        [web loadRequest:[NSURLRequest requestWithURL:_retryURL]];
    } else if (web.loading && _pendingGET) {
        // One refresh at most. A different navigation or a form submission
        // must never be reloaded because an earlier request was in progress.
        _refreshAfterNavigation = _activeNavigation;
    } else if (FPIsWebURL(web.URL) && _committedGET && !web.loading) {
        [web reloadFromOrigin];
    }
}

- (NSString *)tabTitle {
    WKWebView *web = _view.web;
    NSString *title = FPIsWebURL(web.URL) ? (web.title.length ? web.title : web.URL.host) : @"新标签页";
    if (_redirectsPaused) title = @"小红书跳转已暂停";
    return _store.persistent ? title : [@"临时 · " stringByAppendingString:title];
}

- (void)updateLocation {
    WKWebView *web = _view.web;
    [_delegate browserTitleChanged:self];
    if (!_view.address.currentEditor) {
        _view.address.stringValue = FPIsWebURL(web.URL) ? web.URL.absoluteString : @"";
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                       change:(NSDictionary *)change context:(void *)context {
    if (context != PageContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    if ([keyPath isEqual:@"URL"] || [keyPath isEqual:@"title"]) [self updateLocation];
    [_view updateNavigation];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
    // On Return the field's action still needs the newly committed text.
    if ([note.userInfo[@"NSTextMovement"] integerValue] != NSReturnTextMovement) {
        [self updateLocation];
    }
}

- (void)focusAddress:(id)sender {
    [_view.window makeFirstResponder:_view.address];
    [_view.address selectText:nil];
}

- (void)submit:(NSTextField *)field { [self navigate:field.stringValue]; }

- (void)navigate:(NSString *)text {
    NSURL *url = FPAddress(text);
    if (!url) {
        [_view showNotice:@"请输入有效的 HTTP 或 HTTPS 网址，或输入搜索词。"];
        return;
    }
    [self resetRedirects];
    [_view.window makeFirstResponder:_view.web];
    _view.address.stringValue = url.absoluteString;
    [_view.web loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)goHome:(id)sender {
    [self resetRedirects];
    [_view.window makeFirstResponder:_view.web];
    if (_startURL) [_view.web loadFileURL:_startURL allowingReadAccessToURL:_startURL];
    else [_view showNotice:@"找不到开始页，请在地址栏输入网址。"];
}
- (void)goBack:(id)sender {
    if (_view.web.canGoBack) { [self resetRedirects]; [_view.web goBack]; }
}
- (void)goForward:(id)sender {
    if (_view.web.canGoForward) { [self resetRedirects]; [_view.web goForward]; }
}
- (void)reload:(id)sender {
    if (_view.web.loading) { [_view.web stopLoading]; return; }
    NSURL *retry = _redirectsPaused ? _originalGET : _retryURL;
    BOOL paused = _redirectsPaused;
    [self resetRedirects];
    if (retry) [_view.web loadRequest:[NSURLRequest requestWithURL:retry]];
    else if (paused || !_view.web.URL) [self goHome:nil];
    else [_view.web reload];
}

#pragma mark - Per-tab redirect protection

- (void)resetRedirects {
    FPResetRedirects(&_redirects);
    _originalGET = nil;
    _redirectsPaused = NO;
}

- (void)pauseRedirects {
    if (_redirectsPaused) return;
    _redirectsPaused = YES;
    _retryURL = nil;
    // Leave the navigation delegate callback before starting a local load.
    // Replacing the previous document also stops its JavaScript timers.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.closed || !self.redirectsPaused) return;
        WKWebView *web = self.view.web;
        [web stopLoading];
        if (self.pausePage) {
            [web loadFileURL:self.pausePage allowingReadAccessToURL:self.pausePage];
        } else {
            [self goHome:nil];
        }
    });
}

- (BOOL)shouldPauseURL:(NSURL *)url method:(NSString *)method {
    if (!FPIsWebURL(url)) return NO;
    const char *host = url.host.UTF8String;
    if (!FPIsRedSite(host)) {
        if (!_redirectsPaused) [self resetRedirects];
        return NO;
    }
    if (_redirectsPaused) return YES;
    if (!_originalGET && [method.uppercaseString isEqual:@"GET"] && !url.user && !url.password) {
        _originalGET = url;
    }
    if (!FPShouldBlockRedirect(&_redirects, host, NSProcessInfo.processInfo.systemUptime)) return NO;
    [self pauseRedirects];
    return YES;
}

- (void)webView:(WKWebView *)webView didReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation {
    if ([self shouldPauseURL:webView.URL method:nil]) [webView stopLoading];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)response
decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    BOOL pause = response.forMainFrame && [self shouldPauseURL:response.response.URL method:nil];
    decisionHandler(pause ? WKNavigationResponsePolicyCancel : WKNavigationResponsePolicyAllow);
}

#pragma mark - Navigation

// Only a message from the bundled, top-level start page can use these actions.
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (_closed || message.webView != _view.web || !message.frameInfo.mainFrame ||
        ![_startURL isEqual:message.webView.URL] || ![message.frameInfo.securityOrigin.protocol isEqual:@"file"] ||
        ![message.body isKindOfClass:NSString.class]) return;
    if ([message.name isEqual:@"openAddress"]) {
        [self navigate:message.body];
    } else if ([message.name isEqual:@"editFavorites"] && [message.body isEqual:@"edit"]) {
        // Run the modal editor outside the WebKit message callback.
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self.closed && [self.startURL isEqual:self.view.web.URL])
                [self.delegate browserRequestedEditFavorites:self];
        });
    }
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action
    preferences:(WKWebpagePreferences *)preferences
decisionHandler:(void (^)(WKNavigationActionPolicy, WKWebpagePreferences *))decisionHandler {
    NSURL *url = action.request.URL;
    BOOL top = !action.targetFrame || action.targetFrame.mainFrame;
    BOOL recoveryLink = action.navigationType == WKNavigationTypeLinkActivated &&
                        action.sourceFrame.mainFrame &&
                        [action.sourceFrame.securityOrigin.protocol isEqual:@"file"] &&
                        ([_pausePage isEqual:webView.URL] || [_pausePage isEqual:action.sourceFrame.request.URL]);
    if (recoveryLink && [url.absoluteString isEqual:@"floatpage://fresh-xhs"]) {
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
        [_delegate browserRequestedFreshSession:self];
        return;
    }
    if (action.navigationType == WKNavigationTypeFormResubmitted) {
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
        [_view showNotice:@"已阻止重复提交。如需再次提交，请返回原表单。"];
        return;
    }
    if (action.navigationType == WKNavigationTypeLinkActivated &&
        (action.modifierFlags & NSEventModifierFlagCommand) && FPIsWebURL(url)) {
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
        [_delegate browser:self openRequestInTab:action.request];
        return;
    }
    if (action.targetFrame.mainFrame) {
        BOOL click = action.navigationType == WKNavigationTypeLinkActivated && action.buttonNumber >= 0;
        if (recoveryLink || (click && !_redirectsPaused) || action.navigationType == WKNavigationTypeBackForward ||
            action.navigationType == WKNavigationTypeReload) [self resetRedirects];
        if ([self shouldPauseURL:url method:action.request.HTTPMethod]) {
            decisionHandler(WKNavigationActionPolicyCancel, preferences);
            return;
        }
    }
    BOOL allowed = FPIsWebURL(url) || [_startURL isEqual:url] || [_pausePage isEqual:url] ||
                   [url.absoluteString isEqual:@"about:blank"] ||
                   (!top && [@[@"about", @"blob", @"data"] containsObject:url.scheme.lowercaseString ?: @""]);
    if (allowed && action.targetFrame.mainFrame) {
        _pendingGET = [action.request.HTTPMethod.uppercaseString isEqual:@"GET"];
    }
    if (top) {
        preferences.preferredContentMode = _mobile ? WKContentModeMobile : WKContentModeDesktop;
        if (!allowed) [_view showNotice:@"浮页仅打开 HTTP 和 HTTPS 网页。"];
    }
    decisionHandler(allowed ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel, preferences);
}

// WebKit loads the original request in the returned tab, preserving POST
// bodies and the relationship with the opener for login popups.
- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
   forNavigationAction:(WKNavigationAction *)action windowFeatures:(WKWindowFeatures *)features {
    if (action.targetFrame || !_view.window) return nil;
    NSURL *url = action.request.URL;
    if (!FPIsWebURL(url) && ![url.absoluteString isEqual:@"about:blank"]) return nil;
    return [_delegate browser:self createTabWithConfiguration:configuration];
}

- (void)webViewDidClose:(WKWebView *)webView {
    [_delegate browserRequestedClose:self];
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    _activeNavigation = navigation;
    _retryURL = nil;
    [_view showNotice:nil];
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    _committedGET = _pendingGET;
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self updateLocalShortcutHint];
    [self refreshFavorites];
    if ([_pausePage isEqual:webView.URL]) {
        // Back/forward can revisit several different local pause pages.
        WKBackForwardListItem *item = webView.backForwardList.currentItem;
        if (_redirectsPaused && _originalGET && item) [_recoveryTargets setObject:_originalGET forKey:item];
        else if (item) _originalGET = [_recoveryTargets objectForKey:item];
        _redirectsPaused = YES;
    }
    [self updateLocation];
    [_view updateNavigation];
    if (navigation && _refreshAfterNavigation == navigation) {
        _refreshAfterNavigation = nil;
        if (_committedGET && !_redirectsPaused && FPIsWebURL(webView.URL)) [webView reloadFromOrigin];
    }
}

- (void)navigationFailed:(NSError *)error {
    if ([error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorCancelled) return;
    // WebKit signals a deliberate policy cancellation with this error, too.
    if ([error.domain isEqual:@"WebKitErrorDomain"] && error.code == 102) return;
    if (_redirectsPaused) return;
    NSURL *failed = error.userInfo[NSURLErrorFailingURLErrorKey];
    if ([error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorHTTPTooManyRedirects &&
        _redirects.count && FPIsRedSite((failed ?: _originalGET).host.UTF8String)) {
        [self pauseRedirects];
        return;
    }
    _retryURL = (_pendingGET && FPIsWebURL(failed)) ? failed : nil;
    [self updateLocation];
    NSString *host = failed.host ?: @"网页";
    NSString *hint = _proxyHint.length ? [@"请检查代理  " stringByAppendingString:_proxyHint]
                                       : error.localizedDescription;
    NSString *retry = _retryURL ? [NSString stringWithFormat:@"，可%@重试", ReloadInstruction()] : @"";
    [_view showNotice:[NSString stringWithFormat:@"%@ 加载失败%@。\n%@", host, retry, hint]];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self navigationFailed:error];
}
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self navigationFailed:error];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    [_view showNotice:[NSString stringWithFormat:@"页面进程已结束，%@重新载入。", ReloadInstruction()]];
}

- (BOOL)canPresentDialog {
    NSWindow *window = _view.window;
    return window.visible && !window.miniaturized && !window.ignoresMouseEvents &&
           window.alphaValue > 0 && !window.attachedSheet;
}

- (NSAlert *)dialog:(NSString *)message frame:(WKFrameInfo *)frame cancel:(BOOL)cancel {
    NSAlert *dialog = [NSAlert new];
    dialog.messageText = frame.securityOrigin.host.length ? frame.securityOrigin.host : @"网页提示";
    dialog.informativeText = message ?: @"";
    [dialog addButtonWithTitle:@"确定"];
    if (cancel) [dialog addButtonWithTitle:@"取消"];
    return dialog;
}
- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message
 initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))done {
    if (![self canPresentDialog]) { done(); return; }
    NSAlert *dialog = [self dialog:message frame:frame cancel:NO];
    [dialog beginSheetModalForWindow:_view.window completionHandler:^(NSModalResponse result) { done(); }];
}
- (void)webView:(WKWebView *)webView runJavaScriptConfirmPanelWithMessage:(NSString *)message
 initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(BOOL))done {
    if (![self canPresentDialog]) { done(NO); return; }
    NSAlert *dialog = [self dialog:message frame:frame cancel:YES];
    [dialog beginSheetModalForWindow:_view.window completionHandler:^(NSModalResponse result) {
        done(result == NSAlertFirstButtonReturn);
    }];
}
- (void)webView:(WKWebView *)webView runJavaScriptTextInputPanelWithPrompt:(NSString *)prompt
    defaultText:(NSString *)text initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(NSString *))done {
    if (![self canPresentDialog]) { done(nil); return; }
    NSAlert *dialog = [self dialog:prompt frame:frame cancel:YES];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 240, 24)];
    field.stringValue = text ?: @"";
    dialog.accessoryView = field;
    dialog.window.initialFirstResponder = field;
    [dialog beginSheetModalForWindow:_view.window completionHandler:^(NSModalResponse result) {
        done(result == NSAlertFirstButtonReturn ? field.stringValue : nil);
    }];
}
@end
