#import "TabBar.h"
#import "Shortcuts.h"
#import "Behavior.h"

static NSButton *IconButton(NSString *symbol, NSString *label, CGFloat size, id target, SEL action) {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:label];
    NSImageSymbolConfiguration *config =
        [NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightMedium];
    NSButton *button = [NSButton buttonWithImage:[image imageWithSymbolConfiguration:config]
                                         target:target action:action];
    button.bezelStyle = NSBezelStyleRecessed;
    button.showsBorderOnlyWhileMouseInside = YES;
    button.imagePosition = NSImageOnly;
    button.toolTip = label;
    button.accessibilityLabel = label;
    return button;
}

// Native controls own their own hit regions, keyboard focus and text rendering.
@interface FPTabControls : NSObject
@property(nonatomic, strong) NSButton *titleButton, *closeButton;
@end

@implementation FPTabControls
@end

@implementation FPTabBar {
    NSArray<NSString *> *_titles;
    NSInteger _selected, _firstVisible;
    NSMutableArray<FPTabControls *> *_buttons;
    NSButton *_add, *_more;
}

- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frame {
    frame.size.width = MAX(FPMinWidth, frame.size.width);
    frame.size.height = FPTabHeight;
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.wantsLayer = YES;
    self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawDuringViewResize;
    _buttons = [NSMutableArray array];
    _add = IconButton(@"plus", FPKeyHint(@"新建标签页", @"new"), 14, self, @selector(addTab:));
    _more = IconButton(@"chevron.down", @"显示所有标签页", 12, self, @selector(showTabs:));
    [self addSubview:_add];
    [self addSubview:_more];
    [self positionTabs];
    return self;
}

// Draw only the strip and selection. AppKit draws every title and icon.
- (void)drawRect:(NSRect)rect {
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(NSIntersectionRect(self.bounds, rect));
    [NSColor.separatorColor setFill];
    NSRectFill(NSMakeRect(0, FPTabHeight - 1, NSWidth(self.bounds), 1));

    BOOL dark = [[self.effectiveAppearance bestMatchFromAppearancesWithNames:
                  @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
    NSColor *accent = dark ? [NSColor colorWithSRGBRed:0.28 green:0.85 blue:0.77 alpha:1]
                           : [NSColor colorWithSRGBRed:0.01 green:0.47 blue:0.45 alpha:1];
    for (FPTabControls *tab in _buttons) {
        BOOL current = tab.titleButton.tag == _selected;
        NSRect background = NSUnionRect(tab.titleButton.frame, tab.closeButton.frame);
        NSColor *fill = current ? [accent colorWithAlphaComponent:0.16]
                                : [NSColor.labelColor colorWithAlphaComponent:0.055];
        [fill setFill];
        [[NSBezierPath bezierPathWithRoundedRect:background xRadius:7 yRadius:7] fill];
        if (current) {
            [accent setFill];
            NSRect mark = NSMakeRect(NSMinX(background) + 7, NSMaxY(background) - 2, NSWidth(background) - 14, 2);
            [[NSBezierPath bezierPathWithRoundedRect:mark xRadius:1 yRadius:1] fill];
        }
    }
}

- (NSString *)titleAtIndex:(NSInteger)index {
    NSString *title = [_titles[index] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return title.length ? title : @"新标签页";
}

- (void)updateTitles:(NSArray<NSString *> *)titles selected:(NSInteger)selected {
    _titles = [titles copy];
    _selected = MAX(0, MIN(selected, (NSInteger)titles.count - 1));
    [self positionTabs];
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [self positionTabs];
}

- (void)positionTabs {
    NSInteger count = _titles.count;
    const CGFloat minimumStride = 92; // three visible tabs even at the minimum window width
    // During an attachment or style change the parent may briefly have zero bounds.
    CGFloat width = MAX(FPMinWidth, NSWidth(self.bounds));
    CGFloat available = width - 16 - 28; // margins and new tab
    BOOL overflow = count > 1 && count * minimumStride > available;
    if (overflow) available -= 30;
    NSInteger visible = MIN(count, MAX(1, (NSInteger)floor(available / minimumStride)));
    // Don't shift the row on each click. Scroll only when selection leaves it.
    _firstVisible = MAX(0, MIN(_firstVisible, count - visible));
    if (visible) _firstVisible = MAX(_selected - visible + 1, MIN(_firstVisible, _selected));

    // Reuse the visible buttons, including when an overflow item is chosen.
    while ((NSInteger)_buttons.count > visible) {
        [_buttons.lastObject.closeButton removeFromSuperview];
        [_buttons.lastObject.titleButton removeFromSuperview];
        [_buttons removeLastObject];
    }
    while ((NSInteger)_buttons.count < visible) {
        FPTabControls *tab = [FPTabControls new];
        NSButton *title = [NSButton buttonWithTitle:@"新标签页" target:self action:@selector(selectTab:)];
        title.bezelStyle = NSBezelStyleSmallSquare;
        title.bordered = NO;
        title.imagePosition = NSNoImage;
        title.contentTintColor = NSColor.labelColor;
        title.alignment = NSTextAlignmentCenter;
        title.cell.usesSingleLineMode = YES;
        title.lineBreakMode = NSLineBreakByTruncatingTail;
        tab.titleButton = title;
        tab.closeButton = IconButton(@"xmark", @"关闭标签页", 10, self, @selector(closeTab:));
        [_buttons addObject:tab];
        [self addSubview:title];
        [self addSubview:tab.closeButton];
    }

    CGFloat stride = visible ? MIN(220, available / visible) : 0;
    for (NSInteger i = 0; i < visible; ++i) {
        FPTabControls *tab = _buttons[i];
        NSButton *button = tab.titleButton;
        NSInteger index = _firstVisible + i;
        NSString *title = [self titleAtIndex:index];
        BOOL current = index == _selected;
        CGFloat x = 8 + floor(i * stride);
        CGFloat end = 8 + floor((i + 1) * stride) - 4;
        button.frame = NSMakeRect(x, 4, end - x - 24, 26);
        tab.closeButton.frame = NSMakeRect(end - 24, 6, 24, 22);
        button.tag = tab.closeButton.tag = index;
        button.title = button.toolTip = title;
        button.font = [NSFont systemFontOfSize:12 weight:current ? NSFontWeightSemibold : NSFontWeightRegular];
        button.accessibilitySelected = current;
        button.accessibilityLabel = current ? [@"当前标签页，" stringByAppendingString:title] : title;
        tab.closeButton.accessibilityLabel = [@"关闭标签页，" stringByAppendingString:title];
        tab.closeButton.toolTip = current ? FPKeyHint(@"关闭标签页", @"close") : tab.closeButton.accessibilityLabel;
    }
    _add.toolTip = _add.accessibilityLabel = FPKeyHint(@"新建标签页", @"new");
    _add.frame = NSMakeRect(8 + floor(visible * stride), 4, 28, 26);
    _more.hidden = !overflow;
    _more.frame = NSMakeRect(width - 36, 4, 28, 26);
    self.needsDisplay = YES;
}

- (void)selectTab:(id)sender {
    if (_onSelect && [sender tag] < (NSInteger)_titles.count) _onSelect([sender tag]);
}

- (void)closeTab:(NSButton *)sender {
    if (_onClose) _onClose(sender.tag);
}

- (void)addTab:(NSButton *)sender {
    if (_onAdd) _onAdd();
}

- (void)appendTabItemsToMenu:(NSMenu *)menu {
    for (NSInteger index = 0; index < (NSInteger)_titles.count; ++index) {
        NSString *title = [self titleAtIndex:index];
        if (title.length > 50) {
            NSRange range = [title rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 50)];
            title = [[title substringWithRange:range] stringByAppendingString:@"…"];
        }
        NSMenuItem *item = [menu addItemWithTitle:title action:@selector(selectTab:) keyEquivalent:@""];
        item.target = self;
        item.tag = index;
        item.state = index == _selected ? NSControlStateValueOn : NSControlStateValueOff;
    }
}

// The menu bar also exposes every tab while the in-window strip is hidden.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    if (menu.propertiesToUpdate == NSMenuPropertyItemKeyEquivalent) return;
    while (menu.numberOfItems && [menu itemAtIndex:menu.numberOfItems - 1].target == self) {
        [menu removeItemAtIndex:menu.numberOfItems - 1];
    }
    [self appendTabItemsToMenu:menu];
}

- (void)showTabs:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"所有标签页"];
    [self appendTabItemsToMenu:menu];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(sender.frame), NSMaxY(sender.frame) + 2)
                            inView:self];
}
@end
