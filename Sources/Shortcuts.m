#import "Shortcuts.h"
#import "ShortcutKeys.h"

NSString *const FPShortcutsDidChange = @"FPShortcutsDidChange";
static NSString *const StorageKey = @"KeyboardBindingsV1";

// AppKit's modifier bits occupy the high word. The low word is the
// unshifted character, so menu equivalents and dispatch use the same value.
enum {
    Cmd = NSEventModifierFlagCommand, Ctrl = NSEventModifierFlagControl,
    Opt = NSEventModifierFlagOption, Shift = NSEventModifierFlagShift,
    KeyMask = 0xffff, Mods = Cmd | Ctrl | Opt | Shift
};

typedef struct {
    __unsafe_unretained NSString *identifier, *title, *group;
    NSUInteger initial;
} FPCommand;
static const FPCommand Commands[] = {
    {@"borderless", @"无边框模式", @"窗口", Cmd | Shift | 'j'},
    {@"stealth", @"置顶隐身", @"窗口", Cmd | Shift | 'h'},
    {@"opaque", @"恢复完全不透明", @"窗口", Cmd | '0'},
    {@"reveal", @"显示浮页并恢复工具栏", @"窗口", 0},
    {@"guide", @"快捷键与手势", @"窗口", Cmd | '/'},
    {@"new", @"新建标签页", @"标签页", Cmd | 't'},
    {@"close", @"关闭当前标签页", @"标签页", Cmd | 'w'},
    {@"prev", @"上一个标签页", @"标签页", Cmd | Shift | '['},
    {@"next", @"下一个标签页", @"标签页", Cmd | Shift | ']'},
    {@"prevAlt", @"上一个标签页（备用）", @"标签页", Ctrl | Shift | 9},
    {@"nextAlt", @"下一个标签页（备用）", @"标签页", Ctrl | 9},
    {@"focus", @"前往地址栏", @"网页浏览", Cmd | 'l'},
    {@"home", @"回到开始页", @"网页浏览", Cmd | Shift | 'l'},
    {@"back", @"后退", @"网页浏览", Cmd | '['},
    {@"forward", @"前进", @"网页浏览", Cmd | ']'},
    {@"reload", @"重新载入或停止", @"网页浏览", Cmd | 'r'},
    {@"external", @"在默认浏览器中打开", @"网页浏览", Cmd | 'o'},
    {@"fresh", @"用临时会话打开小红书", @"网页浏览", 0},
    {@"desktop", @"切换到 Mac", @"设备与网络", Cmd | '1'},
    {@"phone", @"切换到 iPhone", @"设备与网络", Cmd | '2'},
    {@"proxy", @"切换 Proxy", @"设备与网络", 0}
};
enum { Count = sizeof Commands / sizeof Commands[0] };
static NSUInteger bindings[Count];
static BOOL loaded;
static NSInteger Index(NSString *identifier) {
    for (NSInteger i = 0; i < Count; ++i) if ([Commands[i].identifier isEqual:identifier]) return i;
    return -1;
}

NSArray<NSString *> *FPShortcutIDs(void) {
    NSMutableArray *keys = [NSMutableArray arrayWithCapacity:Count];
    for (NSInteger i = 0; i < Count; ++i) [keys addObject:Commands[i].identifier];
    return [NSArray arrayWithArray:keys];
}
NSString *FPShortcutTitle(NSString *identifier) {
    NSInteger i = Index(identifier);
    return i < 0 ? @"" : Commands[i].title;
}
NSString *FPShortcutGroupName(NSString *identifier) {
    NSInteger i = Index(identifier);
    return i < 0 ? @"" : Commands[i].group;
}

static NSUInteger EventBinding(NSEvent *event) {
    NSUInteger mods = event.modifierFlags & Mods;
    if (!(mods & (Cmd | Ctrl | Opt))) return 0;
    NSString *key = event.charactersIgnoringModifiers;
    unsigned ch = FPKeyCharacter(key.length == 1 ? [key characterAtIndex:0] : 0,
                                 event.keyCode, (mods & Shift) != 0);
    return mods | ch;
}

static NSString *InvalidReason(NSUInteger value) {
    unsigned key = value & KeyMask;
    NSUInteger mods = value & ~KeyMask;
    if (!(mods & (Cmd | Ctrl | Opt)) || (mods & ~Mods))
        return @"请同时按住 ⌘、⌃ 或 ⌥ 中的至少一个修饰键。";
    if (!FPValidShortcutKey(key)) return @"请选择字母、数字、常用标点、方向键或 Control + Tab。";
    if (key == 9 && (mods & ~Shift) != Ctrl) return @"Tab 只能搭配 Control 或 Control + Shift。";
    if ((mods == Cmd && key < 128 && strchr("hqmzxcva", key)) || value == (Cmd | Shift | 'z'))
        return @"这是 Mac 的标准编辑或窗口快捷键，请换一个组合。";
    if ((mods == (Cmd | Shift) && (key == '3' || key == '4' || key == '5' || key == '6')) ||
        value == (Cmd | Ctrl | 'q') || value == (Cmd | Ctrl | 'f') ||
        value == (Cmd | Opt | 'h') || value == (Cmd | Opt | 'm') ||
        value == (Cmd | 96) || value == (Cmd | Shift | 96))
        return @"此组合常用于 macOS 系统操作，请换一个组合。";
    return nil;
}

static void LoadBindings(void) {
    if (loaded) return;
    NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:StorageKey];
    for (NSInteger i = 0; i < Count; ++i) {
        id number = [saved objectForKey:Commands[i].identifier];
        // Earlier releases stored this action under the old toolbar label.
        if (!number && [Commands[i].identifier isEqual:@"proxy"]) number = [saved objectForKey:@"clash"];
        NSUInteger val = [number isKindOfClass:NSNumber.class] ? [number unsignedIntegerValue] : Commands[i].initial;
        bindings[i] = val && InvalidReason(val) ? Commands[i].initial : val;
        // Do not let a corrupt preference or a new default dispatch twice.
        for (NSInteger j = 0; j < i; ++j) if (bindings[i] == bindings[j]) bindings[i] = 0;
    }
    loaded = YES;
}

static void SaveBinding(NSInteger index, NSUInteger value) {
    if (bindings[index] == value) return;
    bindings[index] = value;
    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
    for (NSInteger i = 0; i < Count; ++i) {
        if (bindings[i] != Commands[i].initial) [saved setObject:@(bindings[i]) forKey:Commands[i].identifier];
    }
    [NSUserDefaults.standardUserDefaults setObject:saved forKey:StorageKey];
    [NSNotificationCenter.defaultCenter postNotificationName:FPShortcutsDidChange object:nil];
}

NSString *FPRecordShortcut(NSString *identifier, NSEvent *event) {
    NSInteger index = Index(identifier);
    if (index < 0) return @"找不到这个操作。";
    NSUInteger value = EventBinding(event);
    NSString *problem = InvalidReason(value);
    if (problem) return problem;
    LoadBindings();
    for (NSInteger i = 0; i < Count; ++i) {
        if (i != index && value == bindings[i])
            return [NSString stringWithFormat:@"已用于“%@”。请先清除该绑定，或换一个组合。", Commands[i].title];
    }
    SaveBinding(index, value);
    return nil;
}

void FPClearShortcut(NSString *identifier) {
    LoadBindings();
    NSInteger i = Index(identifier);
    if (i >= 0) SaveBinding(i, 0);
}

void FPResetShortcuts(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:StorageKey];
    loaded = NO;
    LoadBindings();
    [NSNotificationCenter.defaultCenter postNotificationName:FPShortcutsDidChange object:nil];
}

NSString *FPShortcutForEvent(NSEvent *event) {
    NSUInteger value = EventBinding(event);
    if (!value) return nil;
    LoadBindings();
    for (NSInteger i = 0; i < Count; ++i) if (value == bindings[i]) return Commands[i].identifier;
    return nil;
}

static NSUInteger Binding(NSString *identifier) {
    LoadBindings();
    NSInteger i = Index(identifier);
    return i < 0 ? 0 : bindings[i];
}

NSString *FPKeyLabel(NSString *identifier) {
    NSUInteger value = Binding(identifier);
    if (!value) return @"";
    unichar ch = value & KeyMask;
    NSString *key;
    switch (ch) {
        case 9: key = @"Tab"; break;
        case FPUpArrow: key = @"↑"; break;
        case FPDownArrow: key = @"↓"; break;
        case FPLeftArrow: key = @"←"; break;
        case FPRightArrow: key = @"→"; break;
        default: key = [NSString stringWithCharacters:&ch length:1].uppercaseString; break;
    }
    return [NSString stringWithFormat:@"%@%@%@%@%@", value & Ctrl ? @"⌃" : @"", value & Opt ? @"⌥" : @"",
            value & Shift ? @"⇧" : @"", value & Cmd ? @"⌘" : @"", key];
}

NSString *FPKeyHint(NSString *title, NSString *identifier) {
    NSString *keys = FPKeyLabel(identifier);
    return keys.length ? [NSString stringWithFormat:@"%@  %@", title, keys] : title;
}

void FPApplyShortcut(NSMenuItem *item, NSString *identifier) {
    NSUInteger value = Binding(identifier);
    unichar key = value & KeyMask;
    item.keyEquivalent = value ? [NSString stringWithCharacters:&key length:1] : @"";
    item.keyEquivalentModifierMask = value & Mods;
}
