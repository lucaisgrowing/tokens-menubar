## TokensBar 1.13.1

### Highlights / 主要更新

- **Inline Hot-Update Banner & Live Progress**: Surfaces an inline update banner directly inside the main panel (plus a badge dot on `⋯`) when a new version is available, showing live download progress (`%` + fill bar) right up to automatic relaunch.
- **In-App Release Notes Preview**: Displays the release's highlights inside a scrollable view in the confirmation dialog before installing.
- **Privileged `/Applications` Hot-Replace**: Uses native macOS administrator elevation when `/Applications` is read-only for the current user, then relaunches the updated app directly into your menu bar session.

- **主面板内嵌热更新横幅与实时下载进度**：有新版本时直接在主面板顶部浮现「发现新版本 · 立即更新」横幅（同时在 `⋯` 按钮亮起提示点），下载阶段实时显示百分比与进度条并自动热重启。
- **内置更新日志预览**：安装确认弹窗内直接展示新版本更新亮点，看清改了什么再一键重启。
- **支持 `/Applications` 管理员提权热替换**：即使 `/Applications` 对当前账号只读，也可通过 macOS 原生管理员授权完成原地替换并自动拉回当前用户的菜单栏。

[Full changelog / 完整更新日志](https://github.com/lucaisgrowing/tokens-menubar/blob/v1.13.1/CHANGELOG.md)

## Build and verification / 构建与验证

Universal binary (arm64 + x86_64), macOS 13+. This workflow runs the 140 pure-Swift assertions and 10 native light/dark palette/contrast checks under a blue system-accent preference, compiles the full AppKit/Carbon/Security app on macOS, verifies both CPU slices, bundle metadata and the ad-hoc signature, and packages both `TokensBar.dmg` and `TokensBar.app.zip` before publishing.

由 macOS GitHub Actions 构建；发布前运行 140 项纯 Swift 断言和 10 项原生浅深色调色／对比度检查（系统强调色设为蓝色）、完整编译并校验双架构、包信息和 ad-hoc 签名，同时产出 `TokensBar.dmg` 与 `TokensBar.app.zip`。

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
