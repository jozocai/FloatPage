#import "FloatingWindow.h"
#import "Behavior.h"

@interface FPFloatingWindow ()
@property(nonatomic, strong) NSTimer *mouseTimer;
@property(nonatomic, strong) id keyMonitor;
@property(nonatomic) BOOL concealed;
@end

@implementation FPFloatingWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }

- (void)setBarsHidden:(BOOL)hidden {
    if (hidden == _barsHidden) return;
    _barsHidden = hidden;
    [self syncTitleBar];
}

- (void)syncTitleBar {
    // Let AppKit own the frame in full screen and Split View. Only the
    // browser controls change until windowDidExitFullScreen: runs.
    if (self.styleMask & NSWindowStyleMaskFullScreen) return;
    BOOL titled = (self.styleMask & NSWindowStyleMaskTitled) != 0;
    if (titled == !_barsHidden) return;
    BOOL wasKey = self.keyWindow;
    NSRect frame = self.frame;
    self.styleMask = _barsHidden ? NSWindowStyleMaskResizable | NSWindowStyleMaskBorderless
                                 : NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                   NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
    if (!_barsHidden) self.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    self.contentMinSize = NSMakeSize(FPMinWidth, FPMinHeight);
    [self setFrame:frame display:YES];
    if (wasKey && !self.keyWindow && self.visible && NSApp.active) [self makeKeyWindow];
    [self applyVisibility];
}

- (void)setOpacityPercent:(NSInteger)value {
    _opacityPercent = FPOpacity(value);
    [self applyVisibility];
}

- (void)setStealth:(BOOL)stealth {
    _stealth = stealth;
    self.level = stealth ? NSFloatingWindowLevel : NSNormalWindowLevel;
    self.collectionBehavior = stealth ? (NSWindowCollectionBehaviorCanJoinAllSpaces |
                                          NSWindowCollectionBehaviorFullScreenAuxiliary)
                                      : NSWindowCollectionBehaviorDefault;
    [_mouseTimer invalidate];
    _mouseTimer = nil;
    if (_keyMonitor) {
        [NSEvent removeMonitor:_keyMonitor];
        _keyMonitor = nil;
    }
    if (stealth) {
        // Tracking areas stop receiving events on a fully transparent window.
        // Query only the cursor position, without a system-wide input hook.
        __weak typeof(self) weakSelf = self;
        _mouseTimer = [NSTimer timerWithTimeInterval:1.0/30 repeats:YES block:^(NSTimer *timer) {
            [weakSelf applyVisibility];
        }];
        _mouseTimer.tolerance = 0.005;
        [NSRunLoop.mainRunLoop addTimer:_mouseTimer forMode:NSRunLoopCommonModes];
        // Filter in this app only, before Edit menu shortcuts reach the page
        // or its sheet. The app already handled configured shortcuts.
        _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
            handler:^NSEvent *(NSEvent *event) {
                FPFloatingWindow *window = weakSelf;
                if (!window.concealed || (event.window && event.window != window &&
                                          event.window != window.attachedSheet)) return event;
                NSString *key = event.charactersIgnoringModifiers.lowercaseString;
                if ((event.modifierFlags & NSEventModifierFlagCommand) && key.length == 1 &&
                    [@"hqm" containsString:key]) return event;
                return nil;
            }];
    }
    [self applyVisibility];
}

- (void)applyVisibility {
    NSPoint mouse = NSEvent.mouseLocation;
    NSWindow *sheet = self.attachedSheet;
    BOOL inside = NSPointInRect(mouse, self.frame) || (sheet && NSPointInRect(mouse, sheet.frame));
    BOOL dragging = _trackingSettings || self.inLiveResize || NSEvent.pressedMouseButtons != 0;
    FPPresentation state = FPPresent((int)_opacityPercent, _stealth, inside, dragging, _concealed);
    if (state.hidden != _concealed) {
        _concealed = state.hidden;
        self.ignoresMouseEvents = _concealed;
        self.hasShadow = !_concealed;
    }
    if (fabs(self.alphaValue - state.alpha) > 0.0001) self.alphaValue = state.alpha;
    if (sheet) {
        sheet.alphaValue = state.hidden ? 0 : 1;
        sheet.ignoresMouseEvents = state.hidden;
    }
}

- (void)changeWidth:(CGFloat)width {
    if (self.styleMask & NSWindowStyleMaskFullScreen) return;
    NSScreen *screen = self.screen ?: NSScreen.mainScreen;
    if (!screen) return;
    NSRect available = screen.visibleFrame;
    NSRect frame = self.frame;
    frame.size.width = FPClamp(width, FPMinWidth, NSWidth(available));
    frame.origin.x = FPClamp(frame.origin.x, NSMinX(available), NSMaxX(available) - NSWidth(frame));
    [self setFrame:frame display:YES];
}
@end
