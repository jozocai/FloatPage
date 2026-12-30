#!/bin/bash
# macOS local build, using only Apple's command line tools and system frameworks.
set -euo pipefail
cd "$(dirname "$0")"
umask 022
if [[ "$(uname -s)" != Darwin ]]; then
    echo "请在 macOS 12 或更高版本上运行此脚本。" >&2
    exit 1
fi
if ! xcrun --find clang >/dev/null 2>&1; then
    echo "请先在终端运行 xcode-select --install，安装完成后再试。" >&2
    exit 1
fi
app="$PWD/build/FloatPage.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Resources/Start.html Resources/Redirect.html Resources/AppIcon.icns "$app/Contents/Resources/"
xcrun --sdk macosx clang -arch arm64 -mmacosx-version-min=12.0 \
    -O2 -fobjc-arc -fblocks -Wall -Wextra -Wno-unused-parameter \
    -framework AppKit -framework Foundation -framework WebKit -framework Network \
    Sources/*.m -o "$app/Contents/MacOS/FloatPage"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict --verbose=2 "$app"
echo "已生成 $app"
if [[ "${1:-}" != "--no-reveal" ]]; then /usr/bin/open -R "$app"; fi
