// Model & tool (client) distribution donut + elevated legend in native macOS
// Liquid Glass, following Duoasa/Liquid-Glass-Design-Spec.

import AppKit
import SwiftUI

enum ChartMetric {
    case tokens
    case cost

    var titleKey: String { self == .tokens ? "chart.tokens" : "chart.cost" }
}

enum ChartScope {
    case today
    case lifetime

    var titleKey: String { self == .today ? "chart.titleToday" : "chart.titleLifetime" }
}

enum ChartDimension {
    case models
    case clients
}

struct ChartDatum {
    let label: String
    let tokens: Int
    let cost: Double

    func value(_ metric: ChartMetric) -> Double {
        metric == .tokens ? Double(tokens) : cost
    }
}

/// Aggregates rows, sorts by the chosen metric and folds the tail into one
/// "Others" slice. A donut is only legible as part-to-whole at a glance, so
/// the segment count is capped at six.
func chartSlices(_ data: [ChartDatum], metric: ChartMetric, keep: Int = 5) -> [ChartDatum] {
    var merged: [String: (tokens: Int, cost: Double)] = [:]
    for d in data {
        var e = merged[d.label] ?? (0, 0)
        e.tokens += d.tokens
        e.cost += d.cost
        merged[d.label] = e
    }
    let all = merged
        .map { ChartDatum(label: $0.key, tokens: $0.value.tokens, cost: $0.value.cost) }
        .filter { $0.value(metric) > 0 }
        .sorted { $0.value(metric) > $1.value(metric) }
    guard all.count > keep else { return all }
    let head = Array(all.prefix(keep))
    let tail = all.dropFirst(keep)
    let others = ChartDatum(label: t("chart.others"),
                            tokens: tail.reduce(0) { $0 + $1.tokens },
                            cost: tail.reduce(0) { $0 + $1.cost })
    return head + [others]
}

/// Categorical slots in a fixed order — retained for AppKit helpers & ShareCard.
private let seriesHexLight = ["2a78d6", "eb6834", "1baf7a", "eda100", "e87ba4",
                              "008300", "4a3aa7", "e34948"]
private let seriesHexDark = ["3987e5", "d95926", "199e70", "c98500", "d55181",
                             "008300", "9085e9", "e66767"]

func colorFrom(hex: String) -> NSColor {
    var v: UInt64 = 0
    Scanner(string: hex).scanHexInt64(&v)
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                   green: CGFloat((v >> 8) & 0xFF) / 255,
                   blue: CGFloat(v & 0xFF) / 255,
                   alpha: 1)
}

let chartPalette: [NSColor] = (0..<seriesHexLight.count).map { slot in
    NSColor(name: NSColor.Name("tokensbar.series.\(slot)")) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return colorFrom(hex: dark ? seriesHexDark[slot] : seriesHexLight[slot])
    }
}

// MARK: - SwiftUI Liquid Glass Chart Store & View

final class LiquidGlassChartStore: ObservableObject {
    @Published var scope: ChartScope = .today
    @Published var dimension: ChartDimension = .models
    @Published var metric: ChartMetric = .tokens
    @Published var rawData: [ChartDatum] = []
    @Published var hovered: Int? = nil
    @Published var reveal: CGFloat = 1
    @Published var interactiveNav = false
    @Published var canFetch = false
    @Published var canGoBack = false
    @Published var languageVersion = 0
    @Published var glassClarity: String = LGPreferences.glassClarity
    @Published var glassOpacity: Double = LGPreferences.glassOpacity
    @Published var glassBlur: Bool = LGPreferences.glassBlur
    @Published var reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    @Published var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published var increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast

    var onSelectScope: ((ChartScope) -> Void)?
    var onSelectDimension: ((ChartDimension) -> Void)?
    var onSelectMetric: ((ChartMetric) -> Void)?
    var onBack: (() -> Void)?

    var slices: [ChartDatum] { chartSlices(rawData, metric: metric) }

    func syncAccessibility() {
        reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        glassClarity = LGPreferences.glassClarity
        glassOpacity = LGPreferences.glassOpacity
        glassBlur = LGPreferences.glassBlur
    }

    func animateIn() {
        if reduceMotion {
            reveal = 1
            return
        }
        reveal = 0.02
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.36)) {
            reveal = 1
        }
    }
}

struct LiquidGlassChartView: View {
    @ObservedObject var store: LiquidGlassChartStore

    private let donutDiameter: CGFloat = 166
    private let ringWidth: CGFloat = 24

    private var titleKey: String {
        switch (store.scope, store.dimension) {
        case (.today, .models): return "chart.titleToday"
        case (.lifetime, .models): return "chart.titleLifetime"
        case (.today, .clients): return "chart.titleTodayClients"
        case (.lifetime, .clients): return "chart.titleLifetimeClients"
        }
    }

    private func fmtValue(_ d: ChartDatum) -> String {
        store.metric == .tokens ? fmtTokens(d.tokens) : fmtMoney(d.cost)
    }

    private func sliceColor(_ idx: Int) -> Color {
        let base = LG.seriesColors[idx % LG.seriesColors.count]
        guard let h = store.hovered, h != idx else { return base }
        return base.opacity(0.28)
    }

    var body: some View {
        let _ = store.languageVersion
        let slices = store.slices
        let total = slices.reduce(0.0) { $0 + $1.value(store.metric) }

        LiquidGlassShell(aurora: .brandBlue, cornerRadius: LG.radius2XL) {
            VStack(spacing: 10) {
                headerBar

                // Plot card (single-layer dark inset card, No Glass-on-Glass)
                LGInsetCard(cornerRadius: LG.radiusMD,
                            padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)) {
                    if total <= 0 {
                        Text(t("chart.noData"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(LG.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 110)
                    } else if slices.count <= 2 {
                        splitBarPlot(slices: slices, total: total)
                    } else {
                        donutPlot(slices: slices, total: total)
                    }
                }

                // Legend card
                LGInsetCard(cornerRadius: LG.radiusMD,
                            padding: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)) {
                    if total <= 0 {
                        Text("—")
                            .font(.system(size: 12))
                            .foregroundColor(LG.inkTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    } else {
                        let peak = max(1e-9, slices.map { $0.value(store.metric) }.max() ?? 1)
                        VStack(spacing: 3) {
                            ForEach(Array(slices.enumerated()), id: \.offset) { idx, slice in
                                legendRow(slice: slice, index: idx,
                                          share: slice.value(store.metric) / total,
                                          relWidth: CGFloat(slice.value(store.metric) / peak))
                            }
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 404)
        .environment(\.colorScheme, .dark)
        .environment(\.lgReduceTransparency, store.reduceTransparency)
        .environment(\.lgReduceMotion, store.reduceMotion)
        .environment(\.lgIncreaseContrast, store.increaseContrast)
        .environment(\.lgFeatherPreset, store.glassClarity)
        .environment(\.lgGlassOpacity, store.glassOpacity)
        .environment(\.lgGlassBlur, store.glassBlur)
    }

    private var headerBar: some View {
        LGGlassGroup(spacing: 6) {
            HStack(spacing: 6) {
                if store.interactiveNav && store.canGoBack {
                    LGCircularGlassIconButton(symbol: "chevron.left", helpText: t("panel.back")) {
                        store.onBack?()
                    }
                }

                if store.interactiveNav && store.canFetch {
                    LGSegmentPills(
                        labels: [t("chart.scopeToday"), t("chart.scopeLifetime")],
                        selectedIndex: store.scope == .lifetime ? 1 : 0,
                        compact: true
                    ) { idx in
                        store.onSelectScope?(idx == 1 ? .lifetime : .today)
                    }
                    LGSegmentPills(
                        labels: [t("chart.dimModels"), t("chart.dimClients")],
                        selectedIndex: store.dimension == .clients ? 1 : 0,
                        compact: true
                    ) { idx in
                        store.onSelectDimension?(idx == 1 ? .clients : .models)
                    }
                } else {
                    Text(t(titleKey))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(LG.inkPrimary)
                        .lineLimit(1)
                        .lgGlassTextShadow()
                }

                Spacer(minLength: 4)

                LGSegmentPills(
                    labels: [t("chart.tokens"), t("chart.cost")],
                    selectedIndex: store.metric == .cost ? 1 : 0,
                    compact: true
                ) { idx in
                    store.onSelectMetric?(idx == 1 ? .cost : .tokens)
                }
            }
        }
    }

    private func splitBarPlot(slices: [ChartDatum], total: Double) -> some View {
        let hoveredSlice = store.hovered.flatMap { slices.indices.contains($0) ? slices[$0] : nil }
        let caption = hoveredSlice?.label
            ?? (store.metric == .cost ? t("chart.estimated") : t("chart.total"))
        let shown = hoveredSlice?.value(store.metric) ?? total
        let value = store.metric == .tokens ? fmtTokens(Int(shown)) : fmtMoney(shown)

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(caption)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(LG.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 22, weight: .bold).monospacedDigit())
                    .foregroundColor(LG.inkPrimary)
            }

            GeometryReader { geo in
                let totalW = geo.size.width * max(0.02, store.reveal)
                HStack(spacing: 2) {
                    ForEach(Array(slices.enumerated()), id: \.offset) { idx, slice in
                        let frac = max(0.02, CGFloat(slice.value(store.metric) / total))
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(sliceColor(idx))
                            .frame(width: max(4, (totalW - CGFloat(max(0, slices.count - 1)) * 2) * frac))
                            .onHover { h in store.hovered = h ? idx : (store.hovered == idx ? nil : store.hovered) }
                    }
                }
            }
            .frame(height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private func donutPlot(slices: [ChartDatum], total: Double) -> some View {
        let hoveredSlice = store.hovered.flatMap { slices.indices.contains($0) ? slices[$0] : nil }
        let caption = hoveredSlice?.label
            ?? (store.metric == .cost ? t("chart.estimated") : t("chart.total"))
        let shown = hoveredSlice?.value(store.metric) ?? total
        let value = store.metric == .tokens ? fmtTokens(Int(shown)) : fmtMoney(shown)

        return ZStack {
            Canvas { ctx, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = (min(size.width, size.height) - ringWidth - 8) / 2
                let gap = 2.4 / Double(radius)
                var startAngle = -Double.pi / 2
                let limit = Double.pi * 2 * Double(store.reveal)
                var travelled = 0.0

                for (i, slice) in slices.enumerated() {
                    let sweep = (slice.value(store.metric) / total) * Double.pi * 2
                    let remaining = limit - travelled
                    if remaining > 0 {
                        let drawn = max(min(sweep, remaining) - gap, gap * 0.5)
                        let lifted = store.hovered == i
                        var path = Path()
                        path.addArc(center: centre, radius: radius,
                                    startAngle: .radians(startAngle + gap / 2),
                                    endAngle: .radians(startAngle + gap / 2 + drawn),
                                    clockwise: false)
                        ctx.stroke(path, with: .color(sliceColor(i)),
                                   style: StrokeStyle(lineWidth: ringWidth + (lifted ? 4.5 : 0),
                                                      lineCap: .butt))
                    }
                    travelled += sweep
                    startAngle += sweep
                }
            }
            .frame(width: donutDiameter, height: donutDiameter)
            .overlay(
                DonutHoverOverlay(slices: slices, metric: store.metric, total: total,
                                  diameter: donutDiameter, ringWidth: ringWidth) { idx in
                    if store.hovered != idx { store.hovered = idx }
                }
            )

            VStack(spacing: 2) {
                Text(clipDisplay(caption, 16))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(LG.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundColor(LG.inkPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: donutDiameter - ringWidth * 2 - 14)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: donutDiameter + 6)
    }

    private func legendRow(slice: ChartDatum, index: Int, share: Double, relWidth: CGFloat) -> some View {
        let isHovered = store.hovered == index
        let dimmed = store.hovered != nil && !isHovered
        let baseCol = LG.seriesColors[index % LG.seriesColors.count]
        let rowShape = RoundedRectangle(cornerRadius: 7, style: .continuous)

        return ZStack(alignment: .leading) {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(baseCol.opacity(isHovered ? 0.22 : (dimmed ? 0.04 : 0.10)))
                    .frame(width: max(18, geo.size.width * relWidth))
            }

            HStack(spacing: 7) {
                Circle()
                    .fill(sliceColor(index))
                    .frame(width: 7, height: 7)
                    .shadow(color: baseCol.opacity(isHovered ? 0.7 : 0.35), radius: 2.5)

                Text(slice.label)
                    .font(.system(size: 11.5, weight: isHovered ? .semibold : .medium))
                    .foregroundColor(dimmed ? LG.inkTertiary : LG.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                Text(fmtValue(slice))
                    .font(.system(size: 11, weight: isHovered ? .semibold : .regular).monospacedDigit())
                    .foregroundColor(dimmed ? LG.inkTertiary : LG.inkSecondary)
                    .lineLimit(1)

                Text(String(format: "%.1f%%", share * 100))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(dimmed ? LG.inkTertiary : LG.inkPrimary)
                    .frame(width: 42, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .frame(height: 24)
        .overlay(
            rowShape.strokeBorder(isHovered ? baseCol.opacity(0.45) : .clear, lineWidth: 0.75)
        )
        .contentShape(rowShape)
        .onHover { hovering in
            if hovering { store.hovered = index }
            else if store.hovered == index { store.hovered = nil }
        }
    }
}

/// Lightweight AppKit tracking overlay so hovering exact donut arcs works cleanly
/// on macOS 13+ without requiring macOS 14-only `onContinuousHover` math issues.
private struct DonutHoverOverlay: NSViewRepresentable {
    let slices: [ChartDatum]
    let metric: ChartMetric
    let total: Double
    let diameter: CGFloat
    let ringWidth: CGFloat
    let onHover: (Int?) -> Void

    func makeNSView(context: Context) -> DonutTrackNSView {
        let v = DonutTrackNSView()
        updateNSView(v, context: context)
        return v
    }

    func updateNSView(_ v: DonutTrackNSView, context: Context) {
        v.slices = slices
        v.metric = metric
        v.total = total
        v.ringWidth = ringWidth
        v.onHover = onHover
    }

    final class DonutTrackNSView: NSView {
        var slices: [ChartDatum] = []
        var metric: ChartMetric = .tokens
        var total: Double = 0
        var ringWidth: CGFloat = 24
        var onHover: ((Int?) -> Void)?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self))
        }

        override func mouseMoved(with event: NSEvent) {
            let p = convert(event.locationInWindow, from: nil)
            let centre = CGPoint(x: bounds.midX, y: bounds.midY)
            let radius = (min(bounds.width, bounds.height) - ringWidth - 8) / 2
            let dx = p.x - centre.x, dy = p.y - centre.y
            let r = hypot(dx, dy)
            guard r >= radius - ringWidth / 2 - 6, r <= radius + ringWidth / 2 + 6, total > 0 else {
                onHover?(nil)
                return
            }
            // AppKit y points up, SwiftUI arc starts at 12 o'clock clockwise
            var theta = Double.pi / 2 - atan2(Double(dy), Double(dx))
            if theta < 0 { theta += Double.pi * 2 }
            let frac = theta / (Double.pi * 2)
            var acc = 0.0
            for (i, s) in slices.enumerated() {
                acc += s.value(metric) / total
                if frac <= acc { onHover?(i); return }
            }
            onHover?(slices.indices.last)
        }

        override func mouseExited(with event: NSEvent) {
            onHover?(nil)
        }
    }
}

// MARK: - Floating Liquid Glass Chart Popover

final class ChartPopover: NSObject {
    static let shared = ChartPopover()

    private let store = LiquidGlassChartStore()
    private var window: FloatingGlassWindow?
    private var hostingView: NSHostingView<LiquidGlassChartView>?
    private weak var lastAnchor: NSView?
    private var keyMonitor: Any?
    private var built = false

    var onFetchData: ((ChartScope, ChartDimension) -> [ChartDatum])?
    var onBack: (() -> Void)?

    private let width: CGFloat = 404

    func show(scope: ChartScope, dimension: ChartDimension = .models,
              data: [ChartDatum], from anchor: NSView?,
              interactiveNav: Bool = false) {
        guard let anchor else { return }
        lastAnchor = anchor
        build()
        store.syncAccessibility()
        store.scope = scope
        store.dimension = dimension
        store.rawData = data
        store.hovered = nil
        store.interactiveNav = interactiveNav
        store.canFetch = onFetchData != nil
        store.canGoBack = onBack != nil
        store.languageVersion += 1

        NSApp.activate(ignoringOtherApps: true)
        resizeWindow()
        window?.makeKeyAndOrderFront(nil)
        window?.installOutsideClickDismiss()
        store.animateIn()
        installKeyMonitor()
        DispatchQueue.main.async { [weak self] in self?.resizeWindow() }
    }

    func update(scope: ChartScope, dimension: ChartDimension = .models, data: [ChartDatum]) {
        guard window?.isVisible == true, store.scope == scope, store.dimension == dimension else { return }
        store.rawData = data
        resizeWindow()
        DispatchQueue.main.async { [weak self] in self?.resizeWindow() }
    }

    func refreshLanguage() {
        guard built else { return }
        store.languageVersion += 1
        resizeWindow()
    }

    func close() {
        guard window?.isVisible == true else { return }
        removeKeyMonitor()
        window?.removeOutsideClickDismiss()
        window?.orderOut(nil)
    }

    private func build() {
        guard !built else { return }
        built = true
        store.onSelectScope = { [weak self] next in
            guard let self, next != self.store.scope else { return }
            self.store.scope = next
            self.store.hovered = nil
            if let fetched = self.onFetchData?(next, self.store.dimension) {
                self.store.rawData = fetched
            }
            self.store.animateIn()
            self.resizeWindow()
            DispatchQueue.main.async { self.resizeWindow() }
        }
        store.onSelectDimension = { [weak self] next in
            guard let self, next != self.store.dimension else { return }
            self.store.dimension = next
            self.store.hovered = nil
            if let fetched = self.onFetchData?(self.store.scope, next) {
                self.store.rawData = fetched
            }
            self.store.animateIn()
            self.resizeWindow()
            DispatchQueue.main.async { self.resizeWindow() }
        }
        store.onSelectMetric = { [weak self] next in
            guard let self, next != self.store.metric else { return }
            self.store.metric = next
            self.store.hovered = nil
            self.store.animateIn()
            self.resizeWindow()
            DispatchQueue.main.async { self.resizeWindow() }
        }
        store.onBack = { [weak self] in
            self?.close()
            self?.onBack?()
        }

        let hosting = NSHostingView(rootView: LiquidGlassChartView(store: store))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hostingView = hosting

        let win = FloatingGlassWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 380))
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = hosting
        win.onDismiss = { [weak self] in self?.close() }
        window = win
    }

    private func resizeWindow() {
        guard let win = window, let hosting = hostingView else { return }
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        let size = NSSize(width: width, height: max(220, ceil(fit.height)))
        if let anchor = lastAnchor {
            win.position(below: anchor, size: size)
        } else {
            let oldTop = win.frame.maxY
            win.setFrame(NSRect(x: win.frame.minX, y: oldTop - size.height,
                                width: size.width, height: size.height), display: true)
        }
        hosting.frame = NSRect(origin: .zero, size: size)
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window?.isVisible == true else { return event }
            if event.keyCode == 53 {
                self.close()
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
    }

    func snapshot(scope: ChartScope, data: [ChartDatum], metric: ChartMetric,
                  dark: Bool = false, hover: Int? = nil, reveal: CGFloat = 1) -> Data? {
        let snapStore = LiquidGlassChartStore()
        snapStore.scope = scope
        snapStore.dimension = .models
        snapStore.metric = metric
        snapStore.rawData = data
        snapStore.hovered = hover
        snapStore.reveal = min(max(reveal, 0), 1)
        snapStore.interactiveNav = false
        snapStore.reduceTransparency = false
        snapStore.reduceMotion = true
        snapStore.increaseContrast = false
        return renderSwiftUISnapshot(LiquidGlassChartView(store: snapStore), width: width, dark: dark)
    }
}
