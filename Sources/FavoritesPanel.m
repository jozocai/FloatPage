#import "FavoritesPanel.h"
#import "Favorites.h"
#import <AppKit/AppKit.h>

enum { Width = 560, Height = 404, Rows = 5, FirstRow = 94, RowHeight = 44 };
static NSString *const Hint = @"可以输入域名或完整的 HTTP、HTTPS 网址。";

static NSColor *Accent(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSString *name = [appearance bestMatchFromAppearancesWithNames:
            @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        return [name isEqual:NSAppearanceNameDarkAqua]
            ? [NSColor colorWithSRGBRed:.40 green:.86 blue:.81 alpha:1]
            : [NSColor colorWithSRGBRed:.02 green:.43 blue:.43 alpha:1];
    }];
}

@interface FPFavoritesForm : NSView
@end

@implementation FPFavoritesForm
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)rect {
    NSRect box = NSMakeRect(20, FirstRow - 32, Width - 40, 32 + Rows * RowHeight);
    NSBezierPath *card = [NSBezierPath bezierPathWithRoundedRect:box xRadius:12 yRadius:12];
    [NSColor.controlBackgroundColor setFill];
    [card fill];
    [NSColor.separatorColor setStroke];
    card.lineWidth = .5;
    [card stroke];
    [[Accent() colorWithAlphaComponent:.11] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(21, 5, 42, 42) xRadius:11 yRadius:11] fill];
    for (NSUInteger i = 0; i < Rows; i++) {
        CGFloat y = FirstRow + RowHeight * i;
        [NSColor.separatorColor setFill];
        NSRectFill(NSMakeRect(32, y, Width - 64, .5));
        [[Accent() colorWithAlphaComponent:.10] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(32, y + 11, 22, 22)] fill];
    }
}
@end

static NSTextField *Label(NSView *parent, NSString *text, NSRect frame, NSFont *font, NSColor *color) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.font = font;
    label.textColor = color;
    [parent addSubview:label];
    return label;
}

@interface FPFavoritesPanel : NSPanel <NSWindowDelegate, NSTextFieldDelegate>
@end

@implementation FPFavoritesPanel {
    NSTextField *_names[Rows], *_urls[Rows], *_message;
}

- (instancetype)init {
    NSRect frame = NSMakeRect(0, 0, Width, Height);
    self = [super initWithContentRect:frame styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                             backing:NSBackingStoreBuffered defer:NO];
    if (!self) return nil;
    self.title = @"编辑常用网站";
    self.titleVisibility = NSWindowTitleHidden;
    self.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    self.tabbingMode = NSWindowTabbingModeDisallowed;
    self.level = NSModalPanelWindowLevel;
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace |
                              NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.releasedWhenClosed = NO;
    self.delegate = self;
    NSView *form = [[FPFavoritesForm alloc] initWithFrame:frame];
    self.contentView = form;

    NSImage *bookmark = [NSImage imageWithSystemSymbolName:@"bookmark.fill" accessibilityDescription:nil];
    NSImageView *icon = [NSImageView imageViewWithImage:[bookmark imageWithSymbolConfiguration:
        [NSImageSymbolConfiguration configurationWithPointSize:19 weight:NSFontWeightMedium]]];
    icon.frame = NSMakeRect(21, 5, 42, 42);
    icon.contentTintColor = Accent();
    [form addSubview:icon];
    Label(form, self.title, NSMakeRect(74, 2, 460, 26),
          [NSFont systemFontOfSize:18 weight:NSFontWeightSemibold], NSColor.labelColor);
    Label(form, @"开始页会按下方顺序显示这五个网站。", NSMakeRect(74, 29, 460, 19),
          [NSFont systemFontOfSize:12], NSColor.secondaryLabelColor);

    NSFont *heading = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    Label(form, @"网站名称", NSMakeRect(67, 70, 130, 19), heading, NSColor.secondaryLabelColor);
    Label(form, @"网址", NSMakeRect(216, 70, 300, 19), heading, NSColor.secondaryLabelColor);
    for (NSUInteger i = 0; i < Rows; ++i) {
        CGFloat y = FirstRow + i * RowHeight;
        NSString *number = @(i + 1).stringValue;
        Label(form, number, NSMakeRect(30, y + 13, 26, 18), heading, Accent()).alignment = NSTextAlignmentCenter;
        _names[i] = [self field:@"网站名称" number:number frame:NSMakeRect(64, y + 9, 136, 26)];
        _urls[i] = [self field:@"网址" number:number frame:NSMakeRect(212, y + 9, 314, 26)];
    }
    _message = Label(form, Hint, NSMakeRect(21, 326, 518, 21),
                     [NSFont systemFontOfSize:12], NSColor.secondaryLabelColor);
    NSButton *restore = [NSButton buttonWithTitle:@"恢复默认" target:self action:@selector(restoreDefaults:)];
    restore.frame = NSMakeRect(14, 355, 104, 32);
    restore.toolTip = @"先预览默认网站，保存后生效";
    NSButton *cancel = [NSButton buttonWithTitle:@"取消" target:self action:@selector(cancelOperation:)];
    cancel.frame = NSMakeRect(365, 355, 88, 32);
    cancel.keyEquivalent = @"\033";
    NSButton *save = [NSButton buttonWithTitle:@"保存" target:self action:@selector(saveFavorites:)];
    save.frame = NSMakeRect(456, 355, 90, 32);
    save.keyEquivalent = @"\r";
    for (NSButton *button in @[restore, cancel, save]) [form addSubview:button];
    self.defaultButtonCell = save.cell;
    [self fillFields:FPFavorites()];
    self.initialFirstResponder = _names[0];
    [self recalculateKeyViewLoop];
    return self;
}

- (NSTextField *)field:(NSString *)label number:(NSString *)number frame:(NSRect)frame {
    NSTextField *field = [NSTextField textFieldWithString:@""];
    field.frame = frame;
    field.bezelStyle = NSTextFieldRoundedBezel;
    field.font = [NSFont systemFontOfSize:13];
    field.placeholderString = label;
    field.accessibilityLabel = [NSString stringWithFormat:@"第 %@ 项，%@", number, label];
    field.usesSingleLineMode = YES;
    field.cell.scrollable = YES;
    field.cell.sendsActionOnEndEditing = NO;
    field.target = self;
    field.action = @selector(saveFavorites:);
    field.delegate = self;
    [self.contentView addSubview:field];
    return field;
}

- (void)controlTextDidBeginEditing:(NSNotification *)note {
    NSTextView *editor = (NSTextView *)[note.object currentEditor];
    if (![editor isKindOfClass:NSTextView.class]) return;
    editor.automaticDashSubstitutionEnabled = NO;
    editor.automaticQuoteSubstitutionEnabled = NO;
    editor.automaticTextReplacementEnabled = NO;
    editor.automaticSpellingCorrectionEnabled = NO;
}

- (void)controlTextDidChange:(NSNotification *)note {
    _message.stringValue = Hint;
    _message.textColor = NSColor.secondaryLabelColor;
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    if (command != @selector(cancelOperation:) || editor.hasMarkedText) return NO;
    [self cancelOperation:control];
    return YES;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    NSEventModifierFlags modifiers = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    if (modifiers == NSEventModifierFlagCommand && [event.charactersIgnoringModifiers.lowercaseString isEqual:@"v"] &&
        [self.firstResponder isKindOfClass:NSTextView.class]) {
        [(NSTextView *)self.firstResponder pasteAsPlainText:nil];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

- (void)fillFields:(FPWebsiteList *)sites {
    for (NSUInteger i = 0; i < Rows; ++i) {
        _names[i].stringValue = sites[i][@"name"];
        _urls[i].stringValue = sites[i][@"url"];
    }
}

- (void)restoreDefaults:(id)sender {
    [self makeFirstResponder:nil];
    [self fillFields:FPDefaultFavorites()];
    _message.stringValue = @"正在预览默认网站，点击“保存”后生效。";
    _message.textColor = Accent();
}

- (void)saveFavorites:(id)sender {
    if (![self makeFirstResponder:nil]) return;
    NSMutableArray *sites = [NSMutableArray arrayWithCapacity:Rows];
    for (NSUInteger i = 0; i < Rows; ++i) {
        [sites addObject:@{@"name":_names[i].stringValue, @"url":_urls[i].stringValue}];
    }
    NSUInteger index = 0;
    BOOL invalidName = NO;
    NSString *error = nil;
    if (FPSaveFavorites(sites, &index, &invalidName, &error)) {
        [NSApp stopModalWithCode:NSModalResponseOK];
        return;
    }
    _message.textColor = NSColor.systemRedColor;
    _message.stringValue = [NSString stringWithFormat:@"第 %lu 项　%@", (unsigned long)index + 1, error];
    if (index < Rows) {
        NSTextField *field = invalidName ? _names[index] : _urls[index];
        [self makeFirstResponder:field];
        [field selectText:nil];
    }
}

- (void)cancelOperation:(id)sender { [NSApp stopModalWithCode:NSModalResponseCancel]; }
- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self cancelOperation:sender];
    return NO;
}
@end

BOOL FPEditFavorites(void) {
    [NSApp activateIgnoringOtherApps:YES];
    FPFavoritesPanel *panel = [FPFavoritesPanel new];
    [panel center];
    NSModalResponse response = [NSApp runModalForWindow:panel];
    [panel orderOut:nil];
    return response == NSModalResponseOK;
}
