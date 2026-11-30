// Generates the 1x + 2x HiDPI TIFF background image for the TokensBar DMG
// installer (`Resources/dmg-background.tiff` or a custom output path):
//
//     swift Tools/make-dmg-bg.swift [output.tiff] [preview.png]
//
// Pure AppKit / CoreGraphics, zero external dependencies. Harmonizes directly
// with TokensBar's obsidian-teal and emerald-mint AppIcon visual language.

import AppKit
import Foundation

let logicalW: CGFloat = 660
let logicalH: CGFloat = 420

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a).cgColor
}

func nsColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

/// Converts a top-left layout rect (Finder window coordinate space) into
/// CoreGraphics bottom-left coordinates.
func flipRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: logicalH - y - h, width: w, height: h)
}

func flipPoint(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: x, y: logicalH - y)
}

/// Sculpted lightning bolt path matching Tools/make-icon.swift.
func boltPath(in rect: CGRect) -> CGPath {
    func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
        CGPoint(x: rect.minX + rect.width * nx, y: rect.minY + rect.height * ny)
    }
    let pts = [
        pt(0.60, 0.99),
        pt(0.11, 0.43),
        pt(0.46, 0.43),
        pt(0.38, 0.01),
        pt(0.89, 0.57),
        pt(0.54, 0.57),
    ]
    let cornerR = min(rect.width, rect.height) * 0.065
    let p = CGMutablePath()
    let n = pts.count
    let startMid = CGPoint(x: (pts[n - 1].x + pts[0].x) / 2, y: (pts[n - 1].y + pts[0].y) / 2)
    p.move(to: startMid)
    for i in 0..<n {
        let curr = pts[i]
        let next = pts[(i + 1) % n]
        p.addArc(tangent1End: curr, tangent2End: next, radius: cornerR)
    }
    p.closeSubpath()
    return p
}

func drawText(_ string: String, in rect: CGRect, font: NSFont, color: NSColor,
              align: NSTextAlignment = .left) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineBreakMode = .byTruncatingTail
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style,
    ]
    NSAttributedString(string: string, attributes: attrs).draw(in: rect)
}

func renderBackground(scale: Int) -> Data {
    let pxW = Int(logicalW) * scale
    let pxH = Int(logicalH) * scale
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("failed to create bitmap at \(scale)x")
    }
    rep.size = NSSize(width: logicalW, height: logicalH)

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("failed to create graphics context at \(scale)x")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)

    // 1. Atmospheric misty glacial-teal stage backdrop
    if let stageGrad = CGGradient(
        colorsSpace: space,
        colors: [srgb(233, 243, 243), srgb(218, 234, 235), srgb(205, 225, 227)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    ) {
        cg.drawLinearGradient(
            stageGrad,
            start: CGPoint(x: logicalW * 0.5, y: logicalH),
            end: CGPoint(x: logicalW * 0.5, y: 0),
            options: []
        )
    }

    // Soft mint-teal ambient radial glow behind the center drag track
    if let aura = CGGradient(
        colorsSpace: space,
        colors: [srgb(74, 188, 174, 0.16), srgb(56, 146, 142, 0.05), srgb(56, 146, 142, 0.0)] as CFArray,
        locations: [0.0, 0.5, 1.0]
    ) {
        let center = flipPoint(logicalW * 0.5, 224)
        cg.drawRadialGradient(
            aura,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: 270,
            options: [.drawsAfterEndLocation]
        )
    }

    // Subtle telemetry dot-matrix grid on the stage
    cg.saveGState()
    cg.setFillColor(srgb(36, 92, 96, 0.13))
    let step: CGFloat = 18
    var gx: CGFloat = 18
    while gx < logicalW - 12 {
        var gy: CGFloat = 104
        while gy < logicalH - 12 {
            let pt = flipPoint(gx, gy)
            cg.fillEllipse(in: CGRect(x: pt.x - 0.85, y: pt.y - 0.85, width: 1.7, height: 1.7))
            gy += step
        }
        gx += step
    }
    cg.restoreGState()

    // 2. Signature Deep Obsidian-Teal Header Banner (top 86pt)
    let headerH: CGFloat = 86
    let headerRect = flipRect(0, 0, logicalW, headerH)
    cg.saveGState()
    cg.clip(to: headerRect)
    if let headGrad = CGGradient(
        colorsSpace: space,
        colors: [srgb(24, 52, 58), srgb(13, 30, 35), srgb(8, 19, 23)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    ) {
        cg.drawLinearGradient(
            headGrad,
            start: CGPoint(x: 0, y: headerRect.maxY),
            end: CGPoint(x: logicalW, y: headerRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    if let headAura = CGGradient(
        colorsSpace: space,
        colors: [srgb(84, 218, 186, 0.24), srgb(46, 134, 130, 0.06), srgb(10, 24, 28, 0.0)] as CFArray,
        locations: [0.0, 0.5, 1.0]
    ) {
        let c = flipPoint(565, 44)
        cg.drawRadialGradient(headAura, startCenter: c, startRadius: 0, endCenter: c, endRadius: 150, options: [])
    }
    cg.restoreGState()

    // Crisp luminous emerald-teal accent line under the header
    if let lineGrad = CGGradient(
        colorsSpace: space,
        colors: [srgb(46, 118, 118, 0.45), srgb(112, 232, 200, 0.85), srgb(46, 118, 118, 0.45)] as CFArray,
        locations: [0.0, 0.5, 1.0]
    ) {
        let lineRect = flipRect(0, headerH - 1.5, logicalW, 1.5)
        cg.saveGState()
        cg.clip(to: lineRect)
        cg.drawLinearGradient(lineGrad, start: CGPoint(x: 0, y: lineRect.midY), end: CGPoint(x: logicalW, y: lineRect.midY), options: [])
        cg.restoreGState()
    }

    // Header Left: Mini glass squircle + glowing bolt + brand title & subtitle
    let badgeRect = flipRect(28, 22, 42, 42)
    let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 11, cornerHeight: 11, transform: nil)
    cg.saveGState()
    cg.addPath(badgePath)
    cg.setFillColor(srgb(36, 94, 96, 0.55))
    cg.fillPath()
    cg.addPath(badgePath)
    cg.setStrokeColor(srgb(142, 244, 216, 0.36))
    cg.setLineWidth(1)
    cg.strokePath()
    cg.restoreGState()

    let boltRect = CGRect(x: badgeRect.minX + 11, y: badgeRect.minY + 8, width: 20, height: 26)
    let bolt = boltPath(in: boltRect)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -1), blur: 6, color: srgb(115, 255, 215, 0.55))
    cg.addPath(bolt)
    cg.setFillColor(srgb(240, 255, 248))
    cg.fillPath()
    cg.restoreGState()

    drawText("TokensBar",
             in: flipRect(82, 21, 220, 24),
             font: .systemFont(ofSize: 19, weight: .bold),
             color: nsColor(244, 252, 251))
    drawText("tokens.ci in your macOS menu bar",
             in: flipRect(82, 46, 300, 18),
             font: .systemFont(ofSize: 12, weight: .medium),
             color: nsColor(154, 204, 200))

    // Header Right: 5 ascending miniature telemetry bars echoing the AppIcon + pill
    let barHeights: [CGFloat] = [10, 15, 21, 27, 34]
    let barColors: [(CGColor, CGColor)] = [
        (srgb(52, 134, 138, 0.85), srgb(32, 86, 92, 0.85)),
        (srgb(58, 158, 154, 0.90), srgb(36, 102, 106, 0.90)),
        (srgb(66, 184, 166, 0.95), srgb(40, 122, 120, 0.95)),
        (srgb(82, 214, 178, 0.98), srgb(44, 146, 132, 0.98)),
        (srgb(138, 250, 210, 1.00), srgb(48, 182, 152, 1.00)),
    ]
    for (i, bh) in barHeights.enumerated() {
        let bx = 576 + CGFloat(i) * 11.5
        let by = 60 - bh
        let rect = flipRect(bx, by, 7.5, bh)
        let path = CGPath(roundedRect: rect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        if let g = CGGradient(colorsSpace: space, colors: [barColors[i].0, barColors[i].1] as CFArray, locations: [0, 1]) {
            cg.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
        }
        cg.restoreGState()
    }

    let badgeText = "Universal · macOS 13+"
    let pillRect = flipRect(422, 31, 138, 24)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
    cg.saveGState()
    cg.addPath(pillPath)
    cg.setFillColor(srgb(255, 255, 255, 0.08))
    cg.fillPath()
    cg.addPath(pillPath)
    cg.setStrokeColor(srgb(154, 232, 216, 0.24))
    cg.setLineWidth(0.75)
    cg.strokePath()
    cg.restoreGState()
    drawText(badgeText,
             in: flipRect(422, 35, 138, 16),
             font: .systemFont(ofSize: 10.5, weight: .semibold),
             color: nsColor(186, 232, 224),
             align: .center)

    // 3. Left & Right Glass Pedestals (aligned to Finder icon centers: x=176 and x=484, y=214)
    // Finder places the icon centered around (x, y) and its filename label right beneath it.
    let leftCard = flipRect(88, 132, 176, 194)
    let rightCard = flipRect(396, 132, 176, 194)

    // Left pedestal: frosted elevated white-teal card for TokensBar.app
    let leftPath = CGPath(roundedRect: leftCard, cornerWidth: 24, cornerHeight: 24, transform: nil)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: srgb(16, 44, 48, 0.11))
    cg.addPath(leftPath)
    cg.setFillColor(srgb(255, 255, 255, 0.78))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(leftPath)
    cg.setStrokeColor(srgb(46, 103, 107, 0.22))
    cg.setLineWidth(1.25)
    cg.strokePath()
    cg.restoreGState()

    // Subtle top label inside left pedestal
    drawText("APP",
             in: flipRect(88, 143, 176, 14),
             font: .systemFont(ofSize: 9.5, weight: .bold),
             color: nsColor(46, 103, 107, 0.72),
             align: .center)

    // Right pedestal: inviting emerald-mint dashed drop target for Applications
    let rightPath = CGPath(roundedRect: rightCard, cornerWidth: 24, cornerHeight: 24, transform: nil)
    cg.saveGState()
    cg.addPath(rightPath)
    cg.setFillColor(srgb(56, 152, 144, 0.09))
    cg.fillPath()
    cg.addPath(rightPath)
    cg.setStrokeColor(srgb(46, 118, 116, 0.56))
    cg.setLineWidth(1.75)
    cg.setLineDash(phase: 0, lengths: [7, 5])
    cg.strokePath()
    cg.restoreGState()

    drawText("DROP HERE · 拖到这里",
             in: flipRect(396, 143, 176, 14),
             font: .systemFont(ofSize: 9.5, weight: .bold),
             color: nsColor(36, 106, 102, 0.85),
             align: .center)

    // Balanced medium slate-teal backing pills right behind Finder's icon text labels
    // so labels stay crisp in BOTH macOS Light Mode (dark text) and Dark Mode (white text).
    for cx in [176.0, 484.0] as [CGFloat] {
        let lblPill = flipRect(cx - 69, 276, 138, 22)
        let lblPath = CGPath(roundedRect: lblPill, cornerWidth: 11, cornerHeight: 11, transform: nil)
        cg.saveGState()
        cg.addPath(lblPath)
        cg.setFillColor(srgb(96, 128, 132, 0.34))
        cg.fillPath()
        cg.restoreGState()
    }

    // 4. Center Signature Telemetry Energy Chevron Trail (x = 282..363, centered y = 214)
    let centerY: CGFloat = 214
    let trackRect = flipRect(284, centerY - 1.75, 76, 3.5)
    let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 1.75, cornerHeight: 1.75, transform: nil)
    cg.saveGState()
    cg.addPath(trackPath)
    cg.clip()
    if let tGrad = CGGradient(
        colorsSpace: space,
        colors: [srgb(46, 103, 107, 0.14), srgb(56, 158, 148, 0.55), srgb(56, 178, 152, 0.92)] as CFArray,
        locations: [0.0, 0.6, 1.0]
    ) {
        cg.drawLinearGradient(tGrad, start: CGPoint(x: trackRect.minX, y: trackRect.midY), end: CGPoint(x: trackRect.maxX, y: trackRect.midY), options: [])
    }
    cg.restoreGState()

    // 3 graduated rounded chevrons flowing left → right
    let chevronSpecs: [(x: CGFloat, alpha: CGFloat, width: CGFloat)] = [
        (306, 0.38, 2.8),
        (332, 0.70, 3.2),
        (358, 1.00, 3.8),
    ]
    for spec in chevronSpecs {
        let p = CGMutablePath()
        let top = flipPoint(spec.x - 10, centerY - 14)
        let mid = flipPoint(spec.x + 5, centerY)
        let bot = flipPoint(spec.x - 10, centerY + 14)
        p.move(to: top)
        p.addLine(to: mid)
        p.addLine(to: bot)

        cg.saveGState()
        if spec.alpha > 0.9 {
            cg.setShadow(offset: .zero, blur: 8, color: srgb(62, 206, 176, 0.55))
        }
        cg.addPath(p)
        cg.setStrokeColor(srgb(36, 114, 112, spec.alpha))
        cg.setLineWidth(spec.width)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.strokePath()
        cg.restoreGState()
    }

    // Floating bilingual action pill directly beneath the energy trail
    let actionPill = flipRect(274, 250, 112, 24)
    let actionPath = CGPath(roundedRect: actionPill, cornerWidth: 12, cornerHeight: 12, transform: nil)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: srgb(12, 34, 38, 0.16))
    cg.addPath(actionPath)
    cg.setFillColor(srgb(24, 62, 66, 0.94))
    cg.fillPath()
    cg.restoreGState()
    drawText("Drag · 拖入安装",
             in: flipRect(274, 254, 112, 16),
             font: .systemFont(ofSize: 10.5, weight: .semibold),
             color: nsColor(232, 252, 248),
             align: .center)

    // 5. Crisp bottom instruction strip
    drawText("Drag TokensBar.app into Applications to install  ·  将 TokensBar.app 拖入 Applications 即可完成安装",
             in: flipRect(24, 370, logicalW - 48, 18),
             font: .systemFont(ofSize: 11.5, weight: .medium),
             color: nsColor(58, 92, 95, 0.88),
             align: .center)

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("failed to encode png at \(scale)x")
    }
    return png
}

let fm = FileManager.default
let root = fm.currentDirectoryPath
let args = CommandLine.arguments
let outTiff = args.count > 1 ? args[1] : (root + "/Resources/dmg-background.tiff")
let previewPng = args.count > 2 ? args[2] : nil

let tmpDir = NSTemporaryDirectory() + "tokensbar-dmg-bg-\(ProcessInfo.processInfo.processIdentifier)"
try? fm.removeItem(atPath: tmpDir)
try fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(atPath: tmpDir) }

let img1x = tmpDir + "/bg.png"
let img2x = tmpDir + "/bg@2x.png"
try renderBackground(scale: 1).write(to: URL(fileURLWithPath: img1x))
try renderBackground(scale: 2).write(to: URL(fileURLWithPath: img2x))

if let previewPng {
    try? fm.removeItem(atPath: previewPng)
    try fm.copyItem(atPath: img2x, toPath: previewPng)
}

let outURL = URL(fileURLWithPath: outTiff)
try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let tiffutil = Process()
tiffutil.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
tiffutil.arguments = ["-cathidpicheck", img1x, img2x, "-out", outTiff]
try tiffutil.run()
tiffutil.waitUntilExit()
guard tiffutil.terminationStatus == 0 else { exit(tiffutil.terminationStatus) }

let bytes = ((try? fm.attributesOfItem(atPath: outTiff)[.size]) as? Int) ?? 0
print("wrote \(outTiff) (\(bytes) bytes, 1x+2x HiDPI)")
