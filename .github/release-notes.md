## TokensBar 1.14.0

### Highlights / 主要更新

- **Native macOS Liquid Glass Redesign**: Rebuilt the main panel, Settings page, Model/Tool distribution donut, and annual contribution heatmap in native SwiftUI Liquid Glass (`FloatingGlassWindow` + `.glassEffect` + `GlassEffectContainer`), with luminous pastel accents, micro-aurora glow, single-layer dark inset reading cards (No Glass-on-Glass), and full 4-state OS/Accessibility fallbacks.
- **Live Glass Effect Controls**: Switch between **Frosted** (behind-window blur that softens bright white documents) and **Pure** (unblurred `.glassEffect(.clear)` optical refraction), and drag the real-time **0%–100% Scrim Depth** slider in Settings.
- **Top Version Badge & Update Banners**: Update-check and status notices now appear cleanly at the top of the panel right below the header, with a clickable `v1.14.0` version badge in the top-right corner of Settings.
- **Unified Panel-First Menu Bar**: Removed the legacy right-click plain `NSMenu` fallback; all controls live cleanly inside the Liquid Glass panel (`⋯`).

- **原生 macOS Liquid Glass 全面视觉重构**：遵循 `Liquid-Glass-Design-Spec` 重构主面板、设置页、模型/工具分布环图与年度贡献热力图；采用无边框透明悬浮窗、`.glassEffect` + `GlassEffectContainer` 光学编组、荧光柔和色板、暗色微极光与单层暗色内嵌卡（拒绝玻璃叠玻璃），完整支持 macOS 26+ 原生玻璃 / 旧系统材质 / 降低透明度 / 减弱动态效果四态降级。
- **实时「玻璃效果」调节**：设置页新增 **磨砂 / 清透** 材质切换（磨砂柔化背后白色文档防透字 vs 纯清透光学折射）以及 **0%–100% 连续底色浓度滑块**，拖动实时生效并自动持久化。
- **顶部版本胶囊与通知横幅**：版本检查与提交反馈移至顶栏正下方，设置页右上角常驻可点击版本号胶囊；底部左侧胶囊专注显示同步时间与估算状态。
- **精简菜单栏交互**：移除菜单栏图标右键弹出旧版简易文本菜单，所有功能与设置统一收口在液态玻璃面板中。

[Full changelog / 完整更新日志](https://github.com/lucaisgrowing/tokens-menubar/blob/v1.14.0/CHANGELOG.md)

## Build and verification / 构建与验证

Universal binary (arm64 + x86_64), macOS 13+. This workflow runs the 151 pure-Swift assertions and 10 native light/dark palette/contrast checks under a blue system-accent preference, compiles the full SwiftUI/AppKit/Carbon/Security app on macOS, verifies both CPU slices, bundle metadata and the ad-hoc signature, and packages both `TokensBar.dmg` and `TokensBar.app.zip` before publishing.

由 macOS GitHub Actions 构建；发布前运行 151 项纯 Swift 断言和 10 项原生浅深色调色／对比度检查（系统强调色设为蓝色）、完整编译并校验双架构、包信息和 ad-hoc 签名，同时产出 `TokensBar.dmg` 与 `TokensBar.app.zip`。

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
