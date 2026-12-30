#import "ProxyPanel.h"

static void AddLabel(NSView *form, NSString *text, CGFloat y) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = NSMakeRect(0, y, 52, 20);
    [form addSubview:label];
}

FPProxy *FPEditProxy(FPProxy *saved) {
    NSAlert *dialog = [NSAlert new];
    dialog.messageText = @"Proxy · 编辑地址与端口";
    dialog.informativeText = @"仅用于浮页的所有标签页。关闭 Proxy 后会保留本次设置。";
    [dialog addButtonWithTitle:@"保存并使用"];
    [dialog addButtonWithTitle:@"取消"];
    NSView *form = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 136)];
    NSSegmentedControl *type = [NSSegmentedControl segmentedControlWithLabels:@[@"HTTP CONNECT", @"SOCKS5"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:NULL];
    type.selectedSegment = saved.socks ? 1 : 0;
    type.frame = NSMakeRect(56, 103, 242, 27);
    type.accessibilityLabel = @"代理类型";
    NSTextField *host = [NSTextField textFieldWithString:saved.host];
    host.frame = NSMakeRect(56, 66, 242, 24);
    host.accessibilityLabel = @"服务器地址";
    host.placeholderString = @"主机名或 IP 地址";
    host.usesSingleLineMode = YES;
    host.cell.scrollable = YES;
    NSTextField *port = [NSTextField textFieldWithString:@(saved.port).stringValue];
    port.frame = NSMakeRect(56, 31, 110, 24);
    port.accessibilityLabel = @"端口";
    port.placeholderString = @"1–65535";
    port.usesSingleLineMode = YES;
    port.cell.scrollable = YES;
    NSTextField *error = [NSTextField labelWithString:@""];
    error.textColor = NSColor.systemRedColor;
    error.font = [NSFont systemFontOfSize:12];
    error.frame = NSMakeRect(0, 1, 300, 20);
    AddLabel(form, @"类型", 106);
    AddLabel(form, @"地址", 68);
    AddLabel(form, @"端口", 33);
    for (NSView *control in @[type, host, port, error]) [form addSubview:control];
    dialog.accessoryView = form;
    [dialog layout];
    dialog.window.level = NSModalPanelWindowLevel;
    NSTextField *focus = port;
    while (YES) {
        dialog.window.initialFirstResponder = focus;
        [dialog.window makeFirstResponder:focus];
        [focus selectText:nil];
        if ([dialog runModal] != NSAlertFirstButtonReturn) return nil;
        FPProxy *proxy = [FPProxy customHost:host.stringValue port:port.stringValue socks:type.selectedSegment == 1];
        if (proxy) return proxy;
        focus = [FPProxy isValidPort:port.stringValue] ? host : port;
        error.stringValue = focus == host ? @"请只输入主机名或 IP 地址，无需协议前缀。"
                                         : @"请输入 1 到 65535 之间的整数端口。";
    }
}
