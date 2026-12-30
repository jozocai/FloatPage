#!/bin/bash
# macOS local build, using only Apple's command line tools and system frameworks.
set -euo pipefail
cd "$(dirname "$0")"
umask 022
archs=(arm64 x86_64)
reveal=1
while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-reveal) reveal=0 ;;
        --arch)
            case "${2:-}" in
                arm64|x86_64) archs=("$2") ;;
                universal) archs=(arm64 x86_64) ;;
                *) echo "请指定 --arch universal、--arch arm64 或 --arch x86_64。" >&2; exit 64 ;;
            esac
            shift ;;
        *) echo "用法  bash build.command [--arch universal|arm64|x86_64] [--no-reveal]" >&2; exit 64 ;;
    esac
    shift
done
if [[ "$(uname -s)" != Darwin ]]; then
    echo "请在 macOS 12 或更高版本上运行此脚本。" >&2
    exit 1
fi
if ! xcrun --find clang >/dev/null 2>&1; then
    echo "请先在终端运行 xcode-select --install，安装完成后再试。" >&2
    exit 1
fi
app="$PWD/build/FloatPage.app"
executable="$app/Contents/MacOS/FloatPage"
flags=()
for cpu in "${archs[@]}"; do flags+=(-arch "$cpu"); done
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Resources/Start.html Resources/Redirect.html Resources/AppIcon.icns "$app/Contents/Resources/"
xcrun --sdk macosx clang "${flags[@]}" -mmacosx-version-min=12.0 \
    -O2 -fobjc-arc -fblocks -Wall -Wextra -Wno-unused-parameter \
    -framework AppKit -framework Foundation -framework WebKit -framework Network \
    Sources/*.m -o "$executable"
xcrun lipo "$executable" -verify_arch "${archs[@]}"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --all-architectures --strict --verbose=2 "$app"
echo "已生成 $app（$(xcrun lipo -archs "$executable")）"
if [[ "$reveal" == 1 ]]; then /usr/bin/open -R "$app"; fi
