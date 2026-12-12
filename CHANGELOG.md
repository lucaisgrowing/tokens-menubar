# Changelog

## 1.14.0

### Liquid Glass UI Redesign
- **Native macOS Liquid Glass architecture (`LiquidGlass.swift`, `LiquidGlassPanel.swift`)**: Rebuild the main telemetry panel, Actions & Settings page, Model/Tool distribution chart (`Chart.swift`), and annual contribution heatmap (`Heatmap.swift`) on a transparent borderless `FloatingGlassWindow` following `Duoasa/Liquid-Glass-Design-Spec` — combining native SwiftUI `.glassEffect` + `GlassEffectContainer` controls, luminous pastel accents, micro-aurora refraction, single-layer dark inset reading cards (No Glass-on-Glass), and full 4-state OS & Accessibility fallbacks (macOS 26+ native glass, macOS 14–15 Material, Reduce Transparency high-contrast solid, Reduce Motion).
- **Live Glass Effect controls**: Add a real-time **Glass Effect** block in Settings with a **Frosted / Pure** backdrop toggle (behind-window `hudWindow` blur for bright white documents vs. pure optical `.glassEffect(.clear)`) and a smooth **0%–100% Scrim Depth** slider persisted to `config.json` (`glassBlur`, `glassOpacity`).
- **Top-anchored version badge & update notices**: Move update-check and status feedback banners to the top of the panel right below the header (keeping the bottom-left pill dedicated to fetch timestamp & cost estimate) and place a clickable version badge (`v1.14.0` / `v1.14.0 → vX.Y.Z`) in the top-right corner of Settings.
- **Streamlined menu bar interaction**: Remove the legacy right-click plain `NSMenu` fallback so clicking the status item opens the Liquid Glass panel cleanly, with all actions and preferences unified on the `⋯` Settings page.
- Refresh all English and Chinese 2× Retina README screenshots to showcase the Liquid Glass UI.
- Expand offline pure-Swift regression suite from 142 to 151 assertions (adding `GlassFeatherCurve` curve & continuous-intensity checks). Bundle version 1.14.0 (build 24).

## 1.13.2

### Fixed
- **Visible feedback & direct install on "Check for Updates…"**: Clicking "Check for Updates…" from Actions & Settings now immediately opens the release-notes & hot-update dialog when a newer version is found, and shows a clear floating toast (or alert from the right-click menu) when already up to date or if the check fails — fixing the silent/no-reaction feel on the Actions page.
- **GitHub API 403 rate-limit fallback**: If `api.github.com` returns 403 (shared IP / VPN rate limit), `Updates.check` automatically falls back to resolving the unthrottled `https://github.com/lucaisgrowing/tokens-menubar/releases/latest` redirect so update checks never silently fail.
- Expand offline pure-Swift regression suite from 140 to 142 assertions. Bundle version 1.13.2 (build 23).

## 1.13.1

### Improved
- **Seamless in-app hot updates**: Add a sleek inline update banner right inside the main panel (plus a subtle dot on `⋯`) whenever a new release is ready, show cleaned GitHub release notes in a scrollable sheet before installing, display live download progress (`%` + animated teal fill bar) via `URLSessionDownloadDelegate`, and support native macOS administrator elevation when replacing `/Applications/TokensBar.app` in read-only directories before relaunching as the current user.
- Expand offline pure-Swift regression suite from 135 to 140 assertions. Bundle version 1.13.1 (build 22).

## 1.13.0

### UI & Visual Polish
- **Unified secondary popovers (`Chart.swift`, `Heatmap.swift`)**: Replace grey `NSSegmentedControl` with custom teal gradient `PillSegmentControl` and rounded `PopoverBackButton`, wrap the donut chart, legend, heatmap grid, and readout in elevated cards, add proportional colored backdrop bars to chart legend rows, and update the annual contribution heatmap ramp from grass-green to TokensBar's ocean-teal → luminous emerald-mint palette.
- **Redesigned Share Card (`ShareCard.swift`)**: Upgrade to an atmospheric obsidian-teal (dark) / alabaster-teal (light) telemetry card with a glowing bolt badge, `Top XX%` and flame-streak pills, four elevated KPI tiles, and a bottom model distribution bar with legend.
- **Header refresh, uncommitted dot & transitions (`Panel.swift`)**: Add a 1-click Refresh (`↻`) button in the panel header, a luminous mint indicator dot on Submit when this Mac has unsubmitted live tokens, smooth crossfade transitions between panel pages (respecting Reduce Motion), and keyboard shortcuts (`Esc` close, `⌘R` refresh, `⌘S` submit, `Tab` switch board, `⌘,` settings).

### Features
- **Models / Tools (Clients) breakdown**: Add a 1-click `Models | Tools` switcher on the main panel breakdown card and inside the Chart popover (for both Today and Lifetime) using existing API contribution data with zero extra requests.
- **Token composition bar & week-over-week trend**: Show today's Input / Output / Cache / Reasoning segmented bar in the hero card (with exact counts on hover) and a 7-day week-over-week percentage delta badge (`+XX%` / `−XX%`) on the 7-day activity card.
- **Notch-friendly icon-only mode & budget ring**: Allow disabling all text metrics in Menu Bar settings for an icon-only status item, and draw a crisp 18×18 circular budget progress ring around the menu-bar bolt whenever a daily USD budget is active.
- **Compact mode, refresh interval, global shortcut & budget alerts**: Add Compact Panel mode (hiding the 7-day chart & token mix bar for smaller displays), `1m / 5m / 10m` Auto Refresh pills, an optional Carbon global shortcut (`⌥⇧T`) requiring zero Accessibility permissions, once-per-threshold daily macOS notifications at 100% and 150% budget, and a clickable `serve off` pill to copy `brew services start tokens`.
- **Styled DMG installer**: Package `TokensBar.dmg` alongside `TokensBar.app.zip` in GitHub Releases with custom 1×+2× Retina artwork, volume icon, and `Applications` drop target.
- Expand offline pure-Swift regression suite from 126 to 135 assertions. Bundle version 1.13.0 (build 21).

## 1.12.1

### Improved & Fixed
- **Skip unnecessary leaderboard scans**: Read `user.isPrivate` from `GET /api/users/<name>` and gate `/api/leaderboard` pagination — private accounts skip public board scans (and show a clear private-account note instead of "Rank unavailable"), unranked all-time accounts skip all-time scans, and days with zero submitted usage skip today's board scan.
- **HTTP 429 rate-limit backoff**: Parse `Retry-After` (delta-seconds and HTTP-date) with exponential fallback (`60s → 120s → 240s → 480s → 600s`), pause automatic polling/panel-open refreshes during cooldown, show the next retry clock time, and immediately abort leaderboard pagination on 429 while preserving valid profile data.
- **Structured `tokens status --json` parsing**: Prefer `tokens status --json` over plain-text regex matching (with text fallback for older CLIs), surfacing `tokens serve` sync intervals in Actions & Settings and falling back to CLI-reported `auth.username` when `credentials.json` is absent.
- **Private-account read-token UX**: Show configured status (`configured`) in Actions & Settings and the right-click menu, make 404/401 footer errors directly clickable to open the read-token dialog, add a quick `Open tokens.ci Settings…` link button inside the dialog, and gently confirm tokens that do not start with `tkr_`.
- Expand offline pure-Swift regression suite from 101 to 126 assertions. Bundle version 1.12.1 (build 20).

## 1.12.0

### Redesigned UI & App Icon
- Redesign the macOS AppIcon (`Tools/make-icon.swift`, `Resources/AppIcon.icns`, `docs/icon.png`) into a text-free deep obsidian-teal squircle with ascending emerald-mint telemetry bars and a sculpted luminous lightning bolt.
- Upgrade the dropdown panel to an elevated card hierarchy (hero telemetry card with cost & prompt cache-hit badges, unified mini-leaderboard + 7-day pace card, elevated dual KPI cards, unified 7-day bar card, month + flame-streak card, and inline proportional bars for today's models).
- Replace the 99%–100% single-bar leaderboard progress with a live **3-row Mini-Leaderboard Ladder** showing the rival directly above (`+gap`), your highlighted row, and the trailing rival below (`−lead`), plus a percentile badge (`Top XX%`) and a 1-click Today / All-time board switcher.
- Add an ease-out reveal animation with a one-shot leading-edge sheen & specular sweep on the Today / 7-day average bar (interruptible on live updates, automatically disabled when Reduce Motion is enabled).
- Redesign Actions & Settings into macOS Sequoia inset grouped cards with soft-tinted icon badges, inline **Menu Bar Display** multi-toggle pills (`Tokens` / `Cost` / `Rank`), and a **Daily Cost Budget** dialog persisted directly to `config.json`.
- Add back navigation (`‹`) on the chart & contributions popovers and an in-popover Today / Lifetime switcher on the model distribution chart.
- Add a pill backing behind the footer status stamp for legibility over dark wallpapers.

### Added & Fixed
- Compute and display UTC active-day streaks (panel, heatmap summary, and share card) and prompt cache-hit rate (hero card, tooltip, and heatmap day readout) from existing contribution fields with zero extra API calls.
- Watch `~/.config/tokens-menubar` and `~/.config/tokens` for hot-reloading `config.json` and `credentials.json` without restarting TokensBar.
- Detect local `tokens` CLI version, background `tokens serve` status, and upstream `missuo/tokens` releases; surface a 1-click copyable upgrade command when the CLI is outdated.
- Fix leaderboard page-boundary `#101`/`#201` missing `above` neighbour, jump directly to the target page using `user.rank` (removing the 600-user cap), and fall back to `user.rank` on the Share Card (also auto-fitting large 10B+ token counts without truncation).
- Add `NSWorkspace.didWakeNotification` and `NWPathMonitor` network-recovery refreshes, timer coalescing tolerances, `refreshLocal` re-entrancy/throttling (decoupling `--week`/`--month` scans), cached `DateFormatter`s and `CLI.binary()`, shared `URLSession`s, dynamic `User-Agent`, and `config.apiBase` support in `Embed` / `ShareCardView`.
- Verify `SHA256SUMS.txt` and `CFBundleIdentifier` in the in-place updater (`Installer.swift`) and self-clean the temporary swap script.
- Expand offline pure-Swift regression suite from 76 to 101 assertions. Bundle version 1.12.0 (build 19).

## 1.11.1

### Fixed
- Restore the original deep-green accent from the pre-1.11 screenshots for buttons, selected settings, ranking/average bars, activity bars, header icon, informational feedback and share-card emphasis. App accents no longer follow the system's blue (or other) accent preference.
- Preserve the original light/dark hues; lift small green text in dark mode for legibility. Keep semantic error/success colors and categorical model colors distinct.
- Keep the existing typography, layout and functionality unchanged. Bundle version 1.11.1 (build 18).
- Refresh both READMEs and native macOS screenshots to match this release. Still ad-hoc signed and not notarized; native rendering is not manual interaction/Keychain/live-CLI acceptance testing.

## 1.11.0

### Improved
- Refine the existing teal light/dark interface without removing or reordering its modules: 360pt panel, spacing, card proportions, clearer progress bars and chart details.
- Retain the original macOS system font declarations, sizes and weights; distinguish local Mac data from all-device submitted data, UTC days and estimated costs.
- Add immediate press feedback with drag-out cancellation, interruptible chart transitions, reduced-motion support and stronger opaque/high-contrast presentation when requested by the system.
- Display nonzero model shares below one percent as `<1%`.

### Fixed
- Support optional private-account read tokens using a secure field, macOS Keychain and HTTPS Bearer authorization. Scope stored tokens to username/API origin; do not include them in public leaderboard requests or follow authenticated redirects.
- Separate last successful fetch, attempted refresh, server submission and local scan times. Preserve valid cached data on errors; do not label failed refreshes as newly fetched data.
- Differentiate network, invalid-response, authentication, not-found, rate-limit and other HTTP failures. A 404 is not treated as zero usage.
- Enforce a 60-second minimum API polling interval; retain the 300-second default.
- Avoid false first-place/not-ranked claims when leaderboard coverage is incomplete.
- Correct obsolete CLI commands in both READMEs. Keep the existing `tokens submit --dry-run` text-based data path and add 45 pure-Swift parser/formatting assertions. The daily/model API endpoint was already in use, not newly introduced here.

### Packaging and verification
- Bump bundle version to 1.11.0 (build 17).
- Run regression tests and universal macOS compilation before packaging; verify bundle metadata, both CPU slices and ad-hoc signature before a release can be published.
- Refuse to overwrite an existing release. Attach `TokensBar.app.zip` and SHA-256 checksums only after verification.
- This remains an ad-hoc-signed, non-notarized distribution for macOS 13+. Automated compilation and bundle checks do not constitute interactive UI, Keychain or live-account testing.

Project naming and attribution already followed the maintainer's feedback. Inclusion of a TokensBar link in the upstream project remains the upstream maintainer's decision.
