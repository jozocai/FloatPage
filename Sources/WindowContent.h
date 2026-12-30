#pragma once
#import "BrowserView.h"
#import "TabBar.h"

// A permanent window-level tab row shared by all browsers.
@interface FPWindowContent : NSView
@property(nonatomic, strong, readonly) FPTabBar *tabBar;
- (void)displayBrowser:(FPBrowserView *)view barsHidden:(BOOL)hidden;
@end
