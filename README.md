# 浮页 FloatPage · Mac 摸鱼神器

**鼠标移出，窗口隐身。移回原处，网页重现。**

浮页是一款为 Apple 芯片 Mac 设计的悬浮小窗浏览器，使用系统自带的 WebKit。按 **⇧⌘H** 开启置顶隐身，按 **⇧⌘J** 收起上下工具栏。你还可以调节透明度、切换标签页，或把首页换成自己常用的五个网站。

**[下载浮页 2.4 · Apple 芯片版](https://github.com/jozocai/FloatPage/releases/download/v2.4.0/FloatPage-2.4-AppleSilicon.zip)**　[版本说明与校验值](https://github.com/jozocai/FloatPage/releases/tag/v2.4.0)　[编辑首页](#编辑首页)　[自定义快捷键](#自定义快捷键)

运行需要 macOS 12 或更高版本。单独为浮页指定 Clash 或自定义代理需要 macOS 14 或更新版本。

<p align="center">
  <img src="Docs/start-light.png" alt="浮页浅色开始页" width="46%">
  <img src="Docs/start-dark.png" alt="浮页深色开始页" width="46%">
</p>

## 安装与升级

1. 解压 `FloatPage-2.4-AppleSilicon.zip`。如果已安装旧版，请先保存网页内容并退出旧版。
2. 将 `FloatPage.app` 拖到“应用程序”，如果已有同名应用可选择替换。
3. 双击打开。程序采用临时签名，未经 Apple 开发者身份签名或公证。若系统提示无法验证开发者，确认信任来源后，在“系统设置 → 隐私与安全性”找到浮页并选择“仍要打开”。macOS 12 的入口在“系统偏好设置 → 安全性与隐私 → 通用”。

### 为什么更新后可能还要确认

下载包采用临时签名。新版本的可执行文件发生变化，macOS 可能再次提示“无法验证开发者”。把程序留在同一目录或使用相同文件名无法保证沿用上次的授权。

- **个人使用**　可下载源码，在自己的 Mac 上按下方“在 Mac 上自行构建”编译并使用本机构建的应用。无需开发者账号。更新时重新构建，通常可以避免下载未经公证的应用时出现的开发者验证提示。
- **正式发布**　每个版本均应使用同一团队的 Developer ID Application 证书签名并提交 Apple 公证。源码包内的 [签名与公证说明](Tools/RELEASE.md) 和 `Tools/release.sh` 供拥有相应凭证的发布者使用。即便通过公证，首次打开下载的程序时仍可能出现常规确认框。

## 多标签浏览

普通模式下，标签栏固定在地址栏上方，即使只有一个标签也会显示。点击标签栏的 **＋** 或按 ⌘T 新建标签页。按住 ⌘ 点击网页链接也会打开新标签页。标签放不下时，点击标签栏右侧的向下箭头查看全部标签。点屏幕顶部的“标签页”菜单也能查看和切换所有打开的页面，包括在无边框模式下。点击标签旁的 × 将其关闭，关闭最后一个标签会退出应用。

每个标签有独立的网页、前进后退记录和设备模式。新标签沿用当前标签的设备模式。普通标签共享 Cookie 和登录状态。所有标签都使用当前代理设置。浮页重启后打开本地开始页，不恢复上次打开的标签。

## 编辑首页

1. 在开始页的五个图标下方点 **编辑常用网站**。浏览其他网页时，也可以点底栏 **… → 编辑常用网站**。
2. 修改任意一行的名称和网址。可以填域名（如 `example.org`），也可以粘贴完整的 HTTP 或 HTTPS 网址。五行从上到下对应首页从左到右的五个位置。
3. 点 **保存**，已打开的开始页会一起更新，重启后仍然保留。点 **取消** 放弃本次修改。

点 **恢复默认** 可以预览 Google、哔哩哔哩、知乎、小红书和大众点评这组原始入口，点 **保存** 后生效。其他站点会用名称的首字符生成彩色图标，无需联网获取图标。网站列表保存在本机的应用偏好设置中。

地址栏和开始页的关键词搜索使用必应。直接输入域名默认使用 HTTPS，访问本机 localhost 默认使用 HTTP。

## 窗口和设备

文中列出的是默认快捷键。改键后以浮页中的“快捷键与手势”为准。

- **置顶隐身**　点底部左侧的斜线眼睛图标可同时开关置顶与隐身，开启时图标高亮。开启后，鼠标移出窗口就完全隐藏，移回原区域时恢复显示。拖动滑块或调整窗口大小时会等到松手再判断。关闭后同时取消置顶和自动隐藏。
- **不透明度**　拖动底部滑块可在 20% 到 100% 之间调节整个窗口。按 ⌘0 恢复 100%。
- **无边框模式**　点底部 Clash 右侧的虚线矩形，或按 **Shift + Command + J（⇧⌘J）**，收起标题栏、标签栏、地址栏和底栏。再按一次恢复，按 ⌘L 也能恢复并选中地址栏。拖动顶部中央的短横条即可移动窗口，浮页不会拦截 Option 拖动。在 macOS 全屏或分屏下，浮页只切换自己的工具栏和标签栏，窗口外框由系统管理。
- **外观**　点 **… → 外观** 选择跟随系统、浅色或深色。浮页会记住选择，工具栏和本地页面随之切换。网页可根据系统配色偏好调整自己的样式，部分网站有独立的外观设置。
- **设备切换**　点底栏 **Mac** 或 **iPhone**。iPhone 模式采用通用的手机 Safari 浏览器标识，向 WebKit 请求移动版页面，将窗口宽度设为 390 点。窗口仍可调整大小。切回 Mac 时恢复桌面宽度。全屏时切换模式，退出全屏后再调整宽度。网页使用 Mac 上的 WebKit，部分网站可能根据触控、登录偏好等另行选择版式。

**找回隐藏的窗口**　点击程序坞的浮页图标，或点屏幕顶部菜单栏的浮页图标，选择“显示浮页并恢复工具栏”。这会同时退出置顶隐身和无边框模式。每次启动时也会恢复完整窗口。

隐身只改变窗口显示方式。网页仍可能播放声音、联网和保存数据。它不提供无痕浏览或防截屏功能。

## 使用 Clash

1. 在 Mac 上启动 Clash，确认它的 HTTP 端口或混合端口为 `7897`。
2. 点底栏 **Clash** 启用 `127.0.0.1:7897`，开启时按钮高亮。也可以使用菜单栏的“窗口 → 网络代理”。
3. 打开网页，可在 Clash 的连接记录中确认请求。实际走哪个节点、哪些网站直连，由 Clash 的规则决定。
4. 再点一次 **Clash** 会切回“跟随系统”。如果 macOS 自身设置了系统代理，跟随系统时仍会使用该代理。

首次启动默认跟随系统，此后记住选择。Clash 预设使用 HTTP CONNECT。通过 **… → 网络代理 → 自定义代理…** 还可以配置其他 HTTP CONNECT 或 SOCKS5 服务器，输入主机名或 IP 地址和端口即可。当前版本支持无需认证的代理。

指定代理仅影响浮页的 WebKit 网页请求，不修改 macOS 系统设置。切换时浮页会尝试重新载入当前的 GET 页面，后台标签保留内容，后续联网使用新设置。切换前请保存表单中的修改。配置中禁用了代理故障时自动回退到直连。若加载失败，请检查 Clash、端口和网络，按 ⌘R 重试。

macOS 12 和 13 使用系统网络设置，无法在应用内单独指定代理。如需走 Clash，可以在 Clash 中启用系统代理，这也会影响遵循系统设置的其他应用。

## 小红书在两个域名间反复跳转时

切换代理可能改变出口 IP。普通标签仍会沿用原有的 Cookie 和本地存储，两个站点也可能对地区或登录状态作出不同判断。浮页检测到同一标签的主页面在 `xiaohongshu.com` 和 `rednote.com` 之间 15 秒内自动切换 4 次时，会暂停加载，显示本地恢复页。正常的单次跳转仍会通过。

1. 先保持当前代理、节点和设备不变。点底栏 **… → 用临时会话打开小红书**，也可以在暂停页点 **临时会话**。
2. 新标签标题带有“临时 · ”。它从小红书首页开始，使用独立的内存存储，不读取或清除普通标签的登录数据。如果临时会话能正常打开，旧站点数据或登录状态可能参与了循环，仅凭这一步无法确定具体是哪条 Cookie。若原页面是笔记链接，可在临时标签中再粘贴同一地址对比。
3. 若临时会话也循环，在 Clash 连接记录里确认两个域名及其子域名是否使用同一出口，留意其中一边直连、另一边走代理的情况。调整后回到暂停页，按 ⌘R 重试原来的 GET 地址，或手动选择小红书、RedNote 入口。

从临时标签按住 ⌘ 点击链接，或由该网页弹出的标签，都沿用该临时会话。关闭这一组标签即可结束会话。**＋** 和 ⌘T 始终新建普通标签。临时会话与窗口的置顶隐身开关相互独立。

## 自定义快捷键

按 **⌘/**，或点底栏 **… → 快捷键与手势**。无边框时也能从屏幕顶部的“浮页”菜单打开。应用内提供 21 项可配置操作。

1. 点操作右侧的键位，按住 Command、Control 或 Option 中的至少一个，可加 Shift，再按字母、数字、常用标点或方向键。Tab 可配合 Control 或 Control + Shift。
2. 录入成功后即时生效，重启后保留。冲突时提示已占用的操作，旧设置保持不变。要交换两项快捷键，可以先清除其中一项。
3. 录制中按 Esc 取消，按 Delete 清除当前绑定。“恢复全部默认…”会在确认后还原全部键位。
4. 主菜单、按钮提示及开始页会同步更新。标签页切换的两组快捷键可分别修改或清除。如果清除了无边框快捷键，仍能通过“窗口 → 无边框模式”恢复。

快捷键只在浮页中生效。macOS 常用的编辑、最小化、隐藏和退出快捷键保持固定。浮页能检查应用内的重复绑定，系统或第三方软件抢先处理的快捷键可能无法录入或触发。仅移入隐身窗口时，请先点击窗口以获得键盘焦点。

### 默认快捷键

| 操作 | 快捷键 |
| --- | --- |
| 新建、关闭当前标签 | ⌘T、⌘W |
| 下一个标签 | Control + Tab 或 ⇧⌘] |
| 上一个标签 | Control + Shift + Tab 或 ⇧⌘[ |
| 在新标签打开链接 | ⌘ 点击链接 |
| 聚焦地址栏 | ⌘L |
| 回到开始页 | ⇧⌘L |
| 后退、前进 | ⌘[、⌘] |
| 重新载入或停止 | ⌘R |
| 切换 Mac、iPhone | ⌘1、⌘2 |
| 开关置顶隐身 | ⇧⌘H |
| 开关无边框模式 | ⇧⌘J |
| 恢复完全不透明 | ⌘0 |
| 在默认浏览器中打开当前网页 | ⌘O |
| 显示快捷键与手势 | ⌘/ |
| 显示浮页并恢复工具栏、切换 Clash 代理、用临时会话打开小红书 | 默认未绑定，可自行设置 |
| 隐藏、最小化 | ⌘H、⌘M |
| 退出 | ⌘Q |

## 在 Mac 上自行构建

克隆仓库或解压 [FloatPage-2.4-source.zip](https://github.com/jozocai/FloatPage/releases/download/v2.4.0/FloatPage-2.4-source.zip)，进入包含 `build.command` 的目录。使用带 macOS 14 或更新 SDK 的 Apple 命令行开发工具或 Xcode。如果还没有开发工具，可先在终端运行 `xcode-select --install`。

```sh
bash build.command
```

脚本编译 arm64 应用、进行本机临时签名并验证，然后在 Finder 中选中 `build/FloatPage.app`。退出旧版后，将此应用拖入“应用程序”并替换原来的副本。已包含图标，应用本身不需要第三方运行库。

### 测试

在源码目录执行下列命令，分别验证窗口状态、快捷键、标签切换、跳转保护、地址解析、常用网站和代理配置。

```sh
mkdir -p build
clang -std=c11 -Wall -Wextra Tests/behavior.c -o build/behavior && ./build/behavior
clang -std=c11 -Wall -Wextra Tests/redirects.c -o build/redirects && ./build/redirects
clang -fobjc-arc -framework Foundation Tests/address.m Sources/Address.m -o build/address && ./build/address
clang -fobjc-arc -framework Foundation Tests/favorites.m Sources/{Address,Favorites}.m -o build/favorites
./build/favorites --write && ./build/favorites --read
clang -fobjc-arc -framework Foundation -framework WebKit -framework Network Tests/proxy.m Sources/Proxy.m -o build/proxy && ./build/proxy
clang -fobjc-arc -framework Foundation -framework AppKit Tests/bindings.m Sources/Shortcuts.m -o build/bindings
./build/bindings --write && ./build/bindings --read
lipo -archs build/FloatPage.app/Contents/MacOS/FloatPage
codesign --verify --strict --verbose=2 build/FloatPage.app
```

在 Mac 桌面会话中，可以检查标签栏位置、底栏控件、缩放、无边框切换，以及临时会话的 Cookie 隔离和设备模式。会话测试只在两个临时存储中使用测试 Cookie。

```sh
xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit Sources/{FloatingWindow,WindowContent,BrowserView,TabBar,Shortcuts}.m Tests/window.m -o build/window
./build/window
xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit Sources/{Browser,BrowserView,Address,Favorites,Shortcuts}.m Tests/session.m -o build/session
./build/session
```

快捷键测试会打开一个前台窗口，分别在地址栏和本地可编辑网页中发送按键，检查快捷键录入、冲突、改绑、取消、清除、恢复默认、提示更新和长按行为。测试期间请保持窗口位于前台。

```sh
xcrun clang -fobjc-arc -fblocks -framework AppKit -framework Foundation -framework WebKit -framework Network Sources/{Address,Browser,BrowserView,Favorites,FavoritesPanel,FloatingWindow,Proxy,ProxyPanel,ShortcutGuide,Shortcuts,TabBar,WindowContent}.m Tests/shortcuts.m -o build/shortcuts
./build/shortcuts
```

在 macOS 14 或更新版本的桌面会话中，可以使用本地临时监听器测试 WebKit 是否将请求发给指定代理。测试使用保留域名 `route.invalid`，本地监听器只检查握手，不转发流量。HTTP CONNECT 和 SOCKS5 两项都应显示 `target verified, reset verified`。

```sh
xcrun clang -fobjc-arc -fblocks -framework AppKit -framework WebKit -framework Foundation -framework Network Sources/Proxy.m Tests/route.m -o build/route
./build/route
```

用 `node Tests/start.cjs` 和 `node Tests/recovery.cjs` 可检查开始页、跳转暂停页在深浅两种配色下的布局与链接。测试需要 Playwright、Chromium 和 WebKit。要重建图标可使用 Inkscape 及带有 Pillow 的 Python 运行 `python3 Tools/build_icon.py`。
