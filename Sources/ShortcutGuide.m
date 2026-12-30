#import "ShortcutGuide.h"
#import "Shortcuts.h"

enum { Inset = 16, Row = 36, Header = 34, Top = 88, Bottom = 54 };

static NSColor *Accent(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL dark = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,
                       NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
        return dark ? [NSColor colorWithSRGBRed:.40 green:.86 blue:.81 alpha:1]
                    : [NSColor colorWithSRGBRed:.02 green:.43 blue:.43 alpha:1];
    }];
}

static NSTextField *Label(NSString *text, CGFloat size, NSFontWeight weight) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

@interface FPGuideView : NSView
@end

@implementation FPGuideView
- (BOOL)isFlipped { return YES; }
@end

@interface FPGuideContent : FPGuideView
@end

@implementation FPGuideContent
- (void)drawRect:(NSRect)rect {
    [NSColor.separatorColor setFill];
    NSRectFill(NSMakeRect(0, Top - 1, NSWidth(self.bounds), .5));
    NSRectFill(NSMakeRect(0, NSHeight(self.bounds) - Bottom, NSWidth(self.bounds), .5));
}
@end

// These are real focusable buttons. Only the keycap background is custom.
@interface FPKeyButton : NSButton
@property(nonatomic) BOOL recording;
@end

@implementation FPKeyButton
- (void)drawRect:(NSRect)rect {
    NSBezierPath *cap = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 1)
                                                       xRadius:7 yRadius:7];
    NSColor *color = _recording ? Accent() : NSColor.labelColor;
    [[color colorWithAlphaComponent:self.highlighted ? .18 : (_recording ? .1 : .045)] setFill];
    [cap fill];
    [(_recording ? color : NSColor.separatorColor) setStroke];
    cap.lineWidth = _recording ? 1.5 : .75;
    [cap stroke];
    [super drawRect:rect];
}
@end

@interface FPGuideGroup : FPGuideView
@end

@implementation FPGuideGroup
- (void)drawRect:(NSRect)rect {
    NSBezierPath *box = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, .5, .5)
                                                       xRadius:11 yRadius:11];
    [NSColor.controlBackgroundColor setFill];
    [box fill];
    [NSColor.separatorColor setStroke];
    box.lineWidth = .5;
    [box stroke];
    [NSColor.separatorColor setFill];
    for (CGFloat y = Header + Row; y < NSHeight(self.bounds) - 8; y += Row) {
        NSRectFill(NSMakeRect(Inset, y, NSWidth(self.bounds) - 2 * Inset, .5));
    }
}
@end

static NSString *GroupSymbol(NSString *name) {
    if ([name containsString:@"标签"]) return @"square.on.square";
    if ([name containsString:@"浏览"]) return @"safari";
    if ([name containsString:@"窗口"]) return @"macwindow";
    if ([name containsString:@"设备"]) return @"iphone";
    if ([name containsString:@"手势"]) return @"hand.point.up.left";
    if ([name containsString:@"固定"]) return @"lock";
    return @"keyboard";
}

@interface FPShortcutPanel : NSPanel
- (BOOL)recordEvent:(NSEvent *)event;
- (void)showKeyResult:(NSString *)result;
- (void)showForOwner:(NSWindow *)owner;
@end

@implementation FPShortcutPanel {
    NSScrollView *_scroll;
    FPGuideView *_list;
    NSMutableDictionary<NSString *, FPKeyButton *> *_buttons;
    NSString *_editing;
    NSTextField *_status, *_hint, *_legend, *_testResult;
    NSButton *_reset, *_cancel;
}

- (instancetype)init {
    NSRect frame = NSMakeRect(0, 0, 496, 636);
    self = [super initWithContentRect:frame
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    if (!self) return nil;
    self.title = @"浮页 · 快捷键与手势";
    self.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    self.tabbingMode = NSWindowTabbingModeDisallowed;
    self.releasedWhenClosed = NO;
    self.floatingPanel = YES;
    self.becomesKeyOnlyIfNeeded = YES;
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace |
                              NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.contentMinSize = NSMakeSize(392, 320);
    FPGuideContent *root = [[FPGuideContent alloc] initWithFrame:frame];
    self.contentView = root;
    CGFloat w = NSWidth(frame), h = NSHeight(frame);
    _status = Label(@"", 13, NSFontWeightSemibold);
    _status.frame = NSMakeRect(Inset, 7, w - 166, 21);
    _legend = Label(@"⌘ Command    ⌃ Control    ⌥ Option    ⇧ Shift", 11.5, NSFontWeightMedium);
    _legend.frame = NSMakeRect(Inset, 31, w - 2 * Inset, 19);
    _legend.textColor = NSColor.secondaryLabelColor;
    _hint = [NSTextField wrappingLabelWithString:@""];
    _hint.font = [NSFont systemFontOfSize:12];
    _hint.maximumNumberOfLines = 2;
    _hint.frame = NSMakeRect(Inset, 52, w - 2 * Inset, 35);
    for (NSTextField *label in @[_status, _legend, _hint]) {
        label.autoresizingMask = NSViewWidthSizable;
        [root addSubview:label];
    }
    _reset = [NSButton buttonWithTitle:@"恢复全部默认…" target:self action:@selector(confirmReset:)];
    _cancel = [NSButton buttonWithTitle:@"取消录制" target:self action:@selector(cancelRecording:)];
    for (NSButton *button in @[_reset, _cancel]) {
        button.frame = NSMakeRect(w - 137, 3, 126, 30);
        button.autoresizingMask = NSViewMinXMargin;
        [root addSubview:button];
    }

    _scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, Top, w, h - Top - Bottom)];
    _scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _scroll.drawsBackground = NO;
    _scroll.hasVerticalScroller = YES;
    _scroll.autohidesScrollers = YES;
    [root addSubview:_scroll];
    _buttons = [NSMutableDictionary dictionary];
    [self buildList];

    NSTextField *test = Label(@"无边框检测", 12, NSFontWeightSemibold);
    test.frame = NSMakeRect(Inset, h - 36, 74, 20);
    test.autoresizingMask = NSViewMinYMargin;
    [root addSubview:test];
    _testResult = Label(@"", 12, NSFontWeightMedium);
    _testResult.frame = NSMakeRect(Inset + 79, h - 36, w - 203, 20);
    _testResult.autoresizingMask = NSViewMinYMargin | NSViewWidthSizable;
    _testResult.toolTip = @"结束录制后，按无边框快捷键检查切换结果。";
    [root addSubview:_testResult];
    NSButton *done = [NSButton buttonWithTitle:@"完成" target:self action:@selector(performClose:)];
    done.frame = NSMakeRect(w - 98, h - 43, 87, 32);
    done.autoresizingMask = NSViewMinYMargin | NSViewMinXMargin;
    [root addSubview:done];

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(bindingsChanged:) name:FPShortcutsDidChange object:nil];
    [center addObserver:self selector:@selector(lostFocus:) name:NSWindowDidResignKeyNotification object:self];
    [center addObserver:self selector:@selector(lostFocus:) name:NSApplicationDidResignActiveNotification object:NSApp];
    [center addObserver:self selector:@selector(lostFocus:) name:NSWindowWillCloseNotification object:self];
    return self;
}

- (void)buildList {
    _list = [[FPGuideView alloc] initWithFrame:NSMakeRect(0, 0, _scroll.contentSize.width, 0)];
    _list.autoresizingMask = NSViewWidthSizable;
    NSMutableOrderedSet<NSString *> *names = [NSMutableOrderedSet orderedSet];
    NSMutableDictionary<NSString *, NSMutableArray *> *groups = [NSMutableDictionary dictionary];
    for (NSString *identifier in FPShortcutIDs()) {
        NSString *group = FPShortcutGroupName(identifier);
        [names addObject:group];
        if (!groups[group]) groups[group] = [NSMutableArray array];
        [groups[group] addObject:@[FPShortcutTitle(identifier), identifier]];
    }
    for (NSString *name in names) [self addGroup:name rows:groups[name] editable:YES];
    [self addGroup:@"macOS 固定快捷键" rows:@[
        @[@"撤销", @"⌘Z"], @[@"重做", @"⇧⌘Z"], @[@"剪切", @"⌘X"],
        @[@"复制", @"⌘C"], @[@"粘贴", @"⌘V"], @[@"全选", @"⌘A"],
        @[@"最小化", @"⌘M"], @[@"隐藏浮页", @"⌘H"], @[@"退出浮页", @"⌘Q"]]
        editable:NO];
    [self addGroup:@"鼠标与触控板手势" rows:@[
        @[@"在新标签页打开", @"⌘ 点按链接"], @[@"后退或前进", @"触控板双指横扫"],
        @[@"移动无边框窗口", @"拖动顶部中央的短横条"],
        @[@"调节不透明度", @"拖动底部滑块"], @[@"找回隐藏窗口", @"点按程序坞中的浮页图标"]]
        editable:NO];
    _scroll.documentView = _list;
}

- (void)addGroup:(NSString *)title rows:(NSArray<NSArray<NSString *> *> *)rows editable:(BOOL)editable {
    CGFloat w = NSWidth(_list.frame) - 2 * Inset;
    NSRect frame = NSMakeRect(Inset, NSHeight(_list.frame), w, Header + Row * rows.count + 8);
    [_list setFrameSize:NSMakeSize(NSWidth(_list.frame), NSMaxY(frame) + 12)];
    FPGuideGroup *group = [[FPGuideGroup alloc] initWithFrame:frame];
    group.autoresizingMask = NSViewWidthSizable;
    [_list addSubview:group];
    NSImage *image = [NSImage imageWithSystemSymbolName:GroupSymbol(title) accessibilityDescription:nil];
    NSImageView *icon = [NSImageView imageViewWithImage:image];
    icon.frame = NSMakeRect(14, 10, 17, 17);
    icon.contentTintColor = Accent();
    icon.accessibilityElement = NO;
    [group addSubview:icon];
    NSTextField *heading = Label(title, 13, NSFontWeightSemibold);
    heading.frame = NSMakeRect(38, 9, w - 54, 20);
    heading.autoresizingMask = NSViewWidthSizable;
    [group addSubview:heading];
    CGFloat y = Header;
    for (NSArray<NSString *> *row in rows) {
        NSTextField *action = Label(row[0], 13, NSFontWeightRegular);
        action.frame = NSMakeRect(Inset, y + 9, w - 190, 21);
        action.autoresizingMask = NSViewWidthSizable;
        [group addSubview:action];
        if (editable) {
            FPKeyButton *button = [[FPKeyButton alloc] initWithFrame:NSMakeRect(w - 146, y + 4, 134, 28)];
            button.bordered = NO;
            button.bezelStyle = NSBezelStyleSmallSquare;
            button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
            button.identifier = row[1];
            button.target = self;
            button.action = @selector(editKey:);
            button.autoresizingMask = NSViewMinXMargin;
            _buttons[row[1]] = button;
            [group addSubview:button];
        } else {
            NSTextField *value = Label(row[1], 12.5, NSFontWeightMedium);
            value.frame = NSMakeRect(w - 180, y + 9, 164, 21);
            value.alignment = NSTextAlignmentRight;
            value.textColor = NSColor.secondaryLabelColor;
            value.autoresizingMask = NSViewMinXMargin;
            [group addSubview:value];
        }
        y += Row;
    }
}

- (void)showKeyResult:(NSString *)result {
    NSString *key = FPKeyLabel(@"borderless");
    _testResult.stringValue = key.length ? [NSString stringWithFormat:@"%@  %@", key, result ?: @"等待按键"]
                                         : @"尚未设置快捷键";
    _testResult.textColor = !result ? NSColor.secondaryLabelColor :
                            [result isEqual:@"已收到"] ? Accent() : NSColor.systemOrangeColor;
}

- (void)updateRecorder:(NSString *)message error:(BOOL)error {
    for (NSString *identifier in _buttons) {
        FPKeyButton *button = _buttons[identifier];
        NSString *key = FPKeyLabel(identifier);
        button.recording = [identifier isEqual:_editing];
        button.title = button.recording ? @"按下新组合键…" : (key.length ? key : @"点击设置");
        button.toolTip = button.recording ? @"点按取消录制"
            : [NSString stringWithFormat:@"点按更改「%@」的快捷键", FPShortcutTitle(identifier)];
        button.accessibilityLabel = [NSString stringWithFormat:@"%@，%@", FPShortcutTitle(identifier), button.title];
        button.contentTintColor = button.recording ? Accent() : NSColor.labelColor;
        button.needsDisplay = YES;
    }
    _reset.hidden = _editing != nil;
    _cancel.hidden = !_editing;
    _status.stringValue = _editing ? [@"正在录制 · " stringByAppendingString:FPShortcutTitle(_editing)]
                                   : @"点按右侧键位，录制新的快捷键";
    _status.textColor = _editing ? Accent() : NSColor.labelColor;
    _legend.stringValue = _editing ? @"Esc 取消     Delete 清除     Tab 需搭配 Control"
                           : @"⌘ Command    ⌃ Control    ⌥ Option    ⇧ Shift";
    _hint.stringValue = message ?: (_editing
        ? @"按住 ⌘、⌃ 或 ⌥ 中的至少一个，再按字母、数字、标点或方向键。系统占用的组合键可能无法录入。"
        : @"录制时按 Esc 取消，按 Delete 清除。固定快捷键与手势见底部。");
    _hint.textColor = error ? NSColor.systemRedColor : (message ? Accent() : NSColor.secondaryLabelColor);
    _hint.toolTip = _hint.stringValue;
}

- (void)bindingsChanged:(NSNotification *)notification {
    [self showKeyResult:nil];
    [self updateRecorder:nil error:NO];
}

- (void)editKey:(FPKeyButton *)sender {
    if ([_editing isEqual:sender.identifier]) { [self cancelRecording:sender]; return; }
    [self makeKeyAndOrderFront:nil];
    if (!self.keyWindow || !NSApp.active || self.attachedSheet) return;
    _editing = [sender.identifier copy];
    [sender scrollRectToVisible:sender.bounds];
    [self updateRecorder:nil error:NO];
}

- (void)cancelRecording:(id)sender {
    _editing = nil;
    [self updateRecorder:nil error:NO];
}

- (void)lostFocus:(NSNotification *)note {
    if (_editing) [self cancelRecording:nil];
}

- (BOOL)recordEvent:(NSEvent *)event {
    if (!_editing || event.type != NSEventTypeKeyDown) return NO;
    if (!self.visible || !self.keyWindow || !NSApp.active || NSApp.modalWindow ||
        self.attachedSheet || (event.window && event.window != self)) {
        [self cancelRecording:nil];
        return NO;
    }
    if (event.isARepeat) return YES;
    if (event.keyCode == 53) {
        [self cancelRecording:nil];
        return YES;
    }
    NSString *identifier = _editing;
    NSEventModifierFlags mods = NSEventModifierFlagCommand | NSEventModifierFlagControl |
                                NSEventModifierFlagOption | NSEventModifierFlagShift;
    BOOL clear = !(event.modifierFlags & mods) && (event.keyCode == 51 || event.keyCode == 117);
    if (clear) FPClearShortcut(identifier);
    else {
        NSString *error = FPRecordShortcut(identifier, event);
        if (error) {
            [self updateRecorder:error error:YES];
            return YES;
        }
    }
    _editing = nil;
    NSString *result = clear ? @"已清除" : [@"已设为 " stringByAppendingString:FPKeyLabel(identifier)];
    [self updateRecorder:[NSString stringWithFormat:@"「%@」%@", FPShortcutTitle(identifier), result] error:NO];
    return YES;
}

- (void)confirmReset:(id)sender {
    if (_editing || self.attachedSheet) return;
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"恢复所有默认快捷键？";
    alert.informativeText = @"自定义的组合键和已清除的键位都会恢复为初始设置。";
    [alert addButtonWithTitle:@"恢复默认"];
    [alert addButtonWithTitle:@"取消"];
    [alert beginSheetModalForWindow:self completionHandler:^(NSModalResponse result) {
        if (result != NSAlertFirstButtonReturn) return;
        FPResetShortcuts();
        [self updateRecorder:@"已恢复全部默认快捷键。" error:NO];
    }];
}

- (void)showForOwner:(NSWindow *)owner {
    if (self.attachedSheet) return;
    _editing = nil;
    [self showKeyResult:nil];
    [self updateRecorder:nil error:NO];
    [_list scrollPoint:NSZeroPoint];
    NSScreen *screen = owner.screen ?: NSScreen.mainScreen;
    if (!screen) return;
    NSRect visible = NSInsetRect(screen.visibleFrame, 10, 10);
    NSRect frame = self.frame;
    if (!self.visible || !NSIntersectsRect(frame, visible)) {
        frame.size.width = MIN(NSWidth(frame), NSWidth(visible));
        frame.size.height = MIN(NSHeight(frame), NSHeight(visible));
        CGFloat x = NSMaxX(owner.frame) + 12;
        if (x + NSWidth(frame) > NSMaxX(visible)) x = NSMinX(owner.frame) - NSWidth(frame) - 12;
        if (x < NSMinX(visible)) x = NSMidX(visible) - NSWidth(frame) / 2;
        CGFloat y = NSMidY(owner.frame) - NSHeight(frame) / 2;
        frame.origin = NSMakePoint(round(x), round(MIN(MAX(y, NSMinY(visible)), NSMaxY(visible) - NSHeight(frame))));
        [self setFrame:frame display:NO];
    }
    // Only click-to-record needs to move keyboard focus off the browser.
    [self orderFront:nil];
}
@end

static FPShortcutPanel *panel;

BOOL FPIsShortcutGuide(NSWindow *window) {
    return window && window == panel;
}

BOOL FPHandleShortcutRecording(NSEvent *event) {
    return [panel recordEvent:event];
}

void FPReportBorderlessKey(BOOL switched) {
    if (panel.visible) [panel showKeyResult:switched ? @"已收到" : @"未切换"];
}

void FPShowShortcutGuide(NSWindow *owner) {
    if (!panel) panel = [FPShortcutPanel new];
    [panel showForOwner:owner];
}
