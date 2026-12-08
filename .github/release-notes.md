## TokensBar 1.13.0

### Highlights / 主要更新

- **Unified Popover UI & Teal Heatmap**: Replaces `NSSegmentedControl` in the Chart and Contributions popovers with custom teal gradient pill controls and elevated cards, adds proportional backdrop bars to chart legends, and updates the contribution heatmap to TokensBar's ocean-teal → luminous emerald-mint palette.
- **Redesigned Share Card**: New obsidian-teal (dark) & alabaster-teal (light) stats card with `Top XX%` and streak badges, four glass KPI tiles, and a full-width model distribution strip.
- **Models / Tools Switch, Token Mix & Weekly Trend**: Switch between per-model and per-tool (`Clients`) breakdowns in the panel and chart popover, inspect today's Input / Output / Cache / Reasoning bar, and see 7-day week-over-week deltas (`+XX%` / `−XX%`).
- **Icon-Only Mode, Budget Ring & Alerts**: Supports an icon-only menu bar for notched MacBooks, draws a live circular budget progress ring around the menu-bar bolt, and sends macOS notifications when daily spend crosses 100% or 150%.
- **Compact Mode, Shortcuts & Styled `.dmg`**: Adds Compact Panel mode, `1m / 5m / 10m` Auto Refresh pills, a 1-click header Refresh button, panel keyboard shortcuts (`Esc`, `⌘R`, `⌘S`, `Tab`, `⌘,`), an optional global `⌥⇧T` shortcut, and a Retina drag-to-Applications **`TokensBar.dmg`** installer.

- **二级弹窗全面统一视觉与深青热力图**：模型环形图与年度贡献热力图全部升级为立体卡片 + 自定义青绿渐变胶囊切换控件，图例补齐比例底条，年度热力图色阶升级为 TokensBar 专属深青→翠绿渐变。
- **战绩卡焕新重制**：深青曜石玻璃渐变（深色）与冰青卡片（浅色）双套主题，内置发光闪电徽章、`Top XX%` 与连胜火焰徽章、4 张数据卡片及底部模型分布彩条。
- **「模型 / 工具」切换、Token 构成条与周环比**：主面板与环形图均支持按模型 / 按工具（Clients）一键切换，主卡片新增输入/输出/缓存/思考分段构成条，近 7 天卡片新增本周较上周环比徽章。
- **刘海屏纯图标模式、预算微进度环与系统通知**：支持菜单栏全关进入纯图标极简模式；开启每日预算后在菜单栏图标外圈绘制实时进度环，并在首次突破 100% / 150% 时弹出 macOS 通知。
- **紧凑面板、快捷键与专属 `.dmg` 安装器**：新增紧凑模式、刷新频率胶囊（`1m / 5m / 10m`）、顶部一键刷新、面板快捷键（`Esc` / `⌘R` / `⌘S` / `Tab` / `⌘,`）、可选全局快捷键 `⌥⇧T`，以及带定制 Retina 拖拽引导界面的 **`TokensBar.dmg`** 安装包。

[Full changelog / 完整更新日志](https://github.com/lucaisgrowing/tokens-menubar/blob/v1.13.0/CHANGELOG.md)

## Build and verification / 构建与验证

Universal binary (arm64 + x86_64), macOS 13+. This workflow runs the 135 pure-Swift assertions and 10 native light/dark palette/contrast checks under a blue system-accent preference, compiles the full AppKit/Carbon/Security app on macOS, verifies both CPU slices, bundle metadata and the ad-hoc signature, and packages both `TokensBar.dmg` and `TokensBar.app.zip` before publishing.

由 macOS GitHub Actions 构建；发布前运行 135 项纯 Swift 断言和 10 项原生浅深色调色／对比度检查（系统强调色设为蓝色）、完整编译并校验双架构、包信息和 ad-hoc 签名，同时产出 `TokensBar.dmg` 与 `TokensBar.app.zip`。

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
