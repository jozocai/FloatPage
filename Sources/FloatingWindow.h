#pragma once
#import <AppKit/AppKit.h>

@interface FPFloatingWindow : NSWindow
@property(nonatomic) BOOL stealth;
@property(nonatomic) BOOL barsHidden;
@property(nonatomic) BOOL trackingSettings;
@property(nonatomic) NSInteger opacityPercent;
- (void)applyVisibility;
- (void)syncTitleBar;
- (void)changeWidth:(CGFloat)width;
@end
