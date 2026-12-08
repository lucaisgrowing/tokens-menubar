## TokensBar 1.13.2

### Highlights / 主要更新

- **Instant Feedback on "Check for Updates…"**: Clicking "Check for Updates…" from Actions & Settings now jumps straight into the release-notes & hot-update dialog when a new version is found, and pops a visible banner (or alert from the right-click menu) when up to date or offline.
- **GitHub API 403 Rate-Limit Fallback**: Falls back to the unthrottled `/releases/latest` web redirect whenever `api.github.com` hits the 60 req/hr unauthenticated limit, so update checks work reliably behind VPNs and shared IPs.

- **修复「检查更新」在设置页看似无反应的问题**：在操作与设置页点击「检查更新」后，发现新版本直接弹出更新说明与热更新确认框；已是最新或网络异常时立即弹出醒目浮层提示（右键菜单触发则弹窗提示）。
- **新增 GitHub API 403 限流兜底**：当 `api.github.com` 触发未登录每小时 60 次限流时，自动回退解析无频率限制的 `/releases/latest` 重定向地址，VPN / 共享出口 IP 下也能稳定检查更新。

[Full changelog / 完整更新日志](https://github.com/lucaisgrowing/tokens-menubar/blob/v1.13.2/CHANGELOG.md)

## Build and verification / 构建与验证

Universal binary (arm64 + x86_64), macOS 13+. This workflow runs the 142 pure-Swift assertions and 10 native light/dark palette/contrast checks under a blue system-accent preference, compiles the full AppKit/Carbon/Security app on macOS, verifies both CPU slices, bundle metadata and the ad-hoc signature, and packages both `TokensBar.dmg` and `TokensBar.app.zip` before publishing.

由 macOS GitHub Actions 构建；发布前运行 142 项纯 Swift 断言和 10 项原生浅深色调色／对比度检查（系统强调色设为蓝色）、完整编译并校验双架构、包信息和 ad-hoc 签名，同时产出 `TokensBar.dmg` 与 `TokensBar.app.zip`。

## Install / 安装

Download **`TokensBar.dmg`**, double-click to open, and drag `TokensBar.app` into `Applications` (a `TokensBar.app.zip` archive is also attached for in-app self-updates). Requires the [`tokens`](https://github.com/missuo/tokens) CLI installed and logged in. Download the matching native CLI for your Mac architecture.

下载 **`TokensBar.dmg`**，双击打开后将 `TokensBar.app` 拖入右侧 `Applications` 快捷文件夹（同时附带 `TokensBar.app.zip` 供应用内就地更新使用）；需要安装并登录 [`tokens`](https://github.com/missuo/tokens) CLI，CLI 架构应与 Mac 匹配。

This app is ad-hoc signed, not Developer ID signed or notarized. macOS may block opening an internet download. If you trust this release, use the opening exception in System Settings → Privacy & Security when available. Alternatively remove this app's quarantine flag only:

这个包使用 ad-hoc 签名，没有 Developer ID 签名或 Apple 公证。macOS 可能拦截下载的 App；确认信任此发布后，可在「系统设置 → 隐私与安全性」允许打开，或只移除此 App 的隔离标记：

```bash
xattr -dr com.apple.quarantine /Applications/TokensBar.app
open /Applications/TokensBar.app
```

MIT licensed. Credits to [missuo/tokens](https://github.com/missuo/tokens) and [junhoyeo/tokscale](https://github.com/junhoyeo/tokscale). TokensBar is an unofficial menu bar front end, not affiliated with tokens.ci.
