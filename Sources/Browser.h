#pragma once
#import "BrowserView.h"

@class FPBrowser;
@protocol FPBrowserDelegate <NSObject>
- (void)browserTitleChanged:(FPBrowser *)browser;
- (void)browser:(FPBrowser *)browser openRequestInTab:(NSURLRequest *)request;
- (WKWebView *)browser:(FPBrowser *)browser createTabWithConfiguration:(WKWebViewConfiguration *)configuration;
- (void)browserRequestedFreshSession:(FPBrowser *)browser;
- (void)browserRequestedEditFavorites:(FPBrowser *)browser;
- (void)browserRequestedClose:(FPBrowser *)browser;
@end

// Each tab owns its own web view, back/forward list and address editor.
@interface FPBrowser : NSObject
@property(nonatomic, readonly, strong) FPBrowserView *view;
@property(nonatomic, readonly, strong) WKWebsiteDataStore *store;
@property(nonatomic, weak) id<FPBrowserDelegate> delegate;
@property(nonatomic, readonly) BOOL mobile;
@property(nonatomic, readonly) NSString *tabTitle;
@property(nonatomic, copy) NSString *proxyHint;
- (instancetype)initWithMobile:(BOOL)mobile configuration:(WKWebViewConfiguration *)configuration;
- (void)switchToMobile:(BOOL)mobile;
- (void)refreshShortcutHints;
- (void)refreshFavorites;
- (void)reloadAfterSettingsChange;
- (void)focusAddress:(id)sender;
- (void)goHome:(id)sender;
- (void)goBack:(id)sender;
- (void)goForward:(id)sender;
- (void)reload:(id)sender;
- (void)shutdown;
@end
