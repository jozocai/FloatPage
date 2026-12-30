#import "WindowContent.h"
#import "Behavior.h"

// Only this small target starts a window drag. The rest of the page keeps
// all standard mouse gestures, including clicks with modifier keys.
@interface FPDragHandle : NSView
@end

@implementation FPDragHandle
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:NSCursor.openHandCursor];
}
- (void)mouseDown:(NSEvent *)event {
    if (!self.window.attachedSheet) [self.window performWindowDragWithEvent:event];
}
- (void)drawRect:(NSRect)rect {
    NSRect line = NSMakeRect(NSMidX(self.bounds) - 18, NSMidY(self.bounds) - 2, 36, 4);
    NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:line xRadius:2 yRadius:2];
    [[NSColor colorWithWhite:0.14 alpha:0.58] setFill];
    [pill fill];
    [[NSColor colorWithWhite:1 alpha:0.75] setStroke];
    pill.lineWidth = 1;
    [pill stroke];
}
@end

@implementation FPWindowContent {
    FPBrowserView *_browser;
    FPDragHandle *_handle;
    BOOL _barsHidden;
}

- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.wantsLayer = YES;
    self.clipsToBounds = YES;
    _tabBar = [[FPTabBar alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(frame), FPTabHeight)];
    _tabBar.clipsToBounds = YES;
    [self addSubview:_tabBar];
    _handle = [[FPDragHandle alloc] initWithFrame:NSZeroRect];
    _handle.toolTip = @"拖动窗口";
    _handle.accessibilityLabel = @"拖动窗口";
    [self addSubview:_handle];
    [self positionContent];
    return self;
}

- (void)displayBrowser:(FPBrowserView *)view barsHidden:(BOOL)hidden {
    _barsHidden = hidden;
    if (_browser != view) {
        [_browser removeFromSuperview];
        _browser = view;
        // Never let a newly selected tab cover the tab bar or drag handle.
        [self addSubview:view positioned:NSWindowBelow relativeTo:_tabBar];
    }
    _browser.barsHidden = hidden;
    [self positionContent];
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [self positionContent];
}

- (void)positionContent {
    CGFloat width = NSWidth(self.bounds), height = NSHeight(self.bounds);
    FPContentLayout layout = FPLayoutForSize(width, height, _barsHidden);
    _tabBar.hidden = _barsHidden;
    _tabBar.frame = NSMakeRect(0, 0, width, FPTabHeight);
    _browser.frame = NSMakeRect(0, layout.browserTop, width, layout.browserHeight);
    _handle.hidden = !_barsHidden || (self.window.styleMask & NSWindowStyleMaskFullScreen);
    _handle.frame = NSMakeRect(layout.handleX, FPHandleTop, FPHandleWidth, FPHandleHeight);
}
@end
