#pragma once
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>

@interface FPBrowserView : NSView
@property(nonatomic, strong, readonly) WKWebView *web;
@property(nonatomic, strong, readonly) NSTextField *address;
@property(nonatomic, strong, readonly) NSButton *backButton, *forwardButton, *reloadButton;
@property(nonatomic, strong, readonly) NSButton *moreButton, *stealthButton, *homeButton;
@property(nonatomic, strong, readonly) NSSegmentedControl *device;
@property(nonatomic, strong, readonly) NSButton *clashButton, *borderlessButton;
@property(nonatomic, strong, readonly) NSSlider *slider;
@property(nonatomic) BOOL barsHidden;
- (instancetype)initWithFrame:(NSRect)frame webView:(WKWebView *)web;
- (void)updateStealth:(BOOL)stealth mobile:(BOOL)mobile proxyName:(NSString *)proxyName;
- (void)updateClash:(BOOL)enabled supported:(BOOL)supported;
- (void)refreshShortcutHints;
- (void)updateOpacity:(NSInteger)opacity;
- (void)updateNavigation;
- (void)showNotice:(NSString *)text;
@end
