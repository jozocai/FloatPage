#!/bin/bash
# 仅供发布者主动运行。普通本机构建只需 bash build.command。
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset CDPATH

if [[ $# -ne 1 || "${1:-}" != "--notarize" ]]; then
    echo "此命令会将签名后的应用提交给 Apple 公证。请先阅读 Tools/RELEASE.md。" >&2
    echo "用法  bash Tools/release.sh --notarize" >&2
    exit 64
fi
if [[ "$(uname -s)" != Darwin ]]; then
    echo "请在装有 Apple 开发工具的 Mac 上运行。" >&2
    exit 1
fi
: "${DEVELOPER_ID_APPLICATION:?请设置 Developer ID Application 证书完整名称}"
: "${NOTARYTOOL_PROFILE:?请设置已保存的 notarytool 钥匙串配置名}"
if [[ "$DEVELOPER_ID_APPLICATION" != 'Developer ID Application: '?* ]]; then
    echo "请使用完整的 Developer ID Application 签名身份。" >&2
    exit 1
fi
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null

cd "$(dirname "$0")/.."
version="$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)"
[[ "$version" =~ ^[0-9]+([.][0-9]+){0,2}$ ]] || { echo "应用版本号无效。" >&2; exit 1; }
out="$PWD/build/FloatPage-$version-macOS-notarized.zip"
if [[ -e "$out" || -L "$out" ]]; then
    echo "已有同名发布包，请先移走该文件或更新版本号。$out" >&2
    exit 1
fi

# 在独立目录中从源码重新构建，避免打包旧产物或替换本机安装包。
mkdir -p build
work="$(mktemp -d "$PWD/build/.release.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cp build.command Info.plist "$work/"
cp -R Sources Resources "$work/"
(cd "$work" && bash build.command --arch universal --no-reveal)
app="$work/build/FloatPage.app"
codesign --force --sign "$DEVELOPER_ID_APPLICATION" --timestamp --options runtime "$app"
codesign --verify --all-architectures --deep --strict --verbose=2 "$app"

echo "正在提交签名应用并等待 Apple 公证结果…"
ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submit.zip"
receipt="$work/notary.json"
if ! xcrun notarytool submit "$work/submit.zip" --keychain-profile "$NOTARYTOOL_PROFILE" \
        --wait --output-format json > "$receipt"; then
    cat "$receipt" >&2
    echo "提交或等待公证失败，未发布安装包。" >&2
    exit 1
fi
cat "$receipt"
status="$(plutil -extract status raw -o - "$receipt")"
if [[ "$status" != Accepted ]]; then
    echo "Apple 未通过公证，请使用上方提交 ID 查看日志。" >&2
    exit 1
fi

# 票据附在 .app 上。重新压缩后验证实际交付给用户的副本。
xcrun stapler staple "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" "$work/release.zip"
ditto -x -k "$work/release.zip" "$work/check"
verified="$work/check/FloatPage.app"
xcrun lipo "$verified/Contents/MacOS/FloatPage" -verify_arch arm64 x86_64
codesign --verify --all-architectures --deep --strict --verbose=2 "$verified"
xcrun stapler validate "$verified"
spctl --assess --type execute --verbose=2 "$verified"
mv "$work/release.zip" "$out"
echo "发布包已通过验证。$out"
