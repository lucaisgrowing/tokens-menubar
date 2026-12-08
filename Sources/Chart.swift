// Model & tool (client) distribution donut + elevated legend, shown when a usage
// card in the panel or row in the menu is clicked.

import AppKit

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

/// Categorical slots in a fixed order — the order itself is the colour-blind
/// safety mechanism, so slots are assigned by entity and never cycled or
/// re-ranked.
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

/// Custom teal pill segmented control shared by the chart and contributions
/// popovers so every secondary view matches the main panel & settings page.
final class PillSegmentControl: NSView {
    var labels: [String] = [] { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    var selectedIndex: Int = 0 { didSet { if oldValue != selectedIndex { needsDisplay = true } } }
    var onChange: ((Int) -> Void)?

    private var hovered: Int?
    private let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private let padH: CGFloat = 10
    private let heightVal: CGFloat = 24
    private var segRects: [NSRect] = []

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        let totalW = segmentWidths().reduce(0, +) + 4
        return NSSize(width: max(44, totalW), height: heightVal)
    }

    private func segmentWidths() -> [CGFloat] {
        labels.map { ceil(measure($0, font: font).width) + padH * 2 }
    }

    private func layoutSegments() -> [NSRect] {
        let widths = segmentWidths()
        var out: [NSRect] = []
        var x: CGFloat = 2
        for w in widths {
            out.append(NSRect(x: x, y: 2, width: w, height: bounds.height - 4))
            x += w
        }
        return out
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = tokensAccent
        fill(bounds, radius: 8, colour: panelSurface)
        stroke(bounds, radius: 8, colour: panelBorder, width: 0.75)

        segRects = layoutSegments()
        for (i, label) in labels.enumerated() where segRects.indices.contains(i) {
            let r = segRects[i]
            let isSelected = i == selectedIndex
            if isSelected {
                fillGradient(r, radius: 6, from: tokensAccentBright, to: accent, angle: 90)
            } else if hovered == i {
                fill(r, radius: 6, colour: panelHover)
            }
            let fg: NSColor = isSelected ? .white : (hovered == i ? .labelColor : .secondaryLabelColor)
            text(label, in: NSRect(x: r.minX, y: r.midY - 7, width: r.width, height: 14),
                 font: font, colour: fg, align: .center)
        }
    }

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
        let hit = layoutSegments().firstIndex { $0.contains(p) }
        if hit != hovered { hovered = hit; needsDisplay = true }
    }

    override func mouseExited(with event: NSEvent) {
        if hovered != nil { hovered = nil; needsDisplay = true }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let hit = layoutSegments().firstIndex(where: { $0.contains(p) }),
              hit != selectedIndex else { return }
        selectedIndex = hit
        onChange?(hit)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

/// Matching rounded chevron-left back button used across secondary popovers.
final class PopoverBackButton: NSView {
    var onClick: (() -> Void)?
    private var hovered = false
    private var pressed = false

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 24, height: 24) }

    override func draw(_ dirtyRect: NSRect) {
        fill(bounds, radius: 7, colour: pressed ? panelHover : (hovered ? panelSurfaceHover : panelSurface))
        stroke(bounds, radius: 7, colour: panelBorder, width: 0.75)
        icon("chevron.left", in: bounds, size: 10.5,
             colour: hovered ? .labelColor : .secondaryLabelColor)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; pressed = false; needsDisplay = true }
    override func mouseDown(with event: NSEvent) { pressed = true; needsDisplay = true }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        needsDisplay = true
        if inside { onClick?() }
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

final class ChartView: NSView {
    var slices: [ChartDatum] = [] { didSet { needsDisplay = true } }
    var metric: ChartMetric = .tokens { didSet { needsDisplay = true } }

    private let donutDiameter: CGFloat = 166
    private let ringWidth: CGFloat = 26
    private let rowHeight: CGFloat = 25
    private let outerPad: CGFloat = 14
    private let cardPad: CGFloat = 12
    private let barHeight: CGFloat = 24
    private let hitSlop: CGFloat = 7

    private var legendRects: [NSRect] = []
    private var donutCentre = CGPoint.zero
    private var donutRadius: CGFloat = 0
    private var barRect = NSRect.zero

    private var hovered: Int? {
        didSet { if oldValue != hovered { needsDisplay = true } }
    }

    func setHoverForSnapshot(_ index: Int?) { hovered = index }

    func setRevealForSnapshot(_ value: CGFloat) {
        revealTimer?.invalidate()
        reveal = min(max(value, 0), 1)
        needsDisplay = true
    }

    private var reveal: CGFloat = 1
    private var revealTimer: Timer?

    private var usesBar: Bool { slices.count <= 2 }

    var fittingHeight: CGFloat {
        let plotCardH: CGFloat = usesBar ? (cardPad * 2 + 38 + barHeight + 6) : (cardPad * 2 + donutDiameter + 6)
        let legendCardH: CGFloat = cardPad * 2 + CGFloat(max(slices.count, 1)) * rowHeight
        return 6 + plotCardH + 10 + legendCardH + outerPad
    }

    private func fmt(_ d: ChartDatum) -> String {
        metric == .tokens ? fmtTokens(d.tokens) : fmtMoney(d.cost)
    }

    // MARK: Animation

    func animateIn() {
        let startValue: CGFloat = revealTimer == nil ? 0 : reveal
        revealTimer?.invalidate()
        revealTimer = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            reveal = 1
            needsDisplay = true
            return
        }
        reveal = startValue
        let start = Date()
        let duration = 0.32
        revealTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) {
            [weak self] timer in
            guard let self else { return timer.invalidate() }
            let t = min(1, Date().timeIntervalSince(start) / duration)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                self.reveal = 1
                self.needsDisplay = true
                timer.invalidate(); self.revealTimer = nil
                return
            }
            self.reveal = startValue + (1 - startValue) * CGFloat(1 - pow(1 - t, 3))
            self.needsDisplay = true
            if t >= 1 { timer.invalidate(); self.revealTimer = nil }
        }
    }

    deinit { revealTimer?.invalidate() }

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
        hovered = index(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) { hovered = nil }

    private func index(at point: CGPoint) -> Int? {
        if let i = legendRects.firstIndex(where: { $0.contains(point) }) {
            return i
        }
        let total = slices.reduce(0.0) { $0 + $1.value(metric) }
        guard total > 0 else { return nil }

        if usesBar {
            guard barRect.insetBy(dx: -hitSlop, dy: -hitSlop).contains(point) else { return nil }
            let fraction = min(max((point.x - barRect.minX) / barRect.width, 0), 0.999)
            return slice(atFraction: Double(fraction), total: total)
        }

        let dx = point.x - donutCentre.x, dy = point.y - donutCentre.y
        let r = (dx * dx + dy * dy).squareRoot()
        let inner = donutRadius - ringWidth / 2 - hitSlop
        let outer = donutRadius + ringWidth / 2 + hitSlop
        guard r >= inner, r <= outer else { return nil }
        var theta = .pi / 2 - atan2(dy, dx)
        if theta < 0 { theta += .pi * 2 }
        return slice(atFraction: Double(theta / (.pi * 2)), total: total)
    }

    private func slice(atFraction f: Double, total: Double) -> Int? {
        var acc = 0.0
        for (i, s) in slices.enumerated() {
            acc += s.value(metric) / total
            if f <= acc { return i }
        }
        return slices.indices.last
    }

    override func draw(_ dirtyRect: NSRect) {
        let total = slices.reduce(0.0) { $0 + $1.value(metric) }
        legendRects = []

        let cardW = bounds.width - outerPad * 2
        let plotCardH: CGFloat = usesBar ? (cardPad * 2 + 38 + barHeight + 6) : (cardPad * 2 + donutDiameter + 6)
        let plotCard = NSRect(x: outerPad, y: bounds.maxY - 6 - plotCardH, width: cardW, height: plotCardH)
        let legendCardH = cardPad * 2 + CGFloat(max(slices.count, 1)) * rowHeight
        let legendCard = NSRect(x: outerPad, y: plotCard.minY - 10 - legendCardH, width: cardW, height: legendCardH)

        drawCard(plotCard, radius: 12)
        drawCard(legendCard, radius: 12)

        guard total > 0 else {
            drawCentred(t("chart.noData"), at: CGPoint(x: plotCard.midX, y: plotCard.midY),
                        font: .systemFont(ofSize: 13), color: .secondaryLabelColor)
            drawCentred("—", at: CGPoint(x: legendCard.midX, y: legendCard.midY),
                        font: .systemFont(ofSize: 12), color: .tertiaryLabelColor)
            return
        }

        if usesBar {
            let bar = NSRect(x: plotCard.minX + cardPad, y: plotCard.minY + cardPad + 2,
                             width: plotCard.width - cardPad * 2, height: barHeight)
            barRect = bar
            drawReadout(total: total, origin: CGPoint(x: plotCard.minX + cardPad, y: plotCard.maxY - cardPad))
            drawSplitBar(total: total, in: bar)
        } else {
            donutCentre = CGPoint(x: plotCard.midX, y: plotCard.midY)
            donutRadius = (donutDiameter - ringWidth) / 2
            drawDonut(total: total, centre: donutCentre)
            drawCentreLabel(total: total, centre: donutCentre)
        }

        let peak = max(1e-9, slices.map { $0.value(metric) }.max() ?? 1)
        var y = legendCard.maxY - cardPad - rowHeight
        for (i, slice) in slices.enumerated() {
            let row = NSRect(x: legendCard.minX + 6, y: y + 1,
                             width: legendCard.width - 12, height: rowHeight - 2)
            legendRects.append(row)
            drawLegendRow(slice, index: i, share: slice.value(metric) / total,
                          relWidth: CGFloat(slice.value(metric) / peak), in: row)
            y -= rowHeight
        }
    }

    private func drawReadout(total: Double, origin: CGPoint) {
        let hoveredSlice = hovered.flatMap { slices.indices.contains($0) ? slices[$0] : nil }
        let caption = hoveredSlice?.label
            ?? (metric == .cost ? t("chart.estimated") : t("chart.total"))
        let shown = hoveredSlice?.value(metric) ?? total
        let value = metric == .tokens ? fmtTokens(Int(shown)) : fmtMoney(shown)
        draw(caption, at: NSRect(x: origin.x, y: origin.y - 14, width: bounds.width - outerPad * 2 - cardPad * 2, height: 14),
             font: .systemFont(ofSize: 11, weight: .medium), colour: .secondaryLabelColor, alignment: .left)
        draw(value, at: NSRect(x: origin.x, y: origin.y - 36, width: bounds.width - outerPad * 2 - cardPad * 2, height: 22),
             font: .monospacedDigitSystemFont(ofSize: 21, weight: .bold),
             colour: .labelColor, alignment: .left)
    }

    private func drawSplitBar(total: Double, in rect: NSRect) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let gap: CGFloat = 2
        cg.saveGState()
        NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
        cg.clip(to: NSRect(x: rect.minX, y: rect.minY,
                           width: rect.width * reveal, height: rect.height))
        var x = rect.minX
        for (i, slice) in slices.enumerated() {
            let full = CGFloat(slice.value(metric) / total) * rect.width
            let isLast = i == slices.count - 1
            let w = isLast ? rect.maxX - x : max(full - gap, 1)
            colour(i).setFill()
            NSRect(x: x, y: rect.minY, width: w, height: rect.height).fill()
            x += full
        }
        cg.restoreGState()
    }

    private func colour(_ i: Int) -> NSColor {
        let base = chartPalette[i % chartPalette.count]
        guard let hovered, hovered != i else { return base }
        return base.withAlphaComponent(0.30)
    }

    private func drawDonut(total: Double, centre: CGPoint) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let gap = 2.2 / donutRadius
        cg.saveGState()
        cg.setLineCap(.butt)

        var start = CGFloat.pi / 2
        let limit = CGFloat.pi * 2 * reveal
        var travelled: CGFloat = 0
        for (i, slice) in slices.enumerated() {
            let sweep = CGFloat(slice.value(metric) / total) * .pi * 2
            let remaining = limit - travelled
            if remaining > 0 {
                let drawn = max(min(sweep, remaining) - gap, gap)
                let lifted = hovered == i
                cg.setLineWidth(ringWidth + (lifted ? 5 : 0))
                cg.setStrokeColor(colour(i).cgColor)
                cg.addArc(center: centre, radius: donutRadius,
                          startAngle: start - gap / 2, endAngle: start - gap / 2 - drawn,
                          clockwise: true)
                cg.strokePath()
            }
            travelled += sweep
            start -= sweep
        }
        cg.restoreGState()
    }

    private func drawCentreLabel(total: Double, centre: CGPoint) {
        let hoveredSlice = hovered.flatMap { slices.indices.contains($0) ? slices[$0] : nil }
        let caption = hoveredSlice?.label
            ?? (metric == .cost ? t("chart.estimated") : t("chart.total"))
        let shown = hoveredSlice?.value(metric) ?? total
        let value = metric == .tokens ? fmtTokens(Int(shown)) : fmtMoney(shown)
        let inner = donutRadius - ringWidth / 2
        draw(clipDisplay(caption, 18),
             at: NSRect(x: centre.x - inner, y: centre.y + 6, width: inner * 2, height: 14),
             font: .systemFont(ofSize: 11, weight: .medium), colour: .secondaryLabelColor, alignment: .center)
        drawCentred(value, at: CGPoint(x: centre.x, y: centre.y - 11),
                    font: .monospacedDigitSystemFont(ofSize: 21, weight: .bold),
                    color: .labelColor)
    }

    private func drawLegendRow(_ slice: ChartDatum, index: Int, share: Double,
                               relWidth: CGFloat, in row: NSRect) {
        let isHovered = hovered == index
        let baseCol = chartPalette[index % chartPalette.count]
        // Proportional subtle tint bar echoing the main panel's model rows
        let barW = max(18, row.width * relWidth)
        let barAlpha: CGFloat = isHovered ? 0.18 : (hovered == nil ? 0.09 : 0.04)
        baseCol.withAlphaComponent(barAlpha).setFill()
        NSBezierPath(roundedRect: NSRect(x: row.minX, y: row.minY, width: barW, height: row.height),
                     xRadius: 6, yRadius: 6).fill()
        if isHovered {
            baseCol.withAlphaComponent(0.35).setStroke()
            let ring = NSBezierPath(roundedRect: row.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            ring.lineWidth = 0.75
            ring.stroke()
        }

        let dot = NSRect(x: row.minX + 7, y: row.midY - 4, width: 8, height: 8)
        colour(index).setFill()
        NSBezierPath(ovalIn: dot).fill()

        let dim = hovered != nil && !isHovered
        let nameFont = NSFont.systemFont(ofSize: 12, weight: isHovered ? .semibold : .medium)
        let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5,
                                                          weight: isHovered ? .semibold : .regular)
        let pctFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let ink: NSColor = dim ? .tertiaryLabelColor : .labelColor
        let subInk: NSColor = dim ? .tertiaryLabelColor : .secondaryLabelColor
        let percentX = row.maxX - 48
        let valueX = percentX - 72
        let textY = row.midY - 8

        draw(slice.label, at: NSRect(x: row.minX + 21, y: textY, width: valueX - row.minX - 25, height: 16),
             font: nameFont, colour: ink, alignment: .left)
        draw(fmt(slice), at: NSRect(x: valueX, y: textY, width: 68, height: 16),
             font: numberFont, colour: subInk, alignment: .right)
        draw(String(format: "%.1f%%", share * 100),
             at: NSRect(x: percentX, y: textY, width: 42, height: 16),
             font: pctFont, colour: ink, alignment: .right)
    }

    private func draw(_ s: String, at rect: NSRect, font: NSFont, colour: NSColor,
                      alignment: NSTextAlignment) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: s, attributes: [
            .font: font, .foregroundColor: colour, .paragraphStyle: style,
        ]).draw(in: rect)
    }

    private func drawCentred(_ s: String, at point: CGPoint, font: NSFont, color: NSColor) {
        let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: point.x - size.width / 2, y: point.y - size.height / 2))
    }
}

/// Popover anchored to the status item showing per-model or per-tool breakdowns.
final class ChartPopover: NSObject {
    static let shared = ChartPopover()

    private let popover = NSPopover()
    private let chart = ChartView()
    private let heading = NSTextField(labelWithString: "")
    private var backButton: PopoverBackButton!
    private var scopeToggle: PillSegmentControl!
    private var dimToggle: PillSegmentControl!
    private var toggle: PillSegmentControl!
    private var headingLeading: NSLayoutConstraint!
    private var chartHeight: NSLayoutConstraint!
    private var scope: ChartScope = .today
    private var dimension: ChartDimension = .models
    private var data: [ChartDatum] = []
    private var metric: ChartMetric = .tokens
    private var built = false

    var onFetchData: ((ChartScope, ChartDimension) -> [ChartDatum])?
    var onBack: (() -> Void)?

    private let width: CGFloat = 396
    private let headerHeight: CGFloat = 46

    func show(scope: ChartScope, dimension: ChartDimension = .models,
              data: [ChartDatum], from anchor: NSView?,
              interactiveNav: Bool = false) {
        guard let anchor else { return }
        self.scope = scope
        self.dimension = dimension
        self.data = data
        build()
        setNavVisible(interactiveNav)
        localise()
        reload()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        chart.animateIn()
    }

    func update(scope: ChartScope, dimension: ChartDimension = .models, data: [ChartDatum]) {
        guard popover.isShown, self.scope == scope, self.dimension == dimension else { return }
        self.data = data
        reload()
    }

    func refreshLanguage() {
        guard built else { return }
        localise()
        reload()
    }

    private func setNavVisible(_ visible: Bool) {
        backButton.isHidden = !visible || onBack == nil
        let showInteractive = visible && onFetchData != nil
        scopeToggle.isHidden = !showInteractive
        dimToggle.isHidden = !showInteractive
        heading.isHidden = showInteractive
        headingLeading.constant = backButton.isHidden ? 16 : 44
    }

    private func build() {
        guard !built else { return }
        built = true

        let back = PopoverBackButton()
        back.translatesAutoresizingMaskIntoConstraints = false
        back.isHidden = true
        back.onClick = { [weak self] in
            self?.popover.performClose(nil)
            self?.onBack?()
        }
        self.backButton = back

        heading.font = .systemFont(ofSize: 12.5, weight: .semibold)
        heading.textColor = .labelColor
        heading.translatesAutoresizingMaskIntoConstraints = false

        let scopeToggle = PillSegmentControl()
        scopeToggle.translatesAutoresizingMaskIntoConstraints = false
        scopeToggle.isHidden = true
        scopeToggle.onChange = { [weak self] idx in
            guard let self else { return }
            let next: ChartScope = idx == 1 ? .lifetime : .today
            guard next != self.scope else { return }
            self.scope = next
            if let fetched = self.onFetchData?(self.scope, self.dimension) { self.data = fetched }
            self.localise()
            self.reload()
            self.chart.animateIn()
        }
        self.scopeToggle = scopeToggle

        let dimToggle = PillSegmentControl()
        dimToggle.translatesAutoresizingMaskIntoConstraints = false
        dimToggle.isHidden = true
        dimToggle.onChange = { [weak self] idx in
            guard let self else { return }
            let next: ChartDimension = idx == 1 ? .clients : .models
            guard next != self.dimension else { return }
            self.dimension = next
            if let fetched = self.onFetchData?(self.scope, self.dimension) { self.data = fetched }
            self.localise()
            self.reload()
            self.chart.animateIn()
        }
        self.dimToggle = dimToggle

        let toggle = PillSegmentControl()
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.onChange = { [weak self] idx in
            guard let self else { return }
            self.metric = idx == 1 ? .cost : .tokens
            self.reload()
            self.chart.animateIn()
        }
        self.toggle = toggle

        chart.translatesAutoresizingMaskIntoConstraints = false
        chartHeight = chart.heightAnchor.constraint(equalToConstant: 320)

        let content = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 366))
        content.addSubview(back)
        content.addSubview(heading)
        content.addSubview(scopeToggle)
        content.addSubview(dimToggle)
        content.addSubview(toggle)
        content.addSubview(chart)
        headingLeading = heading.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16)
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            back.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            back.widthAnchor.constraint(equalToConstant: 24),
            back.heightAnchor.constraint(equalToConstant: 24),
            headingLeading,
            heading.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            scopeToggle.leadingAnchor.constraint(equalTo: heading.leadingAnchor),
            scopeToggle.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            dimToggle.leadingAnchor.constraint(equalTo: scopeToggle.trailingAnchor, constant: 6),
            dimToggle.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            toggle.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            chart.topAnchor.constraint(equalTo: toggle.bottomAnchor, constant: 4),
            chart.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            chart.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            chartHeight,
        ])

        let vc = NSViewController()
        vc.view = content
        popover.contentViewController = vc
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func localise() {
        toggle.labels = [t("chart.tokens"), t("chart.cost")]
        toggle.selectedIndex = metric == .cost ? 1 : 0
        scopeToggle.labels = [t("chart.scopeToday"), t("chart.scopeLifetime")]
        scopeToggle.selectedIndex = scope == .lifetime ? 1 : 0
        dimToggle.labels = [t("chart.dimModels"), t("chart.dimClients")]
        dimToggle.selectedIndex = dimension == .clients ? 1 : 0
        let titleKey: String
        switch (scope, dimension) {
        case (.today, .models): titleKey = "chart.titleToday"
        case (.lifetime, .models): titleKey = "chart.titleLifetime"
        case (.today, .clients): titleKey = "chart.titleTodayClients"
        case (.lifetime, .clients): titleKey = "chart.titleLifetimeClients"
        }
        heading.stringValue = t(titleKey)
    }

    private func reload() {
        chart.metric = metric
        chart.slices = chartSlices(data, metric: metric)
        chartHeight.constant = chart.fittingHeight
        popover.contentSize = NSSize(width: width, height: headerHeight + chart.fittingHeight)
    }

    func snapshot(scope: ChartScope, data: [ChartDatum], metric: ChartMetric,
                  dark: Bool = false, hover: Int? = nil, reveal: CGFloat = 1) -> Data? {
        self.scope = scope
        self.dimension = .models
        self.data = data
        self.metric = metric
        build()
        setNavVisible(false)
        localise()
        toggle.selectedIndex = metric == .cost ? 1 : 0
        reload()
        chart.setHoverForSnapshot(hover)
        chart.setRevealForSnapshot(reveal)
        guard let view = popover.contentViewController?.view else { return nil }
        let size = NSSize(width: width, height: headerHeight + chart.fittingHeight)

        let host = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.contentView = view
        view.frame = NSRect(origin: .zero, size: size)
        view.wantsLayer = true
        view.layer?.backgroundColor = colorFrom(hex: dark ? "202324" : "eff3f3").cgColor
        view.layoutSubtreeIfNeeded()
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
