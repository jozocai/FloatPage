# 构建与测试

从仓库根目录开始。两个版本共用 `Resources` 中的本地网页。

## Windows x64

使用 Node.js 22.12 或更新版本和 npm。Windows 界面基于 Electron。构建脚本也可以在 macOS 和 Linux 运行。

```sh
cd Windows
npm ci
npm test
npm run build
```

输出为 `build/FloatPage-2.5.1-Windows-x64.zip`。第一次构建时会下载对应版本的 Windows 运行时。解压时保留整个 FloatPage 文件夹。

在开发机上用 `npm start` 启动。在有图形桌面的环境中可另装 Playwright 做集成测试，测试使用独立配置和本机 HTTP 服务。

```sh
npm install --no-save --package-lock=false playwright
node tests/desktop.cjs
```

## macOS 通用版

使用带 macOS 14 或更新 SDK 的 Apple 命令行工具或 Xcode。首次使用可以运行 `xcode-select --install`。

```sh
bash build.command
```

默认生成 `build/FloatPage.app`，支持 Intel 和 Apple 芯片。只构建某一种架构时，使用 `bash build.command --arch x86_64` 或 `bash build.command --arch arm64`。正式发布参阅[签名与公证](../Tools/RELEASE.md)。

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
