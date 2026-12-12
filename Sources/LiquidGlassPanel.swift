// Native macOS Liquid Glass Main Panel & Actions/Settings Page, following
// Duoasa/Liquid-Glass-Design-Spec:
//   - Clear glass outer shell (radius.2xl = 22pt continuous) + adjustable dark feather
//   - Low-frequency micro-aurora refraction layer (activeEmerald / brandBlue / warningAmber)
//   - Single-layer dark inset reading cards (rgba(0,0,0,0.22) + 0.5pt white 0.07) — NO glass-on-glass
//   - Interactive glass controls optically grouped with GlassEffectContainer
//   - Full 4-state OS & accessibility fallback matrix

import AppKit
import SwiftUI

final class PanelStore: ObservableObject {
    @Published var data = PanelData()
    @Published var page: PanelPage = .main
    @Published var notice: (message: String, kind: PanelNotice)? = nil
    @Published var hoveredDay: Int? = nil
    @Published var hoveredHint: String? = nil
    @Published var avgAnimatedProgress: CGFloat = 0
    @Published var avgShimmerPhase: CGFloat = -1
    @Published var reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    @Published var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published var increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast

    var onAction: ((PanelAction) -> Void)?
    private var noticeHide: DispatchWorkItem?
    private var shimmerWork: DispatchWorkItem?
    private var a11yObserver: NSObjectProtocol?

    init() {
        a11yObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.syncAccessibility()
        }
    }

    deinit {
        if let obs = a11yObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    func syncAccessibility() {
        reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    var targetAvgProgress: CGFloat {
        let avg = data.todayIsServer ? data.avgTokens : 0
        let ratio = avg > 0 ? Double(data.todayTokens) / avg : 0
        return CGFloat(min(1, max(0, ratio / 2)))
    }

    func animateAvgIn() {
        shimmerWork?.cancel()
        let target = targetAvgProgress
        if reduceMotion || target <= 0 {
            avgAnimatedProgress = target
            avgShimmerPhase = -1
            return
        }
        avgAnimatedProgress = 0
        avgShimmerPhase = -1
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.44)) {
            avgAnimatedProgress = target
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.reduceMotion else { return }
            self.avgShimmerPhase = 0
            withAnimation(.easeInOut(duration: 0.42)) {
                self.avgShimmerPhase = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.46) { [weak self] in
                self?.avgShimmerPhase = -1
            }
        }
        shimmerWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: work)
    }

    func setStaticForSnapshot(hoverDay: Int?) {
        shimmerWork?.cancel()
        avgAnimatedProgress = targetAvgProgress
        avgShimmerPhase = -1
        hoveredDay = hoverDay
    }

    func flashNotice(_ message: String, kind: PanelNotice) {
        noticeHide?.cancel()
        if reduceMotion {
            notice = (message, kind)
        } else {
            withAnimation(.easeOut(duration: 0.16)) { notice = (message, kind) }
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.reduceMotion {
                self.notice = nil
            } else {
                withAnimation(.easeOut(duration: 0.25)) { self.notice = nil }
            }
        }
        noticeHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }
}

// MARK: - Root Shell View

struct LiquidGlassPanelRootView: View {
    @ObservedObject var store: PanelStore

    private var auroraPreset: LGAuroraPreset {
        if store.page == .menu { return .brandBlue }
        if store.data.budgetSeverity >= 1 { return .warningAmber }
        return .activeEmerald
    }

    var body: some View {
        LiquidGlassShell(aurora: auroraPreset, cornerRadius: LG.radius2XL) {
            ZStack(alignment: .top) {
                if store.page == .main {
                    LiquidGlassMainPage(store: store)
                        .transition(store.reduceMotion ? .identity : .opacity)
                } else {
                    LiquidGlassSettingsPage(store: store)
                        .transition(store.reduceMotion ? .identity : .opacity)
                }

                if let n = store.notice {
                    noticeBanner(n.message, kind: n.kind)
                        .padding(.horizontal, 12)
                        .padding(.top, 48)
                        .transition(store.reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(store.reduceMotion ? nil : LG.stageTransition, value: store.page)
        }
        .frame(width: PanelView.width)
        .environment(\.lgReduceTransparency, store.reduceTransparency)
        .environment(\.lgReduceMotion, store.reduceMotion)
        .environment(\.lgIncreaseContrast, store.increaseContrast)
        .environment(\.lgFeatherPreset, store.data.glassClarity)
        .environment(\.lgGlassOpacity, store.data.glassOpacity)
        .environment(\.lgGlassBlur, store.data.glassBlur)
    }

    private func noticeBanner(_ message: String, kind: PanelNotice) -> some View {
        let tint: Color = kind == .failure ? LG.coral : (kind == .success ? LG.emerald : LG.blue)
        let shape = RoundedRectangle(cornerRadius: LG.radiusMD, style: .continuous)
        return HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
                .shadow(color: tint.opacity(0.75), radius: 3)
            Text(message)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(LG.inkPrimary)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            shape.fill(Color.black.opacity(store.reduceTransparency ? 0.90 : 0.72))
        )
        .overlay(shape.strokeBorder(tint.opacity(0.55), lineWidth: 0.75))
        .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 4)
    }
}

// MARK: - Page 1: Main Telemetry Dashboard

private struct LiquidGlassMainPage: View {
    @ObservedObject var store: PanelStore

    @State private var hoverHero = false
    @State private var hoverSecondary = false
    @State private var hoverWeek = false
    @State private var hoverModels = false
    @State private var hoverUpdate = false
    @State private var hoverTokenFix = false

    private var d: PanelData { store.data }
    private var secondaryMode: RankMode { d.primaryMode == .today ? .allTime : .today }
    private var showingClients: Bool { d.breakdownDimension == .clients && !d.todayClients.isEmpty }
    private var slices: [ChartDatum] {
        let src = showingClients ? d.todayClients : d.models
        return chartSlices(src, metric: .tokens)
    }

    private func emit(_ action: PanelAction) { store.onAction?(action) }
    private func setHint(_ text: String?) { store.hoveredHint = text }

    var body: some View {
        VStack(alignment: .leading, spacing: d.compactMode ? 7 : 8) {
            headerBar

            if d.updateWaiting || d.updateProgress != nil {
                updateBanner
            } else if let tr = d.transient, !tr.isEmpty {
                transientBanner(tr, kind: d.noticeKind)
            }

            heroCard
            progressAndAverageCard
            dualKPICards

            if !d.compactMode {
                sevenDayCard
            }

            if d.monthCost > 0 || d.activeDays > 0 {
                monthAndStreakCard
            }

            breakdownCard
            footerArea
        }
        .padding(12)
    }

    // MARK: Header (Layer 4 Glass Controls wrapped in LGGlassGroup)

    private var headerBar: some View {
        HStack(spacing: 8) {
            Button(action: { emit(.profile) }) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
                            .fill(LG.emerald.opacity(0.20))
                            .overlay(
                                RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
                                    .strokeBorder(LG.emerald.opacity(0.40), lineWidth: 0.5)
                            )
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(LG.emerald)
                    }
                    .frame(width: 24, height: 24)

                    Text(d.username.isEmpty ? t("state.notLoggedIn") : "@" + d.username)
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundColor(LG.inkPrimary)
                        .lineLimit(1)
                        .lgGlassTextShadow()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(LG.inkTertiary)
                }
            }
            .buttonStyle(.plain)
            .onHover { h in
                setHint(h ? t("hint.profile") : nil)
                if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }

            Spacer(minLength: 4)

            LGGlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    LGCircularGlassIconButton(
                        symbol: "arrow.clockwise",
                        tintColor: d.serverLoading ? LG.emerald : nil,
                        helpText: t("hint.refreshNow")
                    ) { emit(.refresh) }

                    LGCircularGlassIconButton(
                        symbol: "calendar",
                        helpText: t("hint.contrib")
                    ) { emit(.history) }

                    LGCircularGlassIconButton(
                        symbol: "ellipsis",
                        badgeColor: (d.updateWaiting && d.updateProgress == nil) ? LG.blue : nil,
                        helpText: t("hint.menu")
                    ) { emit(.menuPage) }
                }
            }
        }
    }

    // MARK: Inline Hot-Update Banner

    private var updateBanner: some View {
        let ver = d.updateLatest ?? ""
        let shape = RoundedRectangle(cornerRadius: LG.radiusMD, style: .continuous)
        return Button(action: { if d.updateProgress == nil { emit(.updates) } }) {
            ZStack(alignment: .leading) {
                if let prog = d.updateProgress {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(LG.blue.opacity(0.28))
                            .frame(width: max(8, geo.size.width * CGFloat(min(1, max(0, prog)))))
                    }
                    .clipShape(shape)
                }
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LG.blue)
                    if let prog = d.updateProgress {
                        let pct = Int((prog * 100).rounded())
                        Text(prog >= 1.0 ? t("update.installing", ver) : t("update.downloadingPct", ver, pct))
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(LG.inkPrimary)
                            .lineLimit(1)
                    } else {
                        Text(t("update.bannerReady", ver))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(LG.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        LGMicroBadge(text: t("update.bannerButton"),
                                     tint: LG.blue.opacity(0.45),
                                     solidFallback: LG.blue)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
            }
            .background(shape.fill(LG.blue.opacity(hoverUpdate ? 0.20 : 0.14)))
            .overlay(shape.strokeBorder(LG.blue.opacity(hoverUpdate ? 0.55 : 0.35), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .onHover { h in
            hoverUpdate = h
            setHint(h ? t("update.hintBanner") : nil)
            if h && d.updateProgress == nil { NSCursor.pointingHand.push() } else if !h { NSCursor.pop() }
        }
    }

    private func transientBanner(_ message: String, kind: PanelNotice) -> some View {
        let tint: Color = kind == .failure ? LG.coral : (kind == .success ? LG.emerald : LG.blue)
        let shape = RoundedRectangle(cornerRadius: LG.radiusMD, style: .continuous)
        return HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
                .shadow(color: tint.opacity(0.75), radius: 3)
            Text(message)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundColor(LG.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(shape.fill(tint.opacity(0.14)))
        .overlay(shape.strokeBorder(tint.opacity(0.35), lineWidth: 0.75))
    }

    // MARK: Hero Telemetry Card

    private var heroCard: some View {
        let available = d.todayIsServer || (d.hasLocal && !d.localFailed)
        let costDot: Color = d.budgetSeverity >= 2 ? LG.coral : (d.budgetSeverity == 1 ? LG.amber : LG.emerald)
        let costText = available ? "≈" + fmtMoney(d.todayCost) : "—"

        return Button(action: { emit(.chart(.today)) }) {
            LGInsetCard(hovered: hoverHero, padding: EdgeInsets(top: 11, leading: 12, bottom: 10, trailing: 12)) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        HStack(spacing: 4) {
                            Text(caption(d.todayIsServer ? t("panel.todayAll") : t("panel.todayLocalOnly")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.emerald)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(LG.emerald.opacity(0.75))
                        }
                        Spacer(minLength: 6)
                        LGStatusPill(dotColor: costDot, text: costText, height: 22)
                    }

                    Text(available ? fmtTokens(d.todayTokens) : "—")
                        .font(.system(size: 34, weight: .bold).monospacedDigit())
                        .tracking(-0.8)
                        .foregroundColor(LG.inkPrimary)
                        .lineLimit(1)

                    if !d.compactMode, d.todayIsServer, let comp = d.todayComposition {
                        tokenCompositionStrip(comp)
                            .padding(.top, 1)
                    }

                    LGHairlineDivider(horizontalInset: 0)
                        .padding(.vertical, 2)

                    HStack(spacing: 6) {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(LG.inkSecondary)
                        Text(localLineText)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(LG.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if let hit = d.todayCacheRate, d.todayIsServer {
                            LGMicroBadge(text: t("panel.cacheHit", Int((hit * 100).rounded())))
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { h in
            hoverHero = h
            setHint(h ? t("hint.chartToday") : nil)
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help(heroTooltip)
    }

    private var localLineText: String {
        if d.localFailed { return t("panel.localFailed") }
        if !d.hasLocal { return t("panel.localLoading") }
        if d.todayIsServer { return t("panel.thisMac", fmtTokens(d.localTokens), fmtMoney(d.localCost)) }
        if d.hasServer { return t("panel.awaitingSubmit") }
        return t("panel.localFallback")
    }

    private var heroTooltip: String {
        var tip = t("panel.sourceDetail")
        if let hit = d.todayCacheRate {
            tip += "\n" + t("panel.cacheHit", Int((hit * 100).rounded()))
        }
        if !d.compactMode, d.todayIsServer, d.todayComposition != nil {
            tip += "\n" + t("panel.tokenMixTip",
                            fmtTokens(d.todayInput), fmtTokens(d.todayOutput),
                            fmtTokens(d.todayCache), fmtTokens(d.todayReasoning))
        }
        return tip
    }

    private func tokenCompositionStrip(_ comp: TokenComposition) -> some View {
        let parts: [(Double, Color)] = [
            (comp.input, LG.blue),
            (comp.output, LG.amber),
            (comp.cache, LG.emerald),
            (comp.reasoning, LG.violet),
        ].filter { $0.0 > 0.005 }

        return GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    part.1
                        .frame(width: max(3, (geo.size.width - CGFloat(max(0, parts.count - 1)) * 1.5) * CGFloat(part.0)))
                }
            }
            .clipShape(Capsule(style: .continuous))
        }
        .frame(height: 4)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
    }

    // MARK: Mini-Leaderboard Ladder + 7-Day Average Card

    private struct LadderItem: Identifiable {
        let id: String
        let rank: Int
        let username: String
        let tokens: Int
        let delta: Int
        let isSelf: Bool
    }

    private var ladderEntries: [LadderItem] {
        guard let st = d.primary, st.rank > 0 else { return [] }
        var out: [LadderItem] = []
        if let above = st.above {
            out.append(LadderItem(id: "above-\(above.rank)", rank: above.rank, username: above.username,
                                  tokens: above.tokens, delta: max(0, above.tokens - st.tokens), isSelf: false))
        }
        out.append(LadderItem(id: "self-\(st.rank)", rank: st.rank,
                              username: d.username.isEmpty ? "you" : d.username,
                              tokens: st.tokens, delta: 0, isSelf: true))
        if let below = st.below {
            out.append(LadderItem(id: "below-\(below.rank)", rank: below.rank, username: below.username,
                                  tokens: below.tokens, delta: -max(0, st.tokens - below.tokens), isSelf: false))
        }
        return out
    }

    private var progressAndAverageCard: some View {
        let st = d.primary
        let rankStr = st.map { $0.rank > 0 ? "#\($0.rank) / \($0.totalUsers)" : t("board.notRanked") } ?? "—"
        let avg = d.todayIsServer ? d.avgTokens : 0
        let ratio = avg > 0 ? Double(d.todayTokens) / avg : 0
        let avgValue: String = avg <= 0 ? "—"
            : (ratio >= 1 ? t("panel.avgMultiple", String(format: "%.1f", ratio))
                          : t("panel.avgPercent", Int((ratio * 100).rounded())))

        return LGInsetCard(padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)) {
            VStack(alignment: .leading, spacing: 8) {
                // Header row
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(LG.emerald)
                    Text(caption(d.primaryMode.label))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(LG.inkSecondary)
                    Text(rankStr)
                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(LG.inkPrimary)
                    if let st, st.rank > 0, st.totalUsers > 0 {
                        let pct = max(1, min(100, Int((Double(st.rank) / Double(st.totalUsers) * 100).rounded(.up))))
                        LGMicroBadge(text: t("board.topPct", pct))
                    }
                    Spacer(minLength: 4)
                    LGSecondaryGlassPill(
                        title: d.primaryMode == .today ? t("board.switchToAll") : t("board.switchToToday"),
                        symbol: "arrow.left.arrow.right",
                        height: 20
                    ) { emit(.setRank(secondaryMode)) }
                }

                // 3-Row Ladder
                let rows = ladderEntries
                if rows.isEmpty {
                    Text(d.isPrivateAccount ? t("panel.privateBoard")
                         : (st?.rank == 0 ? t("panel.notSubmitted")
                            : t(d.hasServer ? "panel.rankUnknown" : "panel.waitingServer")))
                        .font(.system(size: 11))
                        .foregroundColor(LG.inkSecondary)
                } else {
                    VStack(spacing: 2) {
                        ForEach(rows) { entry in
                            ladderRow(entry)
                        }
                    }
                }

                LGHairlineDivider(horizontalInset: 0)

                // Today vs 7-Day Average with animated progress bar
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(caption(t("panel.vsAvg")))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(LG.inkSecondary)
                        Spacer()
                        Text(avgValue)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundColor(ratio >= 1 ? LG.emerald : LG.inkSecondary)
                    }

                    avgProgressBar

                    Text(avg > 0 ? t("panel.avgBest", fmtTokens(Int(avg.rounded())), fmtTokens(d.bestTokens))
                                 : t("panel.avgUnavailable"))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(LG.inkSecondary)
                }
            }
        }
    }

    private func ladderRow(_ entry: LadderItem) -> some View {
        let rowShape = RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
        return HStack(spacing: 6) {
            if entry.isSelf {
                Capsule().fill(LG.emerald).frame(width: 2.5, height: 14)
            } else {
                Spacer().frame(width: 2.5)
            }
            Text(entry.rank == 1 && entry.isSelf ? "👑#1" : "#\(entry.rank)")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundColor(entry.isSelf ? LG.emerald : LG.inkSecondary)
                .frame(width: 38, alignment: .leading)
            Text("@" + entry.username)
                .font(.system(size: 11.5, weight: entry.isSelf ? .semibold : .regular))
                .foregroundColor(entry.isSelf ? LG.inkPrimary : LG.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            Text(fmtTokens(entry.tokens))
                .font(.system(size: 11, weight: entry.isSelf ? .semibold : .medium).monospacedDigit())
                .foregroundColor(entry.isSelf ? LG.inkPrimary : LG.inkSecondary)
            if entry.isSelf {
                LGMicroBadge(text: t("board.you"))
                    .frame(minWidth: 46, alignment: .trailing)
            } else if entry.delta > 0 {
                Text("+" + fmtTokens(entry.delta))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(LG.amber)
                    .frame(minWidth: 46, alignment: .trailing)
            } else if entry.delta < 0 {
                Text("−" + fmtTokens(-entry.delta))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(LG.cyan)
                    .frame(minWidth: 46, alignment: .trailing)
            } else {
                Text("±0")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundColor(LG.inkTertiary)
                    .frame(minWidth: 46, alignment: .trailing)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 24)
        .background(
            entry.isSelf
                ? rowShape.fill(LG.emerald.opacity(0.14))
                    .overlay(rowShape.strokeBorder(LG.emerald.opacity(0.32), lineWidth: 0.5))
                : nil
        )
    }

    private var avgProgressBar: some View {
        let p = max(0, min(1, store.avgAnimatedProgress))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.10))
                if p > 0.005 {
                    let w = max(6, geo.size.width * p)
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(LinearGradient(colors: [LG.emerald, LG.cyan],
                                                 startPoint: .leading, endPoint: .trailing))
                        if store.avgShimmerPhase >= 0 && store.avgShimmerPhase <= 1 {
                            let bandW = max(24, w * 0.34)
                            LinearGradient(
                                colors: [.clear, Color.white.opacity(0.45), .clear],
                                startPoint: .leading, endPoint: .trailing)
                            .frame(width: bandW)
                            .offset(x: -bandW + (w + bandW * 2) * store.avgShimmerPhase)
                        }
                    }
                    .frame(width: w)
                    .clipShape(Capsule(style: .continuous))
                }
                // Midpoint 1.0x average tick
                if d.todayIsServer && d.avgTokens > 0 {
                    Capsule()
                        .fill(p >= 0.5 ? LG.cyan : Color.white.opacity(0.36))
                        .frame(width: 1.5, height: 10)
                        .offset(x: geo.size.width / 2 - 0.75)
                }
            }
        }
        .frame(height: 6)
    }

    // MARK: Dual KPI Cards

    private var dualKPICards: some View {
        HStack(spacing: 10) {
            // Left: Secondary Board (or Lifetime fallback)
            Button(action: {
                if d.secondary != nil {
                    emit(.chart(secondaryMode == .allTime ? .lifetime : .today))
                }
            }) {
                LGInsetCard(hovered: hoverSecondary && d.secondary != nil,
                            padding: EdgeInsets(top: 9, leading: 11, bottom: 9, trailing: 11)) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: d.secondary != nil ? "trophy.fill" : "sparkles")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(LG.emerald)
                            Text(caption(d.secondary != nil ? secondaryMode.label : t("row.lifetime")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.inkSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            if d.secondary != nil {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundColor(LG.inkTertiary)
                            }
                        }
                        Text(d.secondary.map { $0.rank > 0 ? "#\($0.rank) / \($0.totalUsers)" : t("board.notRanked") }
                             ?? (d.hasServer ? fmtTokens(d.lifetimeTokens) : "—"))
                            .font(.system(size: 15.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(LG.inkPrimary)
                            .lineLimit(1)
                        Text(d.secondary.map { fmtTokens($0.tokens) }
                             ?? (d.hasServer ? "≈" + fmtMoney(d.lifetimeCost) : t("panel.waitingServer")))
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundColor(LG.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)
            .onHover { h in
                hoverSecondary = h
                if d.secondary != nil {
                    setHint(h ? (secondaryMode == .allTime ? t("hint.chartLifetime") : t("hint.chartToday")) : nil)
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }

            // Right: This Week · Mac
            LGInsetCard(padding: EdgeInsets(top: 9, leading: 11, bottom: 9, trailing: 11)) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(LG.cyan)
                        Text(caption(t("panel.weekLocal")))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(LG.inkSecondary)
                            .lineLimit(1)
                    }
                    Text(d.localFailed || !d.hasLocal ? "—" : fmtTokens(d.weekTokens))
                        .font(.system(size: 15.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(LG.inkPrimary)
                        .lineLimit(1)
                    Text(d.localFailed ? t("panel.localFailed")
                         : (!d.hasLocal ? t("panel.localLoading") : "≈" + fmtMoney(d.weekCost)))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(LG.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: 7-Day Activity Card

    private var sevenDayCard: some View {
        let days = d.recent
        let peak = max(1, days.map(\.tokens).max() ?? 1)
        let shortFmt = Self.dayShortFmt(lang: L10n.current)
        let narrowFmt = Self.dayNarrowFmt(lang: L10n.current)

        let summary: String = {
            guard d.hasServer else { return "—" }
            if let i = store.hoveredDay, days.indices.contains(i) {
                let day = days[i]
                return "\(shortFmt.string(from: day.date)) · \(fmtTokens(day.tokens)) · \(fmtMoney(day.cost))"
            }
            return "\(fmtTokens(days.reduce(0) { $0 + $1.tokens })) · \(fmtMoney(days.reduce(0.0) { $0 + $1.cost }))"
        }()

        return Button(action: { emit(.history) }) {
            LGInsetCard(hovered: hoverWeek, padding: EdgeInsets(top: 10, leading: 12, bottom: 9, trailing: 12)) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Text(caption(t("panel.last7UTC")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.inkSecondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(LG.inkTertiary)
                        }
                        if let wow = d.weekOverWeekDelta, d.hasServer {
                            let pct = Int((wow * 100).rounded())
                            let txt = pct >= 0 ? "+\(pct)%" : "−\(abs(pct))%"
                            LGMicroBadge(text: txt,
                                         tint: (pct >= 0 ? LG.emerald : LG.amber).opacity(0.32),
                                         solidFallback: pct >= 0 ? LG.emeraldSolidFallback : LG.amber)
                        }
                        Spacer(minLength: 4)
                        Text(summary)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundColor(store.hoveredDay != nil ? LG.emerald : LG.inkSecondary)
                            .lineLimit(1)
                    }

                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(days.enumerated()), id: \.offset) { idx, day in
                            let isToday = idx == days.count - 1
                            let hovering = store.hoveredDay == idx
                            let barH: CGFloat = day.tokens > 0
                                ? max(4, 42 * CGFloat(day.tokens) / CGFloat(peak))
                                : 2
                            VStack(spacing: 4) {
                                Spacer(minLength: 0)
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(barFill(tokens: day.tokens, active: isToday || hovering))
                                    .frame(height: barH)
                                Text(narrowFmt.string(from: day.date))
                                    .font(.system(size: 9.5, weight: (isToday || hovering) ? .semibold : .regular))
                                    .foregroundColor(isToday ? LG.emerald : (hovering ? LG.inkPrimary : LG.inkSecondary))
                                    .padding(.horizontal, isToday ? 6 : 0)
                                    .padding(.vertical, 1)
                                    .background(isToday ? Capsule().fill(LG.emerald.opacity(0.18)) : nil)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .contentShape(Rectangle())
                            .onHover { h in store.hoveredDay = h ? idx : (store.hoveredDay == idx ? nil : store.hoveredDay) }
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { h in
            hoverWeek = h
            setHint(h ? t("hint.contrib") : nil)
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    private func barFill(tokens: Int, active: Bool) -> AnyShapeStyle {
        if tokens == 0 { return AnyShapeStyle(Color.white.opacity(0.10)) }
        if active {
            return AnyShapeStyle(LinearGradient(colors: [LG.emerald, LG.cyan],
                                                startPoint: .top, endPoint: .bottom))
        }
        return AnyShapeStyle(LinearGradient(colors: [LG.emerald.opacity(0.50), LG.cyan.opacity(0.32)],
                                            startPoint: .top, endPoint: .bottom))
    }

    // MARK: Month & Streak Card

    private var monthAndStreakCard: some View {
        LGInsetCard(padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)) {
            VStack(alignment: .leading, spacing: 6) {
                if d.monthCost > 0 {
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.emerald)
                            Text(caption(t("row.month")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.inkSecondary)
                        }
                        Spacer()
                        Text("\(fmtTokens(d.monthTokens)) · ≈\(fmtMoney(d.monthCost))")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(LG.inkPrimary)
                    }
                    if d.monthProjection > 0 {
                        HStack(spacing: 5) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(LG.inkSecondary)
                            Text(t("month.projected", fmtMoney(d.monthProjection)).replacingOccurrences(of: "↳ ", with: ""))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundColor(LG.inkSecondary)
                        }
                    }
                }
                if d.activeDays > 0 {
                    if d.monthCost > 0 { LGHairlineDivider(horizontalInset: 0) }
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(LG.emerald)
                            Text(t("panel.activeDays", d.activeDays))
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(LG.inkSecondary)
                        }
                        Spacer()
                        if d.currentStreak >= 2 {
                            let stText = L10n.current == .zh ? "连续 \(d.currentStreak) 天" : "\(d.currentStreak)d streak"
                            LGMicroBadge(text: stText, symbol: "flame.fill",
                                         tint: LG.amber.opacity(0.32),
                                         solidFallback: LG.amber)
                        }
                    }
                }
                if d.budgetSeverity > 0 {
                    let tint = d.budgetSeverity >= 2 ? LG.coral : LG.amber
                    Text(t("budget.over", fmtMoney(d.todayCost), fmtMoney(d.dailyBudget)))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundColor(tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous).fill(tint.opacity(0.14)))
                }
            }
        }
    }

    // MARK: Today's Models / Tools Breakdown Card

    private var breakdownCard: some View {
        let visible = d.compactMode ? Array(slices.prefix(3)) : slices
        let total = max(1.0, slices.reduce(0.0) { $0 + Double($1.tokens) })
        let peak = max(1.0, visible.map { Double($0.tokens) }.max() ?? 1.0)

        return LGInsetCard(hovered: hoverModels, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button(action: { emit(.chart(.today)) }) {
                        HStack(spacing: 4) {
                            Text(caption(showingClients ? t("panel.toolsToday") : t("panel.modelsToday")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(LG.inkSecondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(LG.inkTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if !d.todayClients.isEmpty {
                        LGSegmentPills(
                            labels: [t("panel.tabModels"), t("panel.tabTools")],
                            selectedIndex: showingClients ? 1 : 0,
                            compact: true
                        ) { idx in
                            if (idx == 1) != showingClients { emit(.toggleDimension) }
                        }
                    } else {
                        Text(caption(d.modelsAreServer ? t("panel.allDevices") : t("panel.thisMacOnly")))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(LG.inkTertiary)
                    }
                }

                if visible.isEmpty {
                    Text(t(d.hasServer ? (showingClients ? "panel.noTools" : "panel.noModels") : "panel.waitingServer"))
                        .font(.system(size: 11))
                        .foregroundColor(LG.inkSecondary)
                        .padding(.vertical, 2)
                } else {
                    Button(action: { emit(.chart(.today)) }) {
                        VStack(spacing: 3) {
                            ForEach(Array(visible.enumerated()), id: \.offset) { idx, slice in
                                let col = LG.seriesColors[idx % LG.seriesColors.count]
                                let rel = CGFloat(Double(slice.tokens) / peak)
                                ZStack(alignment: .leading) {
                                    GeometryReader { geo in
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(col.opacity(0.14))
                                            .frame(width: max(18, geo.size.width * rel))
                                    }
                                    HStack(spacing: 6) {
                                        Circle().fill(col).frame(width: 7, height: 7)
                                        Text(slice.label)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundColor(LG.inkPrimary)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                        Spacer(minLength: 4)
                                        Text(fmtTokens(slice.tokens))
                                            .font(.system(size: 11).monospacedDigit())
                                            .foregroundColor(LG.inkSecondary)
                                        Text(fmtShare(slice.tokens, total: total))
                                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                            .foregroundColor(LG.inkPrimary)
                                            .frame(width: 34, alignment: .trailing)
                                    }
                                    .padding(.horizontal, 6)
                                }
                                .frame(height: 22)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .onHover { h in
                        hoverModels = h
                        setHint(h ? t("hint.chartToday") : nil)
                        if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                    }
                }
            }
        }
    }

    // MARK: Footer (Hint / Error + Status Pill + Primary Liquid Glass CTA)

    private var footerArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            if d.serverErrorNeedsToken {
                Button(action: { emit(.readToken) }) {
                    HStack(spacing: 6) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 10))
                            .foregroundColor(LG.amber)
                        Text(d.serverError ?? t("hint.fixReadToken"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(hoverTokenFix ? LG.inkPrimary : LG.amber)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(LG.amber)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
                        .fill(LG.amber.opacity(hoverTokenFix ? 0.22 : 0.13)))
                    .overlay(RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
                        .strokeBorder(LG.amber.opacity(0.40), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .onHover { h in
                    hoverTokenFix = h
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            } else {
                Text(footerHintText)
                    .font(.system(size: 11))
                    .foregroundColor(d.serverFailed ? LG.amber : LG.inkTertiary)
                    .lineLimit(1)
                    .lgGlassTextShadow()
            }

            HStack(spacing: 8) {
                LGStatusPill(
                    dotColor: statusDotColor,
                    text: statusStampText,
                    height: LG.controlSM
                )
                .help(statusTooltip)

                Spacer(minLength: 4)

                LGPrimaryGlassButton(
                    title: d.busy ? t("panel.submitting") : t("panel.submit"),
                    symbol: d.busy ? "arrow.triangle.2.circlepath" : "arrow.up.circle.fill",
                    enabled: d.canSubmit && !d.busy,
                    indicatorColor: d.hasUnsubmittedLocal ? LG.emerald : nil,
                    height: 30,
                    cornerRadius: LG.radiusSM
                ) { emit(.submit) }
                .help(d.hasUnsubmittedLocal ? t("panel.unsubmittedTip", fmtTokens(d.unsubmittedLocalDelta)) : t("hint.submit"))
            }
        }
    }

    private var footerHintText: String {
        if let h = store.hoveredHint { return h }
        if let err = d.serverError { return err }
        if d.serverLoading { return t(d.hasServer ? "panel.refreshing" : "panel.loading") }
        if d.isStale { return t("stamp.stale") }
        return t("panel.hint")
    }

    private var statusDotColor: Color {
        if d.serverFailed { return LG.amber }
        if d.serverLoading { return LG.blue }
        return LG.emerald
    }

    private var statusStampText: String {
        var bits: [String] = []
        if let dt = d.serverFetchedAt { bits.append(t("stamp.fetched", fmtClock(dt))) }
        else if let dt = d.serverStamp { bits.append(t("stamp.server", fmtClock(dt))) }
        if d.serverFailed { bits.append(t("panel.keptData")) }
        else if d.serverLoading { bits.append(t("panel.refreshingShort")) }
        else { bits.append(t("panel.estimated")) }
        return bits.joined(separator: " · ")
    }

    private var statusTooltip: String {
        var bits: [String] = []
        if let err = d.serverError { bits.append(err) }
        if let dt = d.serverAttemptedAt { bits.append(t("stamp.attempted", fmtClock(dt))) }
        if let dt = d.serverFetchedAt { bits.append(t("stamp.fetched", fmtClock(dt))) }
        if let dt = d.serverStamp { bits.append(t("stamp.submitted", fmtClock(dt))) }
        if let dt = d.localStamp { bits.append(t("stamp.local", fmtClock(dt))) }
        return bits.joined(separator: "\n")
    }

    private func caption(_ s: String) -> String { L10n.current == .zh ? s : s.uppercased() }

    private static func dayShortFmt(lang: Lang) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: lang == .zh ? "zh_Hans" : "en_US")
        f.timeZone = gridCalendar.timeZone
        f.setLocalizedDateFormatFromTemplate("Md")
        return f
    }

    private static func dayNarrowFmt(lang: Lang) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: lang == .zh ? "zh_Hans" : "en_US")
        f.timeZone = gridCalendar.timeZone
        f.setLocalizedDateFormatFromTemplate("EEEEE")
        return f
    }
}

// MARK: - Page 2: Actions & Settings (Single-Layer Dark Inset Groups)

private struct LiquidGlassSettingsPage: View {
    @ObservedObject var store: PanelStore
    @State private var hoveredRow: String? = nil

    private var d: PanelData { store.data }
    private func emit(_ action: PanelAction) { store.onAction?(action) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Top Bar with top-right version badge
            HStack(spacing: 10) {
                LGCircularGlassIconButton(symbol: "chevron.left", helpText: t("hint.back")) {
                    emit(.back)
                }
                Text(t("menu.title"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(LG.inkPrimary)
                    .lgGlassTextShadow()
                Spacer()
                Button(action: { emit(.updates) }) {
                    if d.updateWaiting, let latest = d.updateLatest, !latest.isEmpty {
                        LGMicroBadge(
                            text: "v\(Updates.currentVersion) → v\(latest)",
                            symbol: "arrow.down.circle.fill",
                            tint: LG.blue.opacity(0.35),
                            solidFallback: LG.blue,
                            textColor: LG.inkPrimary
                        )
                    } else {
                        LGStatusPill(
                            dotColor: LG.emerald,
                            text: "v\(Updates.currentVersion)",
                            height: 22
                        )
                    }
                }
                .buttonStyle(.plain)
                .onHover { h in
                    store.hoveredHint = h ? t("hint.updates") : nil
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }

            if let tr = d.transient, !tr.isEmpty, store.notice == nil {
                let tint: Color = d.noticeKind == .failure ? LG.coral
                    : (d.noticeKind == .success ? LG.emerald : LG.blue)
                let shape = RoundedRectangle(cornerRadius: LG.radiusMD, style: .continuous)
                HStack(spacing: 8) {
                    Circle()
                        .fill(tint)
                        .frame(width: 6, height: 6)
                        .shadow(color: tint.opacity(0.75), radius: 3)
                    Text(tr)
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(LG.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(shape.fill(tint.opacity(0.14)))
                .overlay(shape.strokeBorder(tint.opacity(0.35), lineWidth: 0.75))
            }

            // Group 1: Sync & Account
            LGInsetCard(padding: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)) {
                VStack(spacing: 0) {
                    actionRow(id: "submit", symbol: "arrow.up.circle", tint: LG.emerald,
                              title: d.busy ? t("action.submitting") : t("action.submit"),
                              hint: t("hint.submit"), enabled: d.canSubmit && !d.busy) { emit(.submit) }
                    LGHairlineDivider()
                    actionRow(id: "refresh", symbol: "arrow.clockwise", tint: LG.cyan,
                              title: t("action.refresh"), hint: t("hint.refresh")) { emit(.refresh) }
                    LGHairlineDivider()
                    actionRow(id: "token", symbol: "key", tint: LG.amber,
                              title: d.hasReadToken ? t("action.readTokenConfigured") : t("action.readToken"),
                              hint: t("token.hint")) { emit(.readToken) }
                }
            }

            // Group 2: Display & Preferences
            LGInsetCard(padding: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)) {
                VStack(spacing: 0) {
                    pillsRow(symbol: "list.number", tint: LG.emerald,
                             title: t("action.rankMode"), hint: t("hint.rank")) {
                        LGSegmentPills(
                            labels: [RankMode.allTime.label, RankMode.today.label],
                            selectedIndex: d.primaryMode == .today ? 1 : 0,
                            compact: true
                        ) { idx in emit(.setRank(idx == 1 ? .today : .allTime)) }
                    }
                    LGHairlineDivider()
                    pillsRow(symbol: "menubar.rectangle", tint: LG.blue,
                             title: t("action.menuBarItems"), hint: t("hint.menuBarIconOnly")) {
                        HStack(spacing: 4) {
                            multiPill(t("item.tokens"), on: d.menuBarItems.contains("tokens")) { emit(.toggleMenuBarItem("tokens")) }
                            multiPill(t("item.cost"), on: d.menuBarItems.contains("cost")) { emit(.toggleMenuBarItem("cost")) }
                            multiPill(t("item.rank"), on: d.menuBarItems.contains("rank")) { emit(.toggleMenuBarItem("rank")) }
                        }
                    }
                    LGHairlineDivider()
                    let budgetTitle = d.dailyBudget > 0
                        ? t("action.budgetWith", fmtMoney(d.dailyBudget))
                        : t("action.budget") + " · " + t("budget.off")
                    actionRow(id: "budget", symbol: "dollarsign.circle", tint: LG.amber,
                              title: budgetTitle, hint: t("hint.budget")) { emit(.editBudget) }
                    LGHairlineDivider()
                    pillsRow(symbol: "timer", tint: LG.cyan,
                             title: t("action.refreshInterval"), hint: t("hint.refreshInterval")) {
                        let opts = [60, 300, 600]
                        let sel = opts.firstIndex(of: d.refreshIntervalSeconds) ?? 1
                        LGSegmentPills(labels: ["1m", "5m", "10m"], selectedIndex: sel, compact: true) { idx in
                            emit(.setRefreshInterval(opts[idx]))
                        }
                    }
                    LGHairlineDivider()
                    glassControlBlock
                    LGHairlineDivider()
                    toggleRow(id: "compact", symbol: "rectangle.compress.vertical", tint: LG.violet,
                              title: t("action.compactMode"), on: d.compactMode,
                              hint: t("hint.compactMode")) { emit(.toggleCompact) }
                    LGHairlineDivider()
                    toggleRow(id: "hotkey", symbol: "command", tint: LG.blue,
                              title: t("action.globalHotkey"), on: d.globalHotkeyEnabled,
                              hint: t("hint.globalHotkey")) { emit(.toggleGlobalHotkey) }
                    LGHairlineDivider()
                    pillsRow(symbol: "globe", tint: LG.cyan,
                             title: t("action.language"), hint: t("hint.language")) {
                        LGSegmentPills(
                            labels: Lang.allCases.map(\.displayName),
                            selectedIndex: L10n.current == .zh ? 1 : 0,
                            compact: true
                        ) { idx in emit(.setLanguage(Lang.allCases[idx])) }
                    }
                    LGHairlineDivider()
                    toggleRow(id: "login", symbol: "power", tint: LG.emerald,
                              title: t("action.launchAtLogin"), on: d.loginEnabled,
                              hint: t("hint.login")) { emit(.toggleLogin) }
                }
            }

            // Group 3: Profile, Share & Updates
            LGInsetCard(padding: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)) {
                VStack(spacing: 0) {
                    actionRow(id: "profile", symbol: "person.crop.circle", tint: LG.blue,
                              title: t("action.openProfile"), hint: t("hint.profile")) { emit(.profile) }
                    LGHairlineDivider()
                    pillsRow(symbol: "square.and.arrow.up", tint: LG.emerald,
                             title: t("action.shareCard"), hint: t("hint.card")) {
                        HStack(spacing: 4) {
                            multiPill(t("card.pill.md"), on: false) { emit(.cardMarkdown) }
                            multiPill(t("card.pill.url"), on: false) { emit(.cardURL) }
                            multiPill(t("card.pill.img"), on: false) { emit(.cardImage) }
                        }
                    }
                    LGHairlineDivider()
                    actionRow(id: "updates",
                              symbol: d.updateWaiting ? "arrow.down.circle.fill" : "arrow.down.circle",
                              tint: d.updateWaiting ? LG.blue : LG.cyan,
                              title: d.updateTitle.isEmpty ? t("action.checkUpdates") : d.updateTitle,
                              hint: t("hint.updates"),
                              accented: d.updateWaiting) { emit(.updates) }
                    if let cliLatest = d.cliLatestVersion, !cliLatest.isEmpty {
                        LGHairlineDivider()
                        actionRow(id: "cli", symbol: "terminal.fill", tint: LG.amber,
                                  title: t("cli.updateAvailable", cliLatest),
                                  hint: t("cli.hintUpdate"), accented: true) { emit(.cliUpdate) }
                    }
                    LGHairlineDivider()
                    actionRow(id: "support", symbol: "cup.and.saucer.fill", tint: LG.amber,
                              title: t("action.support"), hint: t("hint.support")) { emit(.support) }
                }
            }

            // Group 4: Quit
            LGInsetCard(padding: EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)) {
                actionRow(id: "quit", symbol: "xmark.circle", tint: LG.coral,
                          title: t("action.quit"), hint: t("hint.quit"), destructive: true) { emit(.quit) }
            }

            // Footer: hint + version/serve pill
            VStack(alignment: .leading, spacing: 4) {
                Text(store.hoveredHint ?? t("hint.menu"))
                    .font(.system(size: 11))
                    .foregroundColor(LG.inkSecondary)
                    .lineLimit(1)
                versionFooter
            }
            .padding(.horizontal, 2)
        }
        .padding(14)
    }

    private var versionFooter: some View {
        let versionLine: String = {
            if let cliVer = d.cliVersion, !cliVer.isEmpty {
                if let serve = d.cliServeRunning {
                    let sLabel = (serve && (d.cliServeIntervalMinutes ?? 0) > 0)
                        ? t("cli.serveOnInterval", d.cliServeIntervalMinutes ?? 0)
                        : t(serve ? "cli.serveOn" : "cli.serveOff")
                    return t("menu.versionCLIServe", Updates.currentVersion, cliVer, sLabel)
                }
                return t("menu.versionCLI", Updates.currentVersion, cliVer)
            }
            return t("menu.version", Updates.currentVersion)
        }()

        return Group {
            if d.cliServeRunning == false {
                Button(action: { emit(.copyServeStart) }) {
                    LGStatusPill(dotColor: LG.amber, text: versionLine, height: 22)
                }
                .buttonStyle(.plain)
                .onHover { h in
                    store.hoveredHint = h ? t("cli.serveStartHint") : nil
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            } else {
                Text(versionLine)
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundColor(LG.inkTertiary)
            }
        }
    }

    private func iconBadge(_ symbol: String, tint: Color, dimmed: Bool = false) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(dimmed ? Color.white.opacity(0.05) : tint.opacity(0.16))
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(dimmed ? LG.inkTertiary : tint)
        }
        .frame(width: 22, height: 22)
    }

    private func actionRow(id: String, symbol: String, tint: Color, title: String,
                           hint: String, enabled: Bool = true, accented: Bool = false,
                           destructive: Bool = false, action: @escaping () -> Void) -> some View {
        let isHov = hoveredRow == id && enabled
        return Button(action: { if enabled { action() } }) {
            HStack(spacing: 9) {
                iconBadge(symbol, tint: tint, dimmed: !enabled)
                Text(title)
                    .font(.system(size: 12.5, weight: accented ? .semibold : .regular))
                    .foregroundColor(!enabled ? LG.inkTertiary
                                     : (destructive ? LG.coral : (accented ? tint : LG.inkPrimary)))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .frame(height: 31)
            .background(isHov ? Color.white.opacity(0.06) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { h in
            hoveredRow = h ? id : (hoveredRow == id ? nil : hoveredRow)
            store.hoveredHint = h ? hint : nil
            if h && enabled { NSCursor.pointingHand.push() } else if !h { NSCursor.pop() }
        }
    }

    private func pillsRow<Controls: View>(symbol: String, tint: Color, title: String,
                                          hint: String, @ViewBuilder controls: () -> Controls) -> some View {
        HStack(spacing: 8) {
            iconBadge(symbol, tint: tint)
            Text(title)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundColor(LG.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            controls()
        }
        .padding(.horizontal, 10)
        .frame(height: 31)
        .onHover { h in store.hoveredHint = h ? hint : nil }
    }

    private var glassControlBlock: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                iconBadge("sparkles", tint: LG.violet)
                Text(t("action.glassStyle"))
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundColor(LG.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                LGSegmentPills(
                    labels: [t("glass.frosted"), t("glass.pureClear")],
                    selectedIndex: d.glassBlur ? 0 : 1,
                    compact: true
                ) { idx in
                    let wantBlur = (idx == 0)
                    if wantBlur != d.glassBlur { emit(.toggleGlassBlur) }
                }
            }
            .onHover { h in store.hoveredHint = h ? t("hint.glassStyle") : nil }

            HStack(spacing: 8) {
                Button(action: { emit(.setGlassOpacity(0.25)) }) {
                    Text(t("glass.clear"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(LG.inkTertiary)
                }
                .buttonStyle(.plain)

                LGGlassSlider(value: d.glassOpacity) { newVal in
                    emit(.setGlassOpacity(newVal))
                }

                Button(action: { emit(.setGlassOpacity(0.88)) }) {
                    Text(t("glass.deep"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(LG.inkTertiary)
                }
                .buttonStyle(.plain)

                Text("\(Int((d.glassOpacity * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(LG.emerald)
                    .frame(width: 32, alignment: .trailing)
            }
            .padding(.leading, 32)
            .onHover { h in store.hoveredHint = h ? t("hint.glassDepth") : nil }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func toggleRow(id: String, symbol: String, tint: Color, title: String,
                           on: Bool, hint: String, action: @escaping () -> Void) -> some View {
        let isHov = hoveredRow == id
        return Button(action: action) {
            HStack(spacing: 9) {
                iconBadge(symbol, tint: tint)
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundColor(LG.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule(style: .continuous)
                        .fill(on ? LG.emerald.opacity(0.75) : Color.white.opacity(0.14))
                        .frame(width: 30, height: 17)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                        .padding(2)
                        .shadow(color: Color.black.opacity(0.25), radius: 1.5, y: 0.5)
                }
                .animation(store.reduceMotion ? nil : LG.hoverAnim, value: on)
            }
            .padding(.horizontal, 10)
            .frame(height: 31)
            .background(isHov ? Color.white.opacity(0.06) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            hoveredRow = h ? id : (hoveredRow == id ? nil : hoveredRow)
            store.hoveredHint = h ? hint : nil
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    private func multiPill(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: LG.radiusXS, style: .continuous)
        return Button(action: action) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(on ? LG.inkPrimary : LG.inkSecondary)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(
                    shape.fill(on ? LG.emerald.opacity(0.32) : Color.white.opacity(0.07))
                )
                .overlay(
                    shape.strokeBorder(on ? LG.emerald.opacity(0.55) : LG.cardSubtle, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .onHover { h in if h { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
    }
}
