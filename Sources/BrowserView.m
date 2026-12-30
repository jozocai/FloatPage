#import "BrowserView.h"
#import "Behavior.h"
#import "Shortcuts.h"

static NSColor *Accent(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL dark = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                     isEqual:NSAppearanceNameDarkAqua];
        return dark ? [NSColor colorWithSRGBRed:0.28 green:0.85 blue:0.77 alpha:1]
                    : [NSColor colorWithSRGBRed:0.01 green:0.47 blue:0.45 alpha:1];
    }];
}

static NSImage *Symbol(NSString *name, NSString *label) {
    NSImage *icon = [NSImage imageWithSystemSymbolName:name accessibilityDescription:label];
    return [icon imageWithSymbolConfiguration:
            [NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightMedium]];
}

// A quiet hover background plus a persistent, distinct active state.
@interface FPToolButton : NSButton
@property(nonatomic) BOOL active;
@property(nonatomic) BOOL hovered;
@property(nonatomic, strong) NSTrackingArea *hoverArea;
@end

@implementation FPToolButton
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_hoverArea) [self removeTrackingArea:_hoverArea];
    _hoverArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                              options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect
                                                owner:self userInfo:nil];
    [self addTrackingArea:_hoverArea];
}
- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; self.needsDisplay = YES; }
- (void)drawRect:(NSRect)rect {
    if (_active || (_hovered && self.enabled)) {
        NSColor *fill = _active ? [Accent() colorWithAlphaComponent:_hovered ? 0.24 : 0.14]
                                : [NSColor.labelColor colorWithAlphaComponent:0.08];
        [fill setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 1) xRadius:7 yRadius:7] fill];
    }
    [super drawRect:rect];
}
@end

static void SetHint(NSButton *button, NSString *tip) {
    button.toolTip = tip;
    button.accessibilityLabel = tip;
}

static FPToolButton *Button(NSString *image, NSString *tip) {
    FPToolButton *button = [[FPToolButton alloc] initWithFrame:NSZeroRect];
    button.title = @"";
    button.bordered = NO;
    button.image = image ? Symbol(image, tip) : nil;
    button.imagePosition = image ? NSImageOnly : NSNoImage;
    SetHint(button, tip);
    button.contentTintColor = NSColor.labelColor;
    return button;
}

static void SetToggle(NSButton *button, BOOL on, NSString *image, NSString *tip) {
    ((FPToolButton *)button).active = on;
    button.contentTintColor = on ? Accent() : NSColor.labelColor;
    if (image) button.image = Symbol(image, tip);
    SetHint(button, tip);
    button.needsDisplay = YES;
}

@interface FPBrowserView ()
@property(nonatomic, copy) NSArray<NSView *> *controls;
@property(nonatomic, strong) NSImageView *opacityIcon;
@property(nonatomic, strong) NSTextField *percent;
@property(nonatomic, strong) NSTextField *notice;
@property(nonatomic, strong) NSTimer *noticeTimer;
@property(nonatomic, copy) NSString *proxyEndpoint;
@property(nonatomic) CGFloat progress;
@end

@implementation FPBrowserView
- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frame webView:(WKWebView *)web {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    // AppKit 14+ may ask us to redraw outside our frame. Keep the browser
    // background and webpage confined to the area below the tab row.
    self.clipsToBounds = YES;
    _web = web;
    _backButton = Button(@"chevron.left", nil);
    _forwardButton = Button(@"chevron.right", nil);
    _reloadButton = Button(@"arrow.clockwise", nil);
    _homeButton = Button(@"house", nil);
    _address = [NSTextField textFieldWithString:@""];
    _address.bezelStyle = NSTextFieldRoundedBezel;
    _address.placeholderString = @"搜索或输入网址";
    _address.accessibilityLabel = @"地址栏";
    _address.usesSingleLineMode = YES;
    _address.lineBreakMode = NSLineBreakByTruncatingTail;
    _address.font = [NSFont systemFontOfSize:13];
    _address.cell.scrollable = YES;
    _address.cell.sendsActionOnEndEditing = NO;

    _stealthButton = Button(@"eye.slash", nil);
    _device = [NSSegmentedControl segmentedControlWithLabels:@[@"Mac", @"iPhone"]
                                               trackingMode:NSSegmentSwitchTrackingSelectOne
                                                     target:nil action:NULL];
    _device.controlSize = NSControlSizeSmall;
    _device.segmentStyle = NSSegmentStyleRounded;
    _device.segmentDistribution = NSSegmentDistributionFill;
    _device.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    _device.selectedSegmentBezelColor = Accent();
    _device.selectedSegment = 0;
    _device.accessibilityLabel = @"浏览设备";
    _proxyButton = Button(nil, @"Proxy");
    _proxyButton.bezelStyle = NSBezelStyleSmallSquare;
    _proxyButton.title = @"Proxy";
    _proxyButton.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightSemibold];
    _borderlessButton = Button(@"rectangle.dashed", nil);
    _moreButton = Button(@"ellipsis.circle", @"更多设置");
    _opacityIcon = [NSImageView imageViewWithImage:Symbol(@"circle.lefthalf.filled", @"不透明度")];
    _opacityIcon.contentTintColor = NSColor.secondaryLabelColor;
    _opacityIcon.toolTip = @"拖动滑块调整整个窗口的不透明度";
    _slider = [NSSlider sliderWithValue:100 minValue:FPMinOpacity maxValue:100 target:nil action:NULL];
    _slider.continuous = YES;
    _slider.controlSize = NSControlSizeSmall;
    _slider.trackFillColor = Accent();
    _slider.accessibilityLabel = @"窗口不透明度";
    _percent = [NSTextField labelWithString:@"100%"];
    _percent.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium];
    _percent.textColor = NSColor.secondaryLabelColor;
    _percent.alignment = NSTextAlignmentRight;

    _notice = [NSTextField wrappingLabelWithString:@""];
    _notice.drawsBackground = YES;
    _notice.backgroundColor = NSColor.controlBackgroundColor;
    _notice.alignment = NSTextAlignmentCenter;
    _notice.font = [NSFont systemFontOfSize:12];
    _notice.maximumNumberOfLines = 2;
    _notice.hidden = YES;
    _controls = @[_backButton, _forwardButton, _reloadButton, _address, _homeButton,
                  _stealthButton, _device, _proxyButton, _borderlessButton,
                  _opacityIcon, _slider, _percent, _moreButton];
    [self addSubview:_web];
    for (NSView *v in _controls) [self addSubview:v];
    [self addSubview:_notice];
    [self refreshShortcutHints];
    [self positionControls];
    return self;
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [self positionControls];
    self.needsDisplay = YES;
}

- (void)setBarsHidden:(BOOL)barsHidden {
    _barsHidden = barsHidden;
    for (NSView *v in _controls) v.hidden = barsHidden;
    [self positionControls];
    self.needsDisplay = YES;
}

- (void)positionControls {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat y = h - FPControlsHeight;
    CGFloat noticeTop = _barsHidden ? FPHandleTop + FPHandleHeight + 2 : FPNavigationHeight;
    _notice.frame = NSMakeRect(0, noticeTop, w, 36);
    if (_barsHidden) {
        _web.frame = self.bounds;
        return;
    }
    _backButton.frame = NSMakeRect(7, 6, 29, 29);
    _forwardButton.frame = NSMakeRect(36, 6, 29, 29);
    _reloadButton.frame = NSMakeRect(65, 6, 29, 29);
    _address.frame = NSMakeRect(99, 8, w - 141, 25);
    _homeButton.frame = NSMakeRect(w - 37, 6, 29, 29);
    _web.frame = NSMakeRect(0, FPNavigationHeight, w, y - FPNavigationHeight);
    // Group the toggles on the left and the opacity controls on the right.
    // At 360 pt both groups still fit, including a 65 pt slider and its value.
    CGFloat room = FPClamp((w - FPMinWidth) / 90, 0, 1);
    CGFloat inset = 6 + floor(3 * room);
    CGFloat gap = 3 + floor(3 * room);
    CGFloat icon = 28 + floor(2 * room);
    _stealthButton.frame = NSMakeRect(inset, y + 7, icon, 30);
    _device.frame = NSMakeRect(NSMaxX(_stealthButton.frame) + gap, y + 10, 98 + floor(14 * room), 24);
    _proxyButton.frame = NSMakeRect(NSMaxX(_device.frame) + gap, y + 8, 44 + floor(6 * room), 28);
    _borderlessButton.frame = NSMakeRect(NSMaxX(_proxyButton.frame) + gap, y + 7, icon, 30);

    _moreButton.frame = NSMakeRect(w - inset - icon, y + 7, icon, 30);
    _percent.frame = NSMakeRect(NSMinX(_moreButton.frame) - gap - 36, y + 14, 36, 16);
    CGFloat sliderWidth = 65 + floor(25 * room);
    CGFloat sliderLeft = NSMinX(_percent.frame) - 2 - sliderWidth;
    _slider.frame = NSMakeRect(sliderLeft, y + 11, sliderWidth, 22);
    // Keep the decorative icon out of the row until the controls are full size.
    _opacityIcon.hidden = room < 1 || sliderLeft - NSMaxX(_borderlessButton.frame) < 28;
    if (!_opacityIcon.hidden) _opacityIcon.frame = NSMakeRect(sliderLeft - 22, y + 12, 18, 20);
}

- (void)drawRect:(NSRect)rect {
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(NSIntersectionRect(rect, self.bounds));
    if (_barsHidden) return;
    CGFloat w = self.bounds.size.width;
    [NSColor.separatorColor setFill];
    NSRectFill(NSMakeRect(0, FPNavigationHeight - 1, w, 1));
    NSRectFill(NSMakeRect(0, self.bounds.size.height - FPControlsHeight, w, 1));
    if (_progress > 0) {
        [Accent() setFill];
        NSRectFill(NSMakeRect(0, FPNavigationHeight - 2, w * _progress, 2));
    }
}

- (void)updateStealthButton:(BOOL)stealth {
    SetToggle(_stealthButton, stealth, stealth ? @"eye.slash.fill" : @"eye.slash",
              FPKeyHint(stealth ? @"退出置顶隐身" : @"置顶并在鼠标移出时隐藏", @"stealth"));
}

- (void)refreshShortcutHints {
    SetHint(_backButton, FPKeyHint(@"后退", @"back"));
    SetHint(_forwardButton, FPKeyHint(@"前进", @"forward"));
    SetHint(_homeButton, FPKeyHint(@"回到开始页", @"home"));
    SetHint(_borderlessButton, FPKeyHint(@"进入无边框模式", @"borderless"));
    _address.toolTip = FPKeyHint(@"搜索或输入网址", @"focus");
    [_device setToolTip:FPKeyHint(@"使用 Mac 桌面模式", @"desktop") forSegment:0];
    [_device setToolTip:FPKeyHint(@"使用 iPhone 模式", @"phone") forSegment:1];
    [self updateStealthButton:((FPToolButton *)_stealthButton).active];
    if (_proxyEndpoint) [self updateProxy:((FPToolButton *)_proxyButton).active
                               supported:_proxyButton.enabled endpoint:_proxyEndpoint];
    [self updateNavigation];
}

- (void)updateStealth:(BOOL)stealth mobile:(BOOL)mobile proxyName:(NSString *)proxyName {
    [self updateStealthButton:stealth];
    _device.selectedSegment = mobile ? 1 : 0;
    _moreButton.toolTip = [NSString stringWithFormat:@"更多设置 · %@ · %@",
                           mobile ? @"iPhone" : @"Mac", proxyName];
}

- (void)updateProxy:(BOOL)enabled supported:(BOOL)supported endpoint:(NSString *)endpoint {
    _proxyEndpoint = [endpoint copy];
    _proxyButton.enabled = supported;
    NSString *action = enabled ? @"Proxy 已开启，点击恢复跟随系统" : @"Proxy 已关闭，点击开启";
    NSString *tip = supported ? [NSString stringWithFormat:@"%@\n%@\n右键编辑地址与端口",
                                 FPKeyHint(action, @"proxy"), endpoint]
                              : @"Proxy 需要 macOS 14 或更高版本";
    SetToggle(_proxyButton, supported && enabled, nil, tip);
}

- (void)updateOpacity:(NSInteger)opacity {
    if (_slider.integerValue != opacity) _slider.integerValue = opacity;
    _percent.stringValue = [NSString stringWithFormat:@"%ld%%", (long)opacity];
    _slider.toolTip = [@"窗口不透明度  " stringByAppendingString:_percent.stringValue];
}

- (void)updateNavigation {
    _backButton.enabled = _web.canGoBack;
    _forwardButton.enabled = _web.canGoForward;
    NSString *tip = FPKeyHint(_web.loading ? @"停止载入" : @"重新载入", @"reload");
    _reloadButton.image = Symbol(_web.loading ? @"xmark" : @"arrow.clockwise", tip);
    SetHint(_reloadButton, tip);
    _progress = _web.loading ? MAX(0.04, _web.estimatedProgress) : 0;
    self.needsDisplay = YES;
}

- (void)showNotice:(NSString *)text {
    [_noticeTimer invalidate];
    _noticeTimer = nil;
    _notice.stringValue = text ?: @"";
    _notice.hidden = !text.length;
    if (text.length) {
        __weak typeof(self) weakSelf = self;
        _noticeTimer = [NSTimer scheduledTimerWithTimeInterval:3.5 repeats:NO block:^(NSTimer *timer) {
            weakSelf.notice.hidden = YES;
        }];
    }
}
@end
