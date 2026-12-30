# 浮页的签名与公证

**只在自己的 Apple 芯片 Mac 上使用**，可以在源码目录执行 `bash build.command`，将本地编译的 `build/FloatPage.app` 拖到“应用程序”。本机临时签名无需开发者账号，不会向 Apple 提交应用。

**分发给其他用户**，每个新版都应使用同一开发团队的 Developer ID Application 证书签名并提交 Apple 公证。通过验证后，macOS 仍可能在首次打开下载的应用时显示常规确认框。

发布者需要 Mac、带 macOS 14 或更新 SDK 的 Xcode、有效的 Developer ID Application 证书及对应私钥，以及已通过 `xcrun notarytool store-credentials` 保存的钥匙串配置。下面两个值分别替换为证书完整名称和配置名。无需把密码、私钥或令牌写入项目。

```bash
export DEVELOPER_ID_APPLICATION='Developer ID Application: Example Company (ABCDEFGHIJ)'
export NOTARYTOOL_PROFILE='FloatPage-Notary'
bash Tools/release.sh --notarize
```

这条命令会重新构建应用，启用强化运行时和安全时间戳，将签名应用的 ZIP 上传至 Apple。公证通过后，脚本会把票据附加到应用，重新打包并解压验证签名、票据和 Gatekeeper 评估结果。验证成功后只需分发 `build/FloatPage-<版本>-AppleSilicon-notarized.zip`。脚本不更改系统安全设置。

若公证被拒，用终端输出中的提交 ID 查询原因。

```bash
xcrun notarytool log '<提交 ID>' --keychain-profile "$NOTARYTOOL_PROFILE"
```
