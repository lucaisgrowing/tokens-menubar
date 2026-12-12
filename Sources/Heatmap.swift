// Daily token activity as a year-long heat grid in native macOS Liquid Glass,
// following Duoasa/Liquid-Glass-Design-Spec.

import AppKit
import SwiftUI

/// What the grid colours by and what the readout breaks down.
enum ContribMode: Int, CaseIterable {
    case models
    case clients
    case cost

    var titleKey: String {
        switch self {
        case .models: return "heat.models"
        case .clients: return "heat.clients"
        case .cost: return "heat.cost"
        }
    }
}

struct ContribSlice {
    let name: String
    let tokens: Int
    let cost: Double
}

struct ContribDay {
    let date: Date
    let tokens: Int
    let cost: Double
    let messages: Int
    /// 0…4 as the API reports it; any day with tokens is lifted to at least 1 so
    /// "a little" never renders as "nothing".
    let level: Int
    /// Per-client and per-model splits, each biggest-first.
    let clients: [ContribSlice]
    let models: [ContribSlice]
    /// Prompt/output breakdown aggregated across clients when reported by the API.
    var input: Int = 0
    var output: Int = 0
    var cacheRead: Int = 0
    var cacheWrite: Int = 0
    var reasoning: Int = 0

    var cacheHitRate: Double? {
        TokensBarCacheHit(input: input, cacheRead: cacheRead, cacheWrite: cacheWrite)
    }

    var tokenComposition: TokenComposition? {
        computeTokenComposition(input: input, output: output,
                                cacheRead: cacheRead, cacheWrite: cacheWrite,
                                reasoning: reasoning)
    }

    func slices(_ mode: ContribMode) -> [ContribSlice] {
        switch mode {
        case .clients: return clients
        case .models, .cost: return models
        }
    }
}

private func TokensBarCacheHit(input: Int, cacheRead: Int, cacheWrite: Int) -> Double? {
    cacheHitRate(input: input, cacheRead: cacheRead, cacheWrite: cacheWrite)
}

/// Calendar fixed to GMT so a date-only string maps to exactly one cell.
let gridCalendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "GMT") ?? .current
    c.firstWeekday = 2 // Monday, matching the Mon/Wed/Fri row labels
    return c
}()

let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    f.timeZone = TimeZone(identifier: "GMT")
    f.locale = Locale(identifier: "en_US_POSIX")
    return f
}()

func parseDay(_ s: Any?) -> Date? {
    guard let s = s as? String else { return nil }
    return dayFormatter.date(from: s)
}

/// Locale for month names, following the app's language rather than the system's.
func displayLocale() -> Locale {
    Locale(identifier: L10n.current == .zh ? "zh_Hans" : "en_US")
}

// MARK: - SwiftUI Liquid Glass Heatmap Store & View

/// Luminous emerald ramp tuned for dark inset glass surfaces.
private func lgHeatColor(level: Int) -> Color {
    switch level {
    case 0: return Color.white.opacity(0.055)
    case 1: return Color(red: 0.11, green: 0.28, blue: 0.26)
    case 2: return Color(red: 0.16, green: 0.49, blue: 0.42)
    case 3: return Color(red: 0.22, green: 0.72, blue: 0.54)
    default: return LG.emerald
    }
}

final class LiquidGlassHeatmapStore: ObservableObject {
    @Published var days: [Date: ContribDay] = [:]
    @Published var mode: ContribMode = .models
    @Published var start = Date()
    @Published var end = Date()
    @Published var hovered: Date? = nil
    @Published var interactiveNav = false
    @Published var canGoBack = false
    @Published var languageVersion = 0
    @Published var glassClarity: String = LGPreferences.glassClarity
    @Published var glassOpacity: Double = LGPreferences.glassOpacity
    @Published var glassBlur: Bool = LGPreferences.glassBlur
    @Published var reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    @Published var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published var increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast

    var costCuts: [Double] = []
    var streakInfo: (current: Int, longest: Int) = (0, 0)
    var onBack: (() -> Void)?

    let cell: CGFloat = 10
    let gap: CGFloat = 3
    let labelColumn: CGFloat = 30
    var pitch: CGFloat { cell + gap }

    var firstColumnMonday: Date {
        gridCalendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
    }

    var columns: Int {
        let weeks = gridCalendar.dateComponents([.weekOfYear], from: firstColumnMonday, to: end).weekOfYear ?? 0
        return max(1, weeks + 1)
    }

    var gridWidth: CGFloat {
        CGFloat(columns) * pitch - gap
    }

    var totalWidth: CGFloat {
        // outer padding 14*2 + card padding 12*2 + labelColumn + gridWidth
        max(520, 28 + 24 + labelColumn + gridWidth)
    }

    func syncAccessibility() {
        reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        glassClarity = LGPreferences.glassClarity
        glassOpacity = LGPreferences.glassOpacity
        glassBlur = LGPreferences.glassBlur
    }

    func load(days list: [ContribDay], start: Date, end: Date) {
        self.days = Dictionary(list.map { (gridCalendar.startOfDay(for: $0.date), $0) },
                               uniquingKeysWith: { a, _ in a })
        self.start = start
        self.end = end
        let costs = self.days.values.map(\.cost).filter { $0 > 0 }.sorted()
        if costs.count >= 4 {
            costCuts = [0.25, 0.5, 0.75].map { costs[Int(Double(costs.count - 1) * $0)] }
        } else {
            costCuts = []
        }
        let activeKeys = Set(self.days.values.filter { $0.tokens > 0 }.map { dayFormatter.string(from: $0.date) })
        streakInfo = computeStreaks(activeDayKeys: activeKeys, todayKey: dayFormatter.string(from: Date()))
    }

    func level(for day: ContribDay?) -> Int {
        guard let day else { return 0 }
        guard mode == .cost else { return day.level }
        guard day.cost > 0 else { return 0 }
        guard costCuts.count == 3 else { return 2 }
        if day.cost <= costCuts[0] { return 1 }
        if day.cost <= costCuts[1] { return 2 }
        if day.cost <= costCuts[2] { return 3 }
        return 4
    }
}

struct LiquidGlassHeatmapView: View {
    @ObservedObject var store: LiquidGlassHeatmapStore

    private let monthRowHeight: CGFloat = 15
    private var gridHeight: CGFloat { 7 * store.pitch - store.gap }

    private func makeFormatter(_ template: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = displayLocale()
        f.timeZone = gridCalendar.timeZone
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    var body: some View {
        let _ = store.languageVersion
        let monthFmt = makeFormatter("MMM")
        let weekdayFmt = makeFormatter("EEE")
        let rangeFmt = makeFormatter("MMM d, yyyy")
        let dayReadoutFmt = makeFormatter("EEE, MMM d, yyyy")

        LiquidGlassShell(aurora: .activeEmerald, cornerRadius: LG.radius2XL) {
            VStack(spacing: 10) {
                headerBar

                // Heat grid inside a single-layer dark inset card (No Glass-on-Glass)
                LGInsetCard(cornerRadius: LG.radiusMD,
                            padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)) {
                    VStack(alignment: .leading, spacing: 8) {
                        gridArea(monthFmt: monthFmt, weekdayFmt: weekdayFmt)
                        scaleLegend
                    }
                }

                // Readout inset card
                LGInsetCard(cornerRadius: LG.radiusMD,
                            padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)) {
                    readoutContent(rangeFmt: rangeFmt, dayReadoutFmt: dayReadoutFmt)
                }
            }
            .padding(14)
        }
        .frame(width: store.totalWidth)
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
            HStack(spacing: 8) {
                if store.interactiveNav && store.canGoBack {
                    LGCircularGlassIconButton(symbol: "chevron.left", helpText: t("panel.back")) {
                        store.onBack?()
                    }
                }

                Text(t("heat.title"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(LG.inkPrimary)
                    .lgGlassTextShadow()

                Spacer(minLength: 8)

                LGSegmentPills(
                    labels: ContribMode.allCases.map { t($0.titleKey) },
                    selectedIndex: store.mode.rawValue,
                    compact: true
                ) { idx in
                    store.mode = ContribMode(rawValue: idx) ?? .models
                }
            }
        }
    }

    private func gridArea(monthFmt: DateFormatter, weekdayFmt: DateFormatter) -> some View {
        let firstMon = store.firstColumnMonday
        let cols = store.columns
        let pitch = store.pitch
        let cell = store.cell
        let labelCol = store.labelColumn
        let firstDay = gridCalendar.startOfDay(for: store.start)

        let candidates = heatmapMonthCandidates(firstMonday: firstMon, columns: cols, calendar: gridCalendar)
        let labels = candidates.map { monthFmt.string(from: $0.date) }
        let nsFont = NSFont.systemFont(ofSize: 10, weight: .medium)
        let positions = candidates.map { Double(labelCol + CGFloat($0.column) * pitch) }
        let widths = labels.map { Double(ceil(($0 as NSString).size(withAttributes: [.font: nsFont]).width) + 2) }
        let visible = heatmapVisibleMonthIndices(positions: positions, widths: widths,
                                                 rightEdge: Double(labelCol + store.gridWidth))

        return VStack(alignment: .leading, spacing: 3) {
            // Month row
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: labelCol + store.gridWidth, height: monthRowHeight)
                ForEach(visible, id: \.self) { idx in
                    Text(labels[idx])
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(LG.inkSecondary)
                        .offset(x: CGFloat(positions[idx]), y: 0)
                }
            }
            .frame(height: monthRowHeight)

            // Weekday labels + 52x7 heat cells canvas
            HStack(alignment: .top, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    Color.clear.frame(width: labelCol - 6, height: gridHeight)
                    ForEach([0, 2, 4], id: \.self) { row in
                        if let day = gridCalendar.date(byAdding: .day, value: row, to: firstMon) {
                            Text(weekdayFmt.string(from: day))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(LG.inkTertiary)
                                .frame(width: labelCol - 6, alignment: .trailing)
                                .offset(y: CGFloat(row) * pitch - 1)
                        }
                    }
                }
                .frame(width: labelCol, height: gridHeight, alignment: .leading)

                Canvas { ctx, _ in
                    for col in 0..<cols {
                        for row in 0..<7 {
                            guard let day = gridCalendar.date(byAdding: .day, value: col * 7 + row,
                                                              to: firstMon) else { continue }
                            guard day >= firstDay, day <= store.end else { continue }
                            let rect = CGRect(x: CGFloat(col) * pitch,
                                              y: CGFloat(row) * pitch,
                                              width: cell, height: cell)
                            let path = Path(roundedRect: rect, cornerRadius: 2.5, style: .continuous)
                            ctx.fill(path, with: .color(lgHeatColor(level: store.level(for: store.days[day]))))
                            if day == store.hovered {
                                let ring = Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5),
                                                cornerRadius: 3.5, style: .continuous)
                                ctx.stroke(ring, with: .color(Color.white.opacity(0.92)), lineWidth: 1.5)
                            }
                        }
                    }
                }
                .frame(width: store.gridWidth, height: gridHeight)
                .overlay(
                    HeatmapHoverOverlay(
                        firstMonday: firstMon,
                        start: store.start,
                        end: store.end,
                        columns: cols,
                        pitch: pitch
                    ) { date in
                        if store.hovered != date { store.hovered = date }
                    }
                )
            }
        }
    }

    private var scaleLegend: some View {
        HStack(spacing: 4) {
            Spacer()
            Text(t("heat.low"))
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(LG.inkTertiary)
            ForEach(0...4, id: \.self) { lvl in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(lgHeatColor(level: lvl))
                    .frame(width: 9, height: 9)
            }
            Text(t("heat.high"))
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(LG.inkTertiary)
        }
    }

    @ViewBuilder
    private func readoutContent(rangeFmt: DateFormatter, dayReadoutFmt: DateFormatter) -> some View {
        if let hovered = store.hovered, let day = store.days[hovered] {
            let hero = store.mode == .cost
                ? fmtMoney(day.cost)
                : "\(fmtTokens(day.tokens))  \(t("heat.tokens"))"
            var parts = [dayReadoutFmt.string(from: day.date)]
            let _ = parts.append(store.mode == .cost ? fmtTokens(day.tokens) + " tokens" : fmtMoney(day.cost))
            let _ = {
                if day.messages > 0 { parts.append(t("heat.messages", fmtExact(day.messages))) }
                if let hit = day.cacheHitRate {
                    parts.append(t("heat.cache", Int((hit * 100).rounded())))
                }
                let top = day.slices(store.mode)
                    .sorted { store.mode == .cost ? $0.cost > $1.cost : $0.tokens > $1.tokens }
                    .prefix(3)
                parts += top.map { slice in
                    let value = store.mode == .cost ? fmtMoney(slice.cost) : fmtTokens(slice.tokens)
                    return "\(clipDisplay(slice.name, 14)) \(value)"
                }
            }()

            VStack(alignment: .leading, spacing: 3) {
                Text(hero)
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(LG.emerald)
                Text(parts.joined(separator: "  ·  "))
                    .font(.system(size: 11))
                    .foregroundColor(LG.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let active = store.days.values.filter { $0.tokens > 0 }.count
            let headline = store.streakInfo.current >= 2
                ? t("heat.activeDaysStreak", active, store.streakInfo.current, store.streakInfo.longest)
                : t("heat.activeDays", active)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(headline)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(LG.inkPrimary)
                    Spacer(minLength: 4)
                    if store.streakInfo.current >= 2 {
                        LGMicroBadge(
                            text: L10n.current == .zh
                                ? "连续 \(store.streakInfo.current) 天"
                                : "\(store.streakInfo.current)d streak",
                            symbol: "flame.fill",
                            tint: LG.amber.opacity(0.24),
                            solidFallback: LG.amber.opacity(0.32),
                            textColor: LG.amber
                        )
                    }
                }
                Text("\(rangeFmt.string(from: store.start)) – \(rangeFmt.string(from: store.end))")
                    .font(.system(size: 11))
                    .foregroundColor(LG.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Lightweight AppKit tracking overlay mapping mouse coordinates to exact GMT cell dates.
private struct HeatmapHoverOverlay: NSViewRepresentable {
    let firstMonday: Date
    let start: Date
    let end: Date
    let columns: Int
    let pitch: CGFloat
    let onHover: (Date?) -> Void

    func makeNSView(context: Context) -> HeatmapTrackNSView {
        let v = HeatmapTrackNSView()
        updateNSView(v, context: context)
        return v
    }

    func updateNSView(_ v: HeatmapTrackNSView, context: Context) {
        v.firstMonday = firstMonday
        v.start = start
        v.end = end
        v.columns = columns
        v.pitch = pitch
        v.onHover = onHover
    }

    final class HeatmapTrackNSView: NSView {
        var firstMonday = Date()
        var start = Date()
        var end = Date()
        var columns = 0
        var pitch: CGFloat = 13
        var onHover: ((Date?) -> Void)?

        override var isFlipped: Bool { true }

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
            let col = Int((p.x / pitch).rounded(.down))
            let row = Int((p.y / pitch).rounded(.down))
            guard col >= 0, col < columns, row >= 0, row < 7 else {
                onHover?(nil)
                return
            }
            guard let day = gridCalendar.date(byAdding: .day, value: col * 7 + row, to: firstMonday),
                  day >= gridCalendar.startOfDay(for: start), day <= end
            else {
                onHover?(nil)
                return
            }
            onHover?(day)
        }

        override func mouseExited(with event: NSEvent) {
            onHover?(nil)
        }
    }
}

// MARK: - Floating Liquid Glass Contributions Popover

final class ContribPopover: NSObject {
    static let shared = ContribPopover()

    private let store = LiquidGlassHeatmapStore()
    private var window: FloatingGlassWindow?
    private var hostingView: NSHostingView<LiquidGlassHeatmapView>?
    private weak var lastAnchor: NSView?
    private var keyMonitor: Any?
    private var built = false

    var onBack: (() -> Void)?
    var isShown: Bool { window?.isVisible ?? false }

    func show(days: [ContribDay], start: Date, end: Date, from anchor: NSView?,
              interactiveNav: Bool = false) {
        guard let anchor else { return }
        lastAnchor = anchor
        build()
        store.syncAccessibility()
        store.interactiveNav = interactiveNav
        store.canGoBack = onBack != nil
        store.hovered = nil
        store.load(days: days, start: start, end: end)
        store.languageVersion += 1

        NSApp.activate(ignoringOtherApps: true)
        resizeWindow()
        window?.makeKeyAndOrderFront(nil)
        window?.installOutsideClickDismiss()
        installKeyMonitor()
        DispatchQueue.main.async { [weak self] in self?.resizeWindow() }
    }

    func update(days: [ContribDay], start: Date, end: Date) {
        guard isShown else { return }
        store.load(days: days, start: start, end: end)
        resizeWindow()
        DispatchQueue.main.async { [weak self] in self?.resizeWindow() }
    }

    func refreshLanguage() {
        guard built else { return }
        store.languageVersion += 1
        resizeWindow()
    }

    func close() {
        guard isShown else { return }
        removeKeyMonitor()
        window?.removeOutsideClickDismiss()
        window?.orderOut(nil)
    }

    private func build() {
        guard !built else { return }
        built = true
        store.onBack = { [weak self] in
            self?.close()
            self?.onBack?()
        }
        let hosting = NSHostingView(rootView: LiquidGlassHeatmapView(store: store))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hostingView = hosting

        let win = FloatingGlassWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 270))
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = hosting
        win.onDismiss = { [weak self] in self?.close() }
        window = win
    }

    private func resizeWindow() {
        guard let win = window, let hosting = hostingView else { return }
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        let size = NSSize(width: store.totalWidth, height: max(220, ceil(fit.height)))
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
            guard let self, self.isShown else { return event }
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

    func snapshot(days: [ContribDay], start: Date, end: Date,
                  dark: Bool = false, hover: Date? = nil,
                  mode: ContribMode = .models) -> Data? {
        let snapStore = LiquidGlassHeatmapStore()
        snapStore.load(days: days, start: start, end: end)
        snapStore.mode = mode
        snapStore.hovered = hover
        snapStore.interactiveNav = false
        snapStore.reduceTransparency = false
        snapStore.reduceMotion = true
        snapStore.increaseContrast = false
        return renderSwiftUISnapshot(LiquidGlassHeatmapView(store: snapStore),
                                     width: snapStore.totalWidth, dark: dark)
    }
}
