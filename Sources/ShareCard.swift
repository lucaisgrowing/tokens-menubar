// A shareable stats card rendered offscreen at 2x Retina in TokensBar's
// signature obsidian-teal (dark) and alabaster-teal (light) telemetry style.

import AppKit

enum Embed {
    static func normalizedBase(_ apiBase: String) -> String {
        let trimmed = apiBase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "https://tokens.ci" }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    static func imageURL(user: String, apiBase: String = "https://tokens.ci",
                         dark: Bool, view3D: Bool = false) -> String {
        let u = user.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? user
        return "\(normalizedBase(apiBase))/api/embed/\(u)/svg?view=\(view3D ? "3d" : "2d")&theme=\(dark ? "dark" : "light")"
    }

    static func profileURL(user: String, apiBase: String = "https://tokens.ci") -> String {
        let u = user.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? user
        return "\(normalizedBase(apiBase))/u/\(u)"
    }

    static func markdown(user: String, apiBase: String = "https://tokens.ci",
                         dark: Bool, view3D: Bool = false) -> String {
        "[![Tokens Stats](\(imageURL(user: user, apiBase: apiBase, dark: dark, view3D: view3D)))](\(profileURL(user: user, apiBase: apiBase)))"
    }
}

final class ShareCardView: NSView {
    var config = Config(username: "")
    var server: ServerStats?
    var dark = true

    override var isFlipped: Bool { true }

    private static let scale: CGFloat = 2
    static let size = NSSize(width: 720 * scale, height: 248 * scale)

    override func draw(_ dirtyRect: NSRect) {
        let s = Self.scale
        let w = bounds.width
        let h = bounds.height
        let pad: CGFloat = 26 * s

        // 1. Signature atmospheric obsidian-teal (dark) or alabaster-teal (light) backdrop
        let bgTop = dark ? hex("152e33") : hex("f4fafa")
        let bgBot = dark ? hex("0a171a") : hex("e5f1f1")
        fillGradient(bounds, radius: 0, from: bgTop, to: bgBot, angle: 120)

        if let cg = NSGraphicsContext.current?.cgContext,
           let space = CGColorSpace(name: CGColorSpace.sRGB) {
            let auraColors = (dark
                ? [hex("3cd6b0").withAlphaComponent(0.18).cgColor,
                   hex("2e676b").withAlphaComponent(0.05).cgColor,
                   NSColor.clear.cgColor]
                : [hex("389b94").withAlphaComponent(0.11).cgColor,
                   hex("389b94").withAlphaComponent(0.03).cgColor,
                   NSColor.clear.cgColor]) as CFArray
            if let aura = CGGradient(colorsSpace: space, colors: auraColors, locations: [0, 0.5, 1]) {
                let c = CGPoint(x: w * 0.84, y: h * 0.22)
                cg.drawRadialGradient(aura, startCenter: c, startRadius: 0,
                                      endCenter: c, endRadius: w * 0.42, options: [])
            }
        }

        let primary = dark ? hex("f2faf9") : hex("102224")
        let secondary = dark ? hex("8fb1b4") : hex("536f72")
        let accent = dark ? hex("6be3c8") : hex("246367")
        let cardFill = dark ? NSColor(white: 1, alpha: 0.055) : NSColor(white: 1, alpha: 0.78)
        let cardBorder = dark ? NSColor(white: 1, alpha: 0.11) : hex("2e676b").withAlphaComponent(0.16)
        let outerBorder = dark ? hex("7be0cc").withAlphaComponent(0.22) : hex("2e676b").withAlphaComponent(0.20)

        stroke(bounds.insetBy(dx: 1 * s, dy: 1 * s), radius: 14 * s, colour: outerBorder, width: 1.5 * s)

        // 2. Header: luminous bolt squircle + @handle + Top XX% & flame streak pills
        let emblem = NSRect(x: pad, y: 20 * s, width: 34 * s, height: 34 * s)
        fillGradient(emblem, radius: 9 * s,
                     from: dark ? hex("2e7573") : hex("388a84"),
                     to: dark ? hex("1a474b") : hex("24595d"), angle: 135)
        stroke(emblem, radius: 9 * s, colour: NSColor.white.withAlphaComponent(0.24), width: 1 * s)
        icon("bolt.fill", in: emblem, size: 16 * s, colour: hex("e8fff9"))

        let user = config.username.isEmpty ? "tokens" : "@" + config.username
        let userFont = NSFont.systemFont(ofSize: 19 * s, weight: .bold)
        let userW = min(240 * s, ceil(measure(user, font: userFont).width) + 6 * s)
        let userX = emblem.maxX + 12 * s
        text(user, in: NSRect(x: userX, y: 18 * s, width: userW, height: 24 * s),
             font: userFont, colour: primary)

        var pillX = userX + userW + 8 * s
        if let st = server?.allTime, st.rank > 0, st.totalUsers > 0 {
            let pct = max(1, min(100, Int((Double(st.rank) / Double(st.totalUsers) * 100).rounded(.up))))
            let label = "Top \(pct)%"
            let pf = NSFont.monospacedDigitSystemFont(ofSize: 10.5 * s, weight: .semibold)
            let pw = ceil(measure(label, font: pf).width) + 16 * s
            let pr = NSRect(x: pillX, y: 22 * s, width: pw, height: 19 * s)
            fill(pr, radius: 9.5 * s, colour: accent.withAlphaComponent(dark ? 0.18 : 0.13))
            stroke(pr, radius: 9.5 * s, colour: accent.withAlphaComponent(0.35), width: 0.75 * s)
            text(label, in: NSRect(x: pr.minX, y: pr.minY + 3 * s, width: pw, height: 14 * s),
                 font: pf, colour: accent, align: .center)
            pillX = pr.maxX + 6 * s
        }
        if let streak = server?.currentStreak, streak >= 2 {
            let label = "\(streak)d streak"
            let pf = NSFont.monospacedDigitSystemFont(ofSize: 10.5 * s, weight: .semibold)
            let pw = ceil(measure(label, font: pf).width) + 26 * s
            let pr = NSRect(x: pillX, y: 22 * s, width: pw, height: 19 * s)
            let orange = NSColor.systemOrange
            fill(pr, radius: 9.5 * s, colour: orange.withAlphaComponent(0.16))
            stroke(pr, radius: 9.5 * s, colour: orange.withAlphaComponent(0.38), width: 0.75 * s)
            icon("flame.fill", in: NSRect(x: pr.minX + 6 * s, y: pr.minY + 3.5 * s, width: 11 * s, height: 11 * s),
                 size: 9.5 * s, colour: orange)
            text(label, in: NSRect(x: pr.minX + 18 * s, y: pr.minY + 3 * s, width: pw - 22 * s, height: 14 * s),
                 font: pf, colour: orange)
        }

        let host = URL(string: Embed.normalizedBase(config.apiBase))?.host ?? "tokens.ci"
        text("\(host)/u/\(config.username)",
             in: NSRect(x: w - pad - 240 * s, y: 21 * s, width: 240 * s, height: 18 * s),
             font: .systemFont(ofSize: 11.5 * s, weight: .semibold), colour: secondary, align: .right)

        var subLeft = "Updated \(utcStamp(server?.updatedAt ?? Date())) (UTC)"
        if let a = server?.contribStart, let b = server?.contribEnd {
            subLeft += "  ·  \(dayStamp(a)) → \(dayStamp(b))"
        }
        text(subLeft, in: NSRect(x: userX, y: 42 * s, width: w - userX - pad, height: 15 * s),
             font: .systemFont(ofSize: 10.5 * s, weight: .medium), colour: secondary)

        // 3. Four elevated glass KPI tiles
        let rankValue: Int = {
            if let r = server?.allTime?.rank, r > 0 { return r }
            if let r = server?.rank, r > 0 { return r }
            return 0
        }()
        let stats: [(String, String, NSColor)] = [
            ("LIFETIME TOKENS", fmtExact(server?.totalTokens ?? 0), accent),
            ("ESTIMATED COST", fmtMoney(server?.totalCost ?? 0), primary),
            ("ALL-TIME RANK", rankValue > 0 ? "#\(rankValue)" : "#—", primary),
            ("ACTIVE DAYS", "\(server?.activeDays ?? 0)", primary),
        ]
        let gap: CGFloat = 10 * s
        let tileW = (w - pad * 2 - gap * CGFloat(stats.count - 1)) / CGFloat(stats.count)
        let tileY: CGFloat = 72 * s
        let tileH: CGFloat = 76 * s
        for (i, stat) in stats.enumerated() {
            let tile = NSRect(x: pad + (tileW + gap) * CGFloat(i), y: tileY, width: tileW, height: tileH)
            fill(tile, radius: 11 * s, colour: cardFill)
            stroke(tile, radius: 11 * s, colour: cardBorder, width: 1 * s)
            let innerW = tile.width - 20 * s
            text(stat.0, in: NSRect(x: tile.minX + 10 * s, y: tile.minY + 12 * s, width: innerW, height: 14 * s),
                 font: .systemFont(ofSize: 9.5 * s, weight: .bold), colour: secondary)
            var size: CGFloat = 21
            while size > 12,
                  measure(stat.1, font: .monospacedDigitSystemFont(ofSize: size * s, weight: .bold)).width > innerW {
                size -= 1
            }
            text(stat.1,
                 in: NSRect(x: tile.minX + 10 * s, y: tile.minY + (34 + (21 - size) * 0.45) * s,
                            width: innerW, height: 28 * s),
                 font: .monospacedDigitSystemFont(ofSize: size * s, weight: .bold), colour: stat.2)
        }

        // 4. Bottom Model Distribution Strip + Legend + Wordmark
        let slices = chartSlices((server?.models ?? []).map {
            ChartDatum(label: $0.model, tokens: $0.tokens, cost: $0.cost)
        }, metric: .tokens, keep: 4)
        let barY: CGFloat = 166 * s
        let barRect = NSRect(x: pad, y: barY, width: w - pad * 2, height: 10 * s)
        fill(barRect, radius: 5 * s, colour: dark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.07))
        let totalModelTokens = Double(slices.reduce(0) { $0 + $1.tokens })
        if totalModelTokens > 0, let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            NSBezierPath(roundedRect: barRect, xRadius: 5 * s, yRadius: 5 * s).addClip()
            var bx = barRect.minX
            let segGap = 2 * s
            for (i, slice) in slices.enumerated() {
                let frac = CGFloat(Double(slice.tokens) / totalModelTokens)
                let segW = i == slices.count - 1 ? (barRect.maxX - bx) : max(4 * s, barRect.width * frac - segGap)
                chartPalette[i % chartPalette.count].setFill()
                NSRect(x: bx, y: barRect.minY, width: segW, height: barRect.height).fill()
                bx += segW + segGap
            }
            cg.restoreGState()
        }

        // Compact model legend on bottom-left, wordmark on bottom-right
        let legendY: CGFloat = 188 * s
        var lx = pad
        let maxLegendX = w - pad - 125 * s
        let lf = NSFont.systemFont(ofSize: 10.5 * s, weight: .medium)
        for (i, slice) in slices.enumerated() where totalModelTokens > 0 {
            let pct = Int((Double(slice.tokens) / totalModelTokens * 100).rounded())
            let item = "\(clipDisplay(slice.label, 18)) \(pct)%"
            let iw = ceil(measure(item, font: lf).width) + 20 * s
            guard lx + iw <= maxLegendX else { break }
            let dot = NSRect(x: lx, y: legendY + 4 * s, width: 7 * s, height: 7 * s)
            chartPalette[i % chartPalette.count].setFill()
            NSBezierPath(ovalIn: dot).fill()
            text(item, in: NSRect(x: lx + 11 * s, y: legendY, width: iw - 11 * s, height: 15 * s),
                 font: lf, colour: secondary)
            lx += iw + 4 * s
        }

        text("⚡ TokensBar",
             in: NSRect(x: w - pad - 110 * s, y: legendY, width: 110 * s, height: 15 * s),
             font: .systemFont(ofSize: 10.5 * s, weight: .semibold), colour: accent, align: .right)
    }

    private func hex(_ h: String) -> NSColor {
        var v: UInt64 = 0; Scanner(string: h).scanHexInt64(&v)
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255,
                       green: CGFloat((v >> 8) & 0xff) / 255,
                       blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }

    private func utcStamp(_ d: Date) -> String { Self.stamp(d, "MMM d, yyyy") }
    private func dayStamp(_ d: Date) -> String { Self.stamp(d, "MMM d, yyyy") }
    private static func stamp(_ d: Date, _ fmt: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = fmt
        return f.string(from: d)
    }

    static func render(config: Config, server: ServerStats?, dark: Bool = true) -> Data? {
        let view = ShareCardView(frame: NSRect(origin: .zero, size: size))
        view.config = config; view.server = server; view.dark = dark
        let host = NSWindow(contentRect: view.frame, styleMask: [.borderless],
                            backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.contentView = view
        view.layoutSubtreeIfNeeded()
        view.display()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }
}
