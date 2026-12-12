// Native macOS Liquid Glass design system following Duoasa/Liquid-Glass-Design-Spec:
//   - Converged design tokens (tokens.json)
//   - Native SwiftUI .glassEffect(.clear, in: shape) + GlassEffectContainer on macOS 26+
//   - Adjustable dark feathered gradient + low-frequency micro-aurora refraction layer
//   - Single-layer dark inset reading cards (No Glass-on-Glass)
//   - Complete 4-state OS & accessibility fallback matrix

import AppKit
import SwiftUI

// MARK: - Converged Design Tokens (tokens.json)

enum LGPreferences {
    static var glassClarity: String = "balanced"
    static var glassOpacity: Double = 0.60
    static var glassBlur: Bool = true
}

enum LG {
    // Luminous Pastel Accents (dark glass surfaces)
    static let blue = Color(red: 0.36, green: 0.58, blue: 0.98)       // #5C94FA
    static let emerald = Color(red: 0.30, green: 0.86, blue: 0.56)    // #4CDB90
    static let emeraldGlassTint = Color(red: 0.18, green: 0.86, blue: 0.48).opacity(0.40)
    static let emeraldSolidFallback = Color(red: 0.161, green: 0.722, blue: 0.420) // #29B86B
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.32)      // #FABE52
    static let violet = Color(red: 0.68, green: 0.56, blue: 1.00)     // #AD8FFF
    static let cyan = Color(red: 0.32, green: 0.82, blue: 0.92)       // #52D1EB
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.46)      // #FF7A75

    // Categorical luminous pastel palette for charts & model bars on dark glass
    static let seriesColors: [Color] = [
        blue, coral, emerald, amber, violet, cyan,
        Color(red: 0.95, green: 0.52, blue: 0.72),
        Color(red: 0.58, green: 0.88, blue: 0.44),
    ]

    // Dark Ink
    static let inkPrimary = Color.white.opacity(0.96)
    static let inkSecondary = Color.white.opacity(0.72)
    static let inkTertiary = Color.white.opacity(0.56)
    static let onPrimaryButton = Color(red: 0.059, green: 0.059, blue: 0.059) // #0F0F0F
    static let onPrimaryButtonDisabled = Color(red: 0.259, green: 0.259, blue: 0.259) // #424242

    // Dark Surfaces
    static func insetCard(reducedTransparency: Bool) -> Color {
        Color.black.opacity(reducedTransparency ? 0.48 : 0.30)
    }
    static func statusPill(reducedTransparency: Bool) -> Color {
        Color.black.opacity(reducedTransparency ? 0.48 : 0.34)
    }
    static func segmentTrack(reducedTransparency: Bool) -> Color {
        Color.black.opacity(reducedTransparency ? 0.50 : 0.36)
    }
    static let scrimTop = Color(red: 0.045, green: 0.060, blue: 0.075)
    static let scrimBottom = Color(red: 0.060, green: 0.075, blue: 0.095)

    // Borders
    static let cardSubtle = Color.white.opacity(0.07)
    static let hairlineDivider = Color.white.opacity(0.07)
    static let highContrastStroke = Color.white.opacity(0.30)

    static func windowTopLitGradient(highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [Color.white.opacity(0.44), Color.white.opacity(0.20), Color.white.opacity(0.04)]
                : [Color.white.opacity(0.24), Color.white.opacity(0.08), Color.white.opacity(0.04)],
            startPoint: .top,
            endPoint: .bottom)
    }

    // Converged Radii (style: .continuous)
    static let radiusXS: CGFloat = 8
    static let radiusSM: CGFloat = 10
    static let radiusMD: CGFloat = 12
    static let radiusLG: CGFloat = 14
    static let radiusXL: CGFloat = 16
    static let radius2XL: CGFloat = 22

    // Control Heights
    static let controlXS: CGFloat = 20
    static let controlSM: CGFloat = 28
    static let controlMD: CGFloat = 36
    static let controlLG: CGFloat = 44

    // Motion curves
    static let hoverAnim: Animation = .easeOut(duration: 0.14)
    static let pressAnim: Animation = .easeOut(duration: 0.09)
    static let iconHoverAnim: Animation = .easeOut(duration: 0.12)
    static let iconPressAnim: Animation = .easeOut(duration: 0.08)
    static let stageTransition: Animation = .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.32)
}

enum LGAuroraPreset {
    case activeEmerald
    case brandBlue
    case warningAmber

    var stops: (Color, Color, Color) {
        switch self {
        case .activeEmerald:
            return (Color(red: 0.02, green: 0.59, blue: 0.41),
                    Color(red: 0.20, green: 0.83, blue: 0.60),
                    Color(red: 0.01, green: 0.52, blue: 0.78))
        case .brandBlue:
            return (Color(red: 0.15, green: 0.39, blue: 0.92),
                    Color(red: 0.22, green: 0.74, blue: 0.97),
                    Color(red: 0.31, green: 0.27, blue: 0.90))
        case .warningAmber:
            return (Color(red: 0.76, green: 0.25, blue: 0.05),
                    Color(red: 0.98, green: 0.57, blue: 0.24),
                    Color(red: 0.75, green: 0.09, blue: 0.36))
        }
    }

    var radialAccent: Color {
        switch self {
        case .activeEmerald: return LG.emerald
        case .brandBlue: return LG.blue
        case .warningAmber: return LG.amber
        }
    }
}

// MARK: - Environment Keys (liquid-glass.md §4)

private struct LGReduceTransparencyKey: EnvironmentKey { static let defaultValue = false }
private struct LGReduceMotionKey: EnvironmentKey { static let defaultValue = false }
private struct LGIncreaseContrastKey: EnvironmentKey { static let defaultValue = false }
private struct LGFeatherPresetKey: EnvironmentKey { static let defaultValue = "balanced" }
private struct LGGlassOpacityKey: EnvironmentKey { static let defaultValue = 0.60 }
private struct LGGlassBlurKey: EnvironmentKey { static let defaultValue = true }
private struct LGOffscreenSnapshotKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var lgReduceTransparency: Bool {
        get { self[LGReduceTransparencyKey.self] }
        set { self[LGReduceTransparencyKey.self] = newValue }
    }
    var lgReduceMotion: Bool {
        get { self[LGReduceMotionKey.self] }
        set { self[LGReduceMotionKey.self] = newValue }
    }
    var lgIncreaseContrast: Bool {
        get { self[LGIncreaseContrastKey.self] }
        set { self[LGIncreaseContrastKey.self] = newValue }
    }
    var lgFeatherPreset: String {
        get { self[LGFeatherPresetKey.self] }
        set { self[LGFeatherPresetKey.self] = newValue }
    }
    var lgGlassOpacity: Double {
        get { self[LGGlassOpacityKey.self] }
        set { self[LGGlassOpacityKey.self] = newValue }
    }
    var lgGlassBlur: Bool {
        get { self[LGGlassBlurKey.self] }
        set { self[LGGlassBlurKey.self] = newValue }
    }
    var lgOffscreenSnapshot: Bool {
        get { self[LGOffscreenSnapshotKey.self] }
        set { self[LGOffscreenSnapshotKey.self] = newValue }
    }
}

/// Behind-window frosted backdrop (liquid-glass.md §1 Layer 1: `hudWindow` blur)
/// that softens bright white documents behind the panel so dark-surface text
/// keeps rock-solid contrast while retaining translucent depth.
struct LGWindowBlurBackdrop: NSViewRepresentable {
    var cornerRadius: CGFloat = LG.radius2XL

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        v.wantsLayer = true
        v.layer?.cornerRadius = cornerRadius
        v.layer?.cornerCurve = .continuous
        v.layer?.masksToBounds = true
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.layer?.cornerRadius = cornerRadius
    }
}

// MARK: - Optical Grouping (GlassEffectContainer on macOS 26+)

struct LGGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

// MARK: - Floating Liquid Glass Shell (liquid-glass.md §6.2)

struct LiquidGlassShell<Content: View>: View {
    let aurora: LGAuroraPreset
    let cornerRadius: CGFloat
    @ViewBuilder let content: () -> Content

    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgIncreaseContrast) private var increaseContrast
    @Environment(\.lgFeatherPreset) private var featherPreset
    @Environment(\.lgGlassOpacity) private var glassOpacity
    @Environment(\.lgGlassBlur) private var glassBlur
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    init(aurora: LGAuroraPreset = .activeEmerald,
         cornerRadius: CGFloat = LG.radius2XL,
         @ViewBuilder content: @escaping () -> Content) {
        self.aurora = aurora
        self.cornerRadius = cornerRadius
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let curve = GlassFeatherCurve.forIntensity(glassOpacity)
        let featherStops = curve.stops(samples: 12).map { stop in
            Gradient.Stop(color: LG.scrimTop.opacity(stop.opacity), location: stop.location)
        }

        content()
            .background {
                ZStack {
                    // Layer 1: Behind-window frosted blur (Frosted mode) or native clear Liquid Glass (Pure mode)
                    shellBase(shape: shape)

                    // Layer 2a: Continuously adjustable dark feathered gradient (liquid-glass.md §2.4)
                    if reduceTransparency {
                        LinearGradient(
                            colors: [LG.scrimTop.opacity(0.98), LG.scrimBottom.opacity(0.98)],
                            startPoint: .top, endPoint: .bottom)
                            .allowsHitTesting(false)
                    } else {
                        LinearGradient(stops: featherStops, startPoint: .top, endPoint: .bottom)
                            .allowsHitTesting(false)
                    }

                    // Layer 2b: Low-frequency micro-aurora glow for chromatic glass refraction
                    microAuroraLayer
                        .allowsHitTesting(false)
                }
                .clipShape(shape)
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    LG.windowTopLitGradient(highContrast: increaseContrast || reduceTransparency),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
            )
            .overlay(
                shape.stroke(Color.black.opacity(0.28), lineWidth: 0.5)
                    .allowsHitTesting(false)
            )
            .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func shellBase(shape: RoundedRectangle) -> some View {
        if reduceTransparency {
            shape.fill(LG.scrimTop.opacity(0.98))
        } else if offscreenSnapshot {
            shape.fill(Color.white.opacity(0.055))
                .overlay(
                    LinearGradient(
                        colors: [Color.white.opacity(0.10), Color.clear, Color.white.opacity(0.04)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
        } else if glassBlur {
            // Spec §1 Layer 1: dark hudWindow blur isolates crisp text on bright windows behind the panel
            LGWindowBlurBackdrop(cornerRadius: cornerRadius)
        } else if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.clear, in: shape)
        } else {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(LG.scrimTop.opacity(0.62)))
        }
    }

    private var microAuroraLayer: some View {
        let (s0, s1, s2) = aurora.stops
        return ZStack {
            RadialGradient(
                colors: [aurora.radialAccent.opacity(0.15), .clear],
                center: .top, startRadius: 10, endRadius: 280)
            RadialGradient(
                colors: [s0.opacity(0.20), .clear],
                center: UnitPoint(x: 0.14, y: 0.12), startRadius: 8, endRadius: 210)
            RadialGradient(
                colors: [s1.opacity(0.16), .clear],
                center: UnitPoint(x: 0.88, y: 0.18), startRadius: 6, endRadius: 200)
            RadialGradient(
                colors: [s2.opacity(0.13), .clear],
                center: UnitPoint(x: 0.78, y: 0.90), startRadius: 10, endRadius: 220)
        }
    }
}

// MARK: - Single-Layer Dark Inset Card (No Glass-on-Glass, components.md §4)

struct LGInsetCard<Content: View>: View {
    var cornerRadius: CGFloat = LG.radiusLG
    var hovered: Bool = false
    var padding: EdgeInsets = EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
    @ViewBuilder let content: () -> Content

    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgIncreaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let strokeColor: Color = increaseContrast ? LG.highContrastStroke
            : (hovered ? Color.white.opacity(0.16) : LG.cardSubtle)

        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(LG.insetCard(reducedTransparency: reduceTransparency))
                    .overlay(hovered ? shape.fill(Color.white.opacity(0.035)) : nil)
            )
            .overlay(
                shape.strokeBorder(strokeColor, lineWidth: increaseContrast ? 1 : 0.5)
                    .allowsHitTesting(false)
            )
    }
}

struct LGHairlineDivider: View {
    var horizontalInset: CGFloat = 10
    @Environment(\.lgIncreaseContrast) private var increaseContrast

    var body: some View {
        Rectangle()
            .fill(increaseContrast ? LG.highContrastStroke.opacity(0.5) : LG.hairlineDivider)
            .frame(height: 0.5)
            .padding(.horizontal, horizontalInset)
    }
}

// MARK: - Glass Text Shadow Helper (liquid-glass.md §2.5)

struct LGTextShadowModifier: ViewModifier {
    @Environment(\.lgReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.shadow(color: reduceTransparency ? .clear : Color.black.opacity(0.32),
                       radius: 2, x: 0, y: 0.5)
    }
}

extension View {
    func lgGlassTextShadow() -> some View { modifier(LGTextShadowModifier()) }
}

// MARK: - Interactive Glass Controls (components.md §1–§3)

private struct LGPressButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { newValue in
                isPressed = newValue
            }
    }
}

struct LGCircularGlassIconButton: View {
    let symbol: String
    var badgeColor: Color? = nil
    var tintColor: Color? = nil
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false
    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgReduceMotion) private var reduceMotion
    @Environment(\.lgIncreaseContrast) private var increaseContrast
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    var body: some View {
        let tintAlpha = isPressed ? 0.18 : (isHovered ? 0.12 : 0.06)
        let scale: CGFloat = reduceMotion ? 1.0 : (isPressed ? 0.96 : (isHovered ? 1.04 : 1.0))

        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                circularGlassContent(tintAlpha: tintAlpha)
                if let badgeColor {
                    Circle()
                        .fill(badgeColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: badgeColor.opacity(0.65), radius: 3)
                        .offset(x: -1, y: 1)
                }
            }
            .contentShape(Circle())
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : (isPressed ? LG.iconPressAnim : LG.iconHoverAnim),
                       value: isPressed ? 2 : (isHovered ? 1 : 0))
        }
        .buttonStyle(LGPressButtonStyle(isPressed: $isPressed))
        .onHover { hovering in
            isHovered = hovering
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help(helpText)
    }

    @ViewBuilder
    private func circularGlassContent(tintAlpha: Double) -> some View {
        let shape = Circle()
        let icon = Image(systemName: symbol)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(tintColor ?? Color.white.opacity(isHovered ? 1.0 : 0.90))
            .frame(width: LG.controlSM, height: LG.controlSM)

        if reduceTransparency {
            icon
                .background(shape.fill(Color.black.opacity(0.45)))
                .background(shape.fill(Color.white.opacity(tintAlpha + 0.04)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5))
        } else if offscreenSnapshot {
            icon
                .background(shape.fill(Color.white.opacity(tintAlpha + 0.04)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            // Apply .glassEffect directly on the foreground view (NOT inside .background)
            // so GlassEffectContainer composites the icon strictly ABOVE the glass lens.
            icon
                .glassEffect(.clear.tint(Color.black.opacity(isPressed ? 0.36 : (isHovered ? 0.24 : 0.16))).interactive(true),
                             in: shape)
                .overlay(shape.strokeBorder(increaseContrast ? LG.highContrastStroke : Color.white.opacity(0.18), lineWidth: 0.5))
        } else {
            icon
                .background(shape.fill(.ultraThinMaterial))
                .background(shape.fill(Color.black.opacity(0.24)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5))
        }
    }
}

struct LGPrimaryGlassButton: View {
    let title: String
    var symbol: String? = nil
    var enabled: Bool = true
    var indicatorColor: Color? = nil
    var height: CGFloat = LG.controlMD
    var cornerRadius: CGFloat = LG.radiusSM
    let action: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false
    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgReduceMotion) private var reduceMotion
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    var body: some View {
        let tintAlpha = !enabled ? 0.38 : (isPressed ? 0.80 : (isHovered ? 0.98 : 0.92))
        let scale: CGFloat = (!enabled || reduceMotion) ? 1.0 : (isPressed ? 0.985 : (isHovered ? 1.01 : 1.0))
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        Button(action: { if enabled { action() } }) {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 5) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundColor(enabled ? LG.onPrimaryButton : LG.onPrimaryButtonDisabled)
                .padding(.horizontal, 14)
                .frame(height: height)
                .background(primarySurface(shape: shape, tintAlpha: tintAlpha))
                .shadow(color: enabled ? Color.white.opacity(isHovered ? 0.24 : 0.14) : .clear,
                        radius: 12, x: 0, y: 3)

                if enabled, let indicatorColor {
                    Circle()
                        .fill(indicatorColor)
                        .frame(width: 6, height: 6)
                        .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 0.75))
                        .shadow(color: indicatorColor.opacity(0.75), radius: 3)
                        .offset(x: -5, y: 5)
                }
            }
            .contentShape(shape)
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : (isPressed ? LG.pressAnim : LG.hoverAnim),
                       value: isPressed ? 2 : (isHovered ? 1 : 0))
        }
        .buttonStyle(LGPressButtonStyle(isPressed: $isPressed))
        .disabled(!enabled)
        .onHover { hovering in
            isHovered = hovering && enabled
            if hovering && enabled { NSCursor.pointingHand.push() } else if !hovering { NSCursor.pop() }
        }
    }

    @ViewBuilder
    private func primarySurface(shape: RoundedRectangle, tintAlpha: Double) -> some View {
        if reduceTransparency {
            shape.fill(Color.white.opacity(enabled ? 0.96 : 0.40))
        } else if offscreenSnapshot {
            shape.fill(Color.white.opacity(tintAlpha))
                .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.clear.tint(Color.white.opacity(tintAlpha)).interactive(enabled), in: shape)
        } else {
            shape.fill(Color.white.opacity(tintAlpha))
                .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5))
        }
    }
}

struct LGSecondaryGlassPill: View {
    let title: String
    var symbol: String? = nil
    var height: CGFloat = 22
    let action: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false
    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgReduceMotion) private var reduceMotion
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    var body: some View {
        let tintAlpha = isPressed ? 0.18 : (isHovered ? 0.12 : 0.06)
        let shape = Capsule(style: .continuous)
        let scale: CGFloat = reduceMotion ? 1.0 : (isPressed ? 0.97 : (isHovered ? 1.02 : 1.0))

        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(Color.white.opacity(isHovered ? 0.98 : 0.84))
            .padding(.horizontal, 9)
            .frame(height: height)
            .background(pillSurface(shape: shape, tintAlpha: tintAlpha))
            .contentShape(shape)
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : LG.hoverAnim, value: isHovered)
        }
        .buttonStyle(LGPressButtonStyle(isPressed: $isPressed))
        .onHover { hovering in
            isHovered = hovering
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    @ViewBuilder
    private func pillSurface(shape: Capsule, tintAlpha: Double) -> some View {
        if reduceTransparency {
            shape.fill(Color.black.opacity(0.45))
                .overlay(shape.fill(Color.white.opacity(tintAlpha + 0.06)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5))
        } else if offscreenSnapshot {
            shape.fill(Color.white.opacity(tintAlpha + 0.04))
                .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            shape.fill(Color.black.opacity(isPressed ? 0.42 : (isHovered ? 0.34 : 0.26)))
                .glassEffect(.clear.interactive(true), in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
        } else {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Color.black.opacity(0.24)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.20), lineWidth: 0.5))
        }
    }
}

struct LGMicroBadge: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = LG.emeraldGlassTint
    var solidFallback: Color = LG.emeraldSolidFallback
    var textColor: Color = LG.inkPrimary

    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundColor(textColor)
        .padding(.horizontal, 8)
        .frame(height: LG.controlXS)
        .background(badgeSurface(shape: shape))
    }

    @ViewBuilder
    private func badgeSurface(shape: Capsule) -> some View {
        if reduceTransparency {
            shape.fill(solidFallback)
        } else if offscreenSnapshot {
            shape.fill(Color.black.opacity(0.32))
                .overlay(shape.fill(tint))
                .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            shape.fill(Color.black.opacity(0.34))
                .overlay(shape.fill(tint))
                .glassEffect(.clear, in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
        } else {
            shape.fill(Color.black.opacity(0.32))
                .overlay(shape.fill(tint))
                .overlay(shape.strokeBorder(Color.white.opacity(0.20), lineWidth: 0.5))
        }
    }
}

struct LGStatusPill: View {
    let dotColor: Color
    let text: String
    var height: CGFloat = LG.controlSM

    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgIncreaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LG.radiusSM, style: .continuous)
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
                .shadow(color: dotColor.opacity(0.65), radius: 3)
            Text(text)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundColor(LG.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 10)
        .frame(height: height)
        .background(shape.fill(LG.statusPill(reducedTransparency: reduceTransparency)))
        .overlay(
            shape.strokeBorder(increaseContrast ? LG.highContrastStroke : LG.cardSubtle,
                               lineWidth: 0.5)
        )
    }
}

struct LGSegmentPills: View {
    let labels: [String]
    let selectedIndex: Int
    var compact: Bool = false
    let onSelect: (Int) -> Void

    @Environment(\.lgReduceTransparency) private var reduceTransparency
    @Environment(\.lgReduceMotion) private var reduceMotion
    @Environment(\.lgOffscreenSnapshot) private var offscreenSnapshot

    var body: some View {
        let outerR: CGFloat = compact ? LG.radiusSM : LG.radiusMD
        let innerR: CGFloat = max(6, outerR - 2)
        let trackShape = RoundedRectangle(cornerRadius: outerR, style: .continuous)
        let thumbShape = RoundedRectangle(cornerRadius: innerR, style: .continuous)

        LGGlassGroup(spacing: 2) {
            HStack(spacing: 2) {
                ForEach(Array(labels.enumerated()), id: \.offset) { idx, label in
                    let isOn = idx == selectedIndex
                    Button(action: { onSelect(idx) }) {
                        segmentCell(label: label, shape: thumbShape, selected: isOn)
                    }
                    .buttonStyle(.plain)
                    .onHover { h in if h { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
                }
            }
            .padding(2)
            .background(trackShape.fill(LG.segmentTrack(reducedTransparency: reduceTransparency)))
            .overlay(trackShape.strokeBorder(LG.cardSubtle, lineWidth: 0.5))
            .animation(reduceMotion ? nil : LG.hoverAnim, value: selectedIndex)
        }
    }

    @ViewBuilder
    private func segmentCell(label: String, shape: RoundedRectangle, selected: Bool) -> some View {
        let txt = Text(label)
            .font(.system(size: compact ? 10 : 11, weight: .semibold))
            .foregroundColor(selected ? LG.inkPrimary : LG.inkSecondary)
            .padding(.horizontal, compact ? 8 : 10)
            .frame(height: compact ? 18 : 22)

        if !selected {
            txt
        } else if reduceTransparency {
            txt.background(shape.fill(Color.white.opacity(0.26)))
        } else if offscreenSnapshot {
            txt
                .background(shape.fill(Color.white.opacity(0.20)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.26), lineWidth: 0.5))
        } else if #available(macOS 26.0, *) {
            // Apply .glassEffect directly on the foreground label (NOT inside .background)
            // so GlassEffectContainer keeps the selected label razor-sharp above the lens.
            txt
                .glassEffect(.clear.tint(Color.white.opacity(0.14)).interactive(true), in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
        } else {
            txt
                .background(shape.fill(Color.white.opacity(0.20)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5))
        }
    }
}

/// Tactile Liquid Glass horizontal slider for continuous glass depth tuning.
struct LGGlassSlider: View {
    let value: Double
    let onChange: (Double) -> Void

    @State private var isDragging = false
    @Environment(\.lgReduceTransparency) private var reduceTransparency

    var body: some View {
        let clamped = min(1.0, max(0.0, value))
        GeometryReader { geo in
            let trackH: CGFloat = 5
            let knobSize: CGFloat = isDragging ? 15 : 13
            let usableW = max(1, geo.size.width - knobSize)
            let knobX = usableW * CGFloat(clamped)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.14))
                    .frame(height: trackH)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [LG.cyan, LG.emerald],
                            startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(width: max(trackH, knobX + knobSize / 2), height: trackH)

                Circle()
                    .fill(Color.white.opacity(reduceTransparency ? 1.0 : 0.96))
                    .frame(width: knobSize, height: knobSize)
                    .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 1)
                    .offset(x: knobX)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        let frac = Double((drag.location.x - knobSize / 2) / usableW)
                        onChange(min(1.0, max(0.0, frac)))
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .onHover { h in
                if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .frame(height: 18)
    }
}

// MARK: - Transparent Floating Window for Native Liquid Glass (liquid-glass.md §6.1)

final class FloatingGlassWindow: NSWindow {
    var onDismiss: (() -> Void)?
    private var globalClickMonitor: Any?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    func position(below anchor: NSView, size: NSSize) {
        guard let anchorWin = anchor.window else {
            setContentSize(size)
            center()
            return
        }
        let anchorOnScreen = anchorWin.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = anchorWin.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = anchorOnScreen.midX - size.width / 2
        x = max(visible.minX + 8, min(visible.maxX - size.width - 8, x))
        var y = anchorOnScreen.minY - size.height - 6
        if y < visible.minY + 8 { y = visible.minY + 8 }
        setFrame(NSRect(x: round(x), y: round(y), width: size.width, height: size.height), display: true)
    }

    func installOutsideClickDismiss() {
        removeOutsideClickDismiss()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            guard let self, self.isVisible else { return }
            let loc = NSEvent.mouseLocation
            if !self.frame.contains(loc) {
                self.onDismiss?()
            }
        }
    }

    func removeOutsideClickDismiss() {
        if let m = globalClickMonitor {
            NSEvent.removeMonitor(m)
            globalClickMonitor = nil
        }
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { onDismiss?() }
    }

    deinit { removeOutsideClickDismiss() }
}

// MARK: - Offscreen 2x Snapshot Renderer for SwiftUI Liquid Glass Views

func renderSwiftUISnapshot<V: View>(_ rootView: V, width: CGFloat, dark: Bool) -> Data? {
    let backdrop = ZStack {
        // Simulated desktop refraction backdrop for offscreen headless renders
        LinearGradient(
            colors: dark
                ? [Color(red: 0.05, green: 0.08, blue: 0.10),
                   Color(red: 0.03, green: 0.05, blue: 0.07)]
                : [Color(red: 0.10, green: 0.16, blue: 0.20),
                   Color(red: 0.06, green: 0.11, blue: 0.14)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        RadialGradient(
            colors: [Color(red: 0.12, green: 0.42, blue: 0.40).opacity(dark ? 0.30 : 0.42), .clear],
            center: UnitPoint(x: 0.22, y: 0.18), startRadius: 10, endRadius: 280)
        RadialGradient(
            colors: [Color(red: 0.14, green: 0.28, blue: 0.56).opacity(dark ? 0.24 : 0.34), .clear],
            center: UnitPoint(x: 0.85, y: 0.82), startRadius: 10, endRadius: 260)
        rootView
            .padding(10)
    }
    .frame(width: width + 20)
    .environment(\.colorScheme, .dark)
    .environment(\.lgReduceTransparency, false)
    .environment(\.lgReduceMotion, true)
    .environment(\.lgIncreaseContrast, false)
    .environment(\.lgOffscreenSnapshot, true)

    let hosting = NSHostingView(rootView: backdrop)
    hosting.translatesAutoresizingMaskIntoConstraints = false
    let fitting = hosting.fittingSize
    let size = NSSize(width: width + 20, height: max(120, ceil(fitting.height)))
    hosting.frame = NSRect(origin: .zero, size: size)

    let host = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless], backing: .buffered, defer: false)
    host.isReleasedWhenClosed = false
    host.appearance = NSAppearance(named: .darkAqua)
    host.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    hosting.display()

    let scale: CGFloat = 2
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(ceil(size.width * scale)),
        pixelsHigh: Int(ceil(size.height * scale)),
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    rep.size = size
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return rep.representation(using: .png, properties: [:])
}
