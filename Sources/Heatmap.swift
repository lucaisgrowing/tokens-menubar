// Daily token activity as a year-long heat grid, harmonised with TokensBar's
// signature ocean-teal → luminous emerald-mint palette and elevated card UI.

import AppKit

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

/// Ocean-teal → luminous emerald-mint ramp matching TokensBar's AppIcon & panel accent.
private let heatHexLight = ["bce6df", "6ec4ba", "399694", "1f5f63"]
private let heatHexDark = ["173b3e", "24686b", "3aa39a", "6be3c8"]

private func heatColor(level: Int) -> NSColor {
    guard level > 0 else {
        return NSColor(name: NSColor.Name("tokensbar.heat.empty")) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(white: dark ? 1 : 0, alpha: dark ? 0.065 : 0.065)
        }
    }
    let slot = min(level, 4) - 1
    return NSColor(name: NSColor.Name("tokensbar.heat.\(slot)")) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return colorFrom(hex: dark ? heatHexDark[slot] : heatHexLight[slot])
    }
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

final class HeatmapView: NSView {
    var days: [Date: ContribDay] = [:] {
        didSet { recomputeCostCuts(); needsDisplay = true }
    }
    var mode: ContribMode = .models { didSet { needsDisplay = true } }
    var start = Date() { didSet { needsDisplay = true } }
    var end = Date() { didSet { needsDisplay = true } }

    private let cell: CGFloat = 10
    private let gap: CGFloat = 3
    private let outerPad: CGFloat = 14
    private let cardPad: CGFloat = 12
    private let labelColumn: CGFloat = 30
    private let monthRow: CGFloat = 16
    private let readoutHeight: CGFloat = 46
    private var pitch: CGFloat { cell + gap }

    private var hovered: Date?
    private var costCuts: [Double] = []
    private var streakInfo: (current: Int, longest: Int) = (0, 0)
    private var firstColumnMonday = Date()
    private var columns = 0

    private var formatterLang: Lang?
    private var monthFmt = DateFormatter()
    private var weekdayFmt = DateFormatter()
    private var rangeFmt = DateFormatter()
    private var dayReadoutFmt = DateFormatter()

    private func ensureFormatters() {
        guard formatterLang != L10n.current else { return }
        formatterLang = L10n.current
        let locale = displayLocale()
        let tz = gridCalendar.timeZone
        for (fmt, template) in [(monthFmt, "MMM"), (weekdayFmt, "EEE"),
                                (rangeFmt, "MMM d, yyyy"), (dayReadoutFmt, "EEE, MMM d, yyyy")] {
            fmt.locale = locale
            fmt.timeZone = tz
            fmt.setLocalizedDateFormatFromTemplate(template)
        }
    }

    var neededSize: NSSize {
        recomputeColumns()
        let gridWidth = CGFloat(columns) * pitch - gap
        let cardW = cardPad * 2 + labelColumn + gridWidth
        let gridCardH = cardPad * 2 + monthRow + 7 * pitch - gap + 22
        return NSSize(width: outerPad * 2 + cardW,
                      height: 6 + gridCardH + 10 + readoutHeight + outerPad)
    }

    private func recomputeCostCuts() {
        let costs = days.values.map(\.cost).filter { $0 > 0 }.sorted()
        if costs.count >= 4 {
            costCuts = [0.25, 0.5, 0.75].map { costs[Int(Double(costs.count - 1) * $0)] }
        } else {
            costCuts = []
        }
        let activeKeys = Set(days.values.filter { $0.tokens > 0 }.map { dayFormatter.string(from: $0.date) })
        streakInfo = computeStreaks(activeDayKeys: activeKeys, todayKey: dayFormatter.string(from: Date()))
    }

    private func level(_ day: ContribDay?) -> Int {
        guard let day else { return 0 }
        guard mode == .cost else { return day.level }
        guard day.cost > 0 else { return 0 }
        guard costCuts.count == 3 else { return 2 }
        if day.cost <= costCuts[0] { return 1 }
        if day.cost <= costCuts[1] { return 2 }
        if day.cost <= costCuts[2] { return 3 }
        return 4
    }

    private func recomputeColumns() {
        let cal = gridCalendar
        let startWeek = cal.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        firstColumnMonday = startWeek
        let weeks = cal.dateComponents([.weekOfYear], from: startWeek, to: end).weekOfYear ?? 0
        columns = max(1, weeks + 1)
    }

    // MARK: Hover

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
        let newValue = date(at: p)
        if newValue != hovered { hovered = newValue; needsDisplay = true }
    }

    override func mouseExited(with event: NSEvent) {
        if hovered != nil { hovered = nil; needsDisplay = true }
    }

    private func cardRects() -> (gridCard: NSRect, readoutCard: NSRect) {
        let gridCardH = cardPad * 2 + monthRow + 7 * pitch - gap + 22
        let w = bounds.width - outerPad * 2
        let gridCard = NSRect(x: outerPad, y: bounds.maxY - 6 - gridCardH, width: w, height: gridCardH)
        let readoutCard = NSRect(x: outerPad, y: gridCard.minY - 10 - readoutHeight, width: w, height: readoutHeight)
        return (gridCard, readoutCard)
    }

    private func gridOrigin(in gridCard: NSRect) -> CGPoint {
        CGPoint(x: gridCard.minX + cardPad + labelColumn,
                y: gridCard.maxY - cardPad - monthRow - pitch)
    }

    private func date(at point: CGPoint) -> Date? {
        let (gridCard, _) = cardRects()
        let origin = gridOrigin(in: gridCard)
        let col = Int(((point.x - origin.x) / pitch).rounded(.down))
        let rowFromTop = Int(((origin.y + cell - point.y) / pitch).rounded(.down))
        guard col >= 0, col < columns, rowFromTop >= 0, rowFromTop < 7 else { return nil }
        guard let day = gridCalendar.date(byAdding: .day, value: col * 7 + rowFromTop,
                                          to: firstColumnMonday) else { return nil }
        guard day >= gridCalendar.startOfDay(for: start), day <= end else { return nil }
        return day
    }

    override func draw(_ dirtyRect: NSRect) {
        recomputeColumns()
        let (gridCard, readoutCard) = cardRects()
        drawCard(gridCard, radius: 12)
        drawCard(readoutCard, radius: 11)

        let origin = gridOrigin(in: gridCard)
        let cal = gridCalendar
        let firstDay = cal.startOfDay(for: start)

        drawMonthLabels(origin: origin, rightEdge: gridCard.maxX - cardPad)
        drawWeekdayLabels(origin: origin, leftX: gridCard.minX + cardPad)

        for col in 0..<columns {
            for row in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: col * 7 + row,
                                         to: firstColumnMonday) else { continue }
                guard day >= firstDay, day <= end else { continue }
                let rect = NSRect(x: origin.x + CGFloat(col) * pitch,
                                  y: origin.y - CGFloat(row) * pitch,
                                  width: cell, height: cell)
                heatColor(level: level(days[day])).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5).fill()
                if day == hovered {
                    tokensAccentBright.setStroke()
                    let ring = NSBezierPath(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5),
                                            xRadius: 3.5, yRadius: 3.5)
                    ring.lineWidth = 1.5
                    ring.stroke()
                }
            }
        }

        drawScaleLegend(in: gridCard)
        drawReadout(in: readoutCard)
    }

    private func drawMonthLabels(origin: CGPoint, rightEdge: CGFloat) {
        ensureFormatters()
        let f = monthFmt
        let font = NSFont.systemFont(ofSize: 10, weight: .medium)
        let candidates = heatmapMonthCandidates(firstMonday: firstColumnMonday, columns: columns, calendar: gridCalendar)
        let labels = candidates.map { f.string(from: $0.date) }
        let positions = candidates.map { Double(origin.x + CGFloat($0.column) * pitch) }
        let widths = labels.map { Double(ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 1) }
        let visible = heatmapVisibleMonthIndices(positions: positions, widths: widths,
                                                  rightEdge: Double(rightEdge))
        for index in visible {
            drawText(labels[index], at: NSRect(x: positions[index], y: origin.y + pitch + 1,
                                               width: widths[index], height: 13),
                     font: font, colour: .secondaryLabelColor, alignment: .left)
        }
    }

    private func drawWeekdayLabels(origin: CGPoint, leftX: CGFloat) {
        ensureFormatters()
        let f = weekdayFmt
        for row in [0, 2, 4] {
            guard let day = gridCalendar.date(byAdding: .day, value: row,
                                              to: firstColumnMonday) else { continue }
            drawText(f.string(from: day),
                     at: NSRect(x: leftX, y: origin.y - CGFloat(row) * pitch - 1,
                                width: labelColumn - 6, height: 13),
                     font: .systemFont(ofSize: 10), colour: .secondaryLabelColor, alignment: .right)
        }
    }

    private func drawScaleLegend(in gridCard: NSRect) {
        let y = gridCard.minY + 10
        let swatch: CGFloat = 9
        var x = gridCard.maxX - cardPad - CGFloat(5) * (swatch + 3) - 34
        drawText(t("heat.low"), at: NSRect(x: x - 34, y: y - 2, width: 30, height: 13),
                 font: .systemFont(ofSize: 10), colour: .secondaryLabelColor, alignment: .right)
        for level in 0...4 {
            heatColor(level: level).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: swatch, height: swatch),
                         xRadius: 2.5, yRadius: 2.5).fill()
            x += swatch + 3
        }
        drawText(t("heat.high"), at: NSRect(x: x + 4, y: y - 2, width: 32, height: 13),
                 font: .systemFont(ofSize: 10), colour: .secondaryLabelColor, alignment: .left)
    }

    private func drawReadout(in card: NSRect) {
        ensureFormatters()
        let x = card.minX + cardPad
        let w = card.width - cardPad * 2
        let topY = card.maxY - 22
        let subY = card.minY + 7

        guard let hovered, let day = days[hovered] else {
            let active = days.values.filter { $0.tokens > 0 }.count
            let headline = streakInfo.current >= 2
                ? t("heat.activeDaysStreak", active, streakInfo.current, streakInfo.longest)
                : t("heat.activeDays", active)
            drawText(headline, at: NSRect(x: x, y: topY, width: w, height: 16),
                     font: .systemFont(ofSize: 12.5, weight: .semibold),
                     colour: .labelColor, alignment: .left)
            drawText("\(rangeFmt.string(from: start)) – \(rangeFmt.string(from: end))",
                     at: NSRect(x: x, y: subY, width: w, height: 14),
                     font: .systemFont(ofSize: 11), colour: .secondaryLabelColor, alignment: .left)
            return
        }

        let hero = mode == .cost ? fmtMoney(day.cost)
                                 : "\(fmtTokens(day.tokens))  \(t("heat.tokens"))"
        drawText(hero, at: NSRect(x: x, y: topY, width: w, height: 16),
                 font: .monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
                 colour: tokensAccentInk, alignment: .left)

        var parts = [dayReadoutFmt.string(from: day.date)]
        parts.append(mode == .cost ? fmtTokens(day.tokens) + " tokens" : fmtMoney(day.cost))
        if day.messages > 0 { parts.append(t("heat.messages", fmtExact(day.messages))) }
        if let hit = day.cacheHitRate {
            parts.append(t("heat.cache", Int((hit * 100).rounded())))
        }
        let top = day.slices(mode)
            .sorted { mode == .cost ? $0.cost > $1.cost : $0.tokens > $1.tokens }
            .prefix(3)
        parts += top.map { slice in
            let value = mode == .cost ? fmtMoney(slice.cost) : fmtTokens(slice.tokens)
            return "\(clipDisplay(slice.name, 14)) \(value)"
        }
        drawText(parts.joined(separator: "  ·  "),
                 at: NSRect(x: x, y: subY, width: w, height: 14),
                 font: .systemFont(ofSize: 11), colour: .secondaryLabelColor, alignment: .left)
    }

    private func drawText(_ s: String, at rect: NSRect, font: NSFont, colour: NSColor,
                          alignment: NSTextAlignment) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: s, attributes: [
            .font: font, .foregroundColor: colour, .paragraphStyle: style,
        ]).draw(in: rect)
    }

    func setHoverForSnapshot(_ date: Date?) { hovered = date; needsDisplay = true }
}

/// Popover for the contributions grid, anchored to the status item.
final class ContribPopover: NSObject {
    static let shared = ContribPopover()

    private let popover = NSPopover()
    private let grid = HeatmapView()
    private let heading = NSTextField(labelWithString: "")
    private var backButton: PopoverBackButton!
    private var headingLeading: NSLayoutConstraint!
    private var toggle: PillSegmentControl!
    private var gridWidth: NSLayoutConstraint!
    private var gridHeight: NSLayoutConstraint!
    private var built = false

    var onBack: (() -> Void)?
    var isShown: Bool { popover.isShown }

    func show(days: [ContribDay], start: Date, end: Date, from anchor: NSView?,
              interactiveNav: Bool = false) {
        guard let anchor else { return }
        build()
        setBackVisible(interactiveNav)
        load(days: days, start: start, end: end)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
    }

    private func setBackVisible(_ visible: Bool) {
        backButton.isHidden = !visible || onBack == nil
        headingLeading.constant = backButton.isHidden ? 16 : 44
    }

    func update(days: [ContribDay], start: Date, end: Date) {
        guard popover.isShown else { return }
        load(days: days, start: start, end: end)
    }

    func refreshLanguage() {
        guard built else { return }
        localise()
        grid.needsDisplay = true
    }

    private func localise() {
        heading.stringValue = t("heat.title")
        toggle.labels = ContribMode.allCases.map { t($0.titleKey) }
        toggle.selectedIndex = grid.mode.rawValue
    }

    private func load(days: [ContribDay], start: Date, end: Date) {
        grid.days = Dictionary(days.map { (gridCalendar.startOfDay(for: $0.date), $0) },
                               uniquingKeysWith: { a, _ in a })
        grid.start = start
        grid.end = end
        localise()
        let size = grid.neededSize
        gridWidth.constant = size.width
        gridHeight.constant = size.height
        popover.contentSize = NSSize(width: size.width, height: size.height + 44)
    }

    private func build() {
        guard !built else { return }
        built = true
        heading.font = .systemFont(ofSize: 12.5, weight: .semibold)
        heading.textColor = .labelColor
        heading.translatesAutoresizingMaskIntoConstraints = false
        grid.translatesAutoresizingMaskIntoConstraints = false

        let toggle = PillSegmentControl()
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.onChange = { [weak self] idx in
            self?.grid.mode = ContribMode(rawValue: idx) ?? .models
        }
        self.toggle = toggle

        let back = PopoverBackButton()
        back.translatesAutoresizingMaskIntoConstraints = false
        back.isHidden = true
        back.onClick = { [weak self] in
            self?.popover.performClose(nil)
            self?.onBack?()
        }
        self.backButton = back

        let content = NSView()
        content.addSubview(back)
        content.addSubview(heading)
        content.addSubview(toggle)
        content.addSubview(grid)
        gridWidth = grid.widthAnchor.constraint(equalToConstant: 700)
        gridHeight = grid.heightAnchor.constraint(equalToConstant: 210)
        headingLeading = heading.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16)
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            back.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            back.widthAnchor.constraint(equalToConstant: 24),
            back.heightAnchor.constraint(equalToConstant: 24),
            headingLeading,
            heading.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            toggle.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            grid.topAnchor.constraint(equalTo: toggle.bottomAnchor, constant: 4),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            gridWidth, gridHeight,
        ])

        let vc = NSViewController()
        vc.view = content
        popover.contentViewController = vc
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func snapshot(days: [ContribDay], start: Date, end: Date,
                  dark: Bool = false, hover: Date? = nil,
                  mode: ContribMode = .models) -> Data? {
        build()
        setBackVisible(false)
        load(days: days, start: start, end: end)
        grid.mode = mode
        toggle.selectedIndex = mode.rawValue
        guard let view = popover.contentViewController?.view else { return nil }
        let size = popover.contentSize
        let host = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.contentView = view
        view.frame = NSRect(origin: .zero, size: size)
        view.wantsLayer = true
        view.layer?.backgroundColor = colorFrom(hex: dark ? "202324" : "eff3f3").cgColor
        view.layoutSubtreeIfNeeded()
        grid.setHoverForSnapshot(hover)
        view.display()
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(ceil(view.bounds.width * scale)),
                                         pixelsHigh: Int(ceil(view.bounds.height * scale)),
                                         bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        view.layer?.backgroundColor = nil
        host.contentView = nil
        popover.contentViewController?.view = view
        return rep.representation(using: .png, properties: [:])
    }
}
