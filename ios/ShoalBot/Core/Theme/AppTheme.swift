import SwiftUI

enum AppTheme {
    // MARK: - Core pure-black palette (matched to reference frames)
    static let background = Color.black                                             // #000000
    static let drawerBackground = Color(red: 0.039, green: 0.039, blue: 0.043)      // #0A0A0B
    static let sheetBackground = Color(red: 0.039, green: 0.039, blue: 0.047)       // #0A0A0C
    static let surface = Color(red: 0.086, green: 0.086, blue: 0.094)               // #161618
    static let cardSurface = Color(red: 0.086, green: 0.086, blue: 0.094)           // #161618
    static let assistantBubble = Color(red: 0.086, green: 0.086, blue: 0.090)       // #161617
    static let userBubble = Color(red: 0.271, green: 0.271, blue: 0.278)            // #454547
    static let tableSurface = Color(red: 0.067, green: 0.067, blue: 0.075)          // #111113
    static let rowSurface = Color(red: 0.067, green: 0.067, blue: 0.075)            // #111113
    static let surfaceElevated = Color(red: 0.118, green: 0.118, blue: 0.125)       // #1E1E20
    static let surfaceHighlight = Color(red: 0.165, green: 0.165, blue: 0.173)      // #2A2A2C

    // MARK: - Glass Chrome
    static let glassFill = Color(red: 0.110, green: 0.110, blue: 0.118).opacity(0.86)      // #1C1C1E @ 86%
    static let glassFillSolid = Color(red: 0.118, green: 0.118, blue: 0.125)               // #1E1E20
    static let glassPopoverFill = Color(red: 0.110, green: 0.110, blue: 0.118).opacity(0.95)
    static let glassControlFill = Color(red: 0.173, green: 0.173, blue: 0.180)             // #2C2C2E
    static let glassBorder = Color.white.opacity(0.16)
    static let border = Color.white.opacity(0.08)
    static let borderStrong = Color.white.opacity(0.16)

    static let glassStrokeGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.24),
            Color.white.opacity(0.06)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: - Accents & Semantic
    static let accent = Color(red: 0.039, green: 0.486, blue: 1.0)                  // #0A7CFF
    static let accentSoft = Color(red: 0.039, green: 0.486, blue: 1.0).opacity(0.16)
    static let pinkMascot = Color(red: 0.961, green: 0.157, blue: 0.455)            // #F52874
    static let emeraldMascot = Color(red: 0.188, green: 0.820, blue: 0.541)         // #30D18A
    static let amberMascot = Color(red: 1.0, green: 0.624, blue: 0.039)             // #FF9F0A
    static let violetMascot = Color(red: 0.686, green: 0.322, blue: 0.871)          // #AF52DE
    static let iosGreen = Color(red: 0.204, green: 0.780, blue: 0.349)              // #34C759
    static let hangupRed = Color(red: 1.0, green: 0.271, blue: 0.227)               // #FF453A
    static let inlineCodeOrange = Color(red: 0.965, green: 0.451, blue: 0.231)      // #F6733B
    static let userAvatarBackground = Color(red: 0.043, green: 0.165, blue: 0.290)  // #0B2A4A
    static let userAvatarText = Color(red: 0.353, green: 0.663, blue: 1.0)          // #5AA9FF

    // MARK: - Bioluminescent Shoal Icon Theme
    static let shoalCyan = Color(red: 0.302, green: 0.910, blue: 1.0)               // #4DE8FF
    static let shoalIce = Color(red: 0.780, green: 0.918, blue: 1.0)                // #C7EAFF
    static let shoalIconTint = Color(red: 0.800, green: 0.910, blue: 0.985)         // Luminous ice-white
    static let shoalDeepBlue = Color(red: 0.031, green: 0.165, blue: 0.353)         // #082A5A
    static let shoalCoralDeep = Color(red: 0.420, green: 0.043, blue: 0.208)        // #6B0B35
    static let shoalKelpDeep = Color(red: 0.024, green: 0.306, blue: 0.231)         // #064E3B
    static let shoalAmberDeep = Color(red: 0.431, green: 0.204, blue: 0.0)          // #6E3400
    static let shoalVioletDeep = Color(red: 0.231, green: 0.027, blue: 0.392)       // #3B0764

    // MARK: - Text
    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.557, green: 0.557, blue: 0.576)         // #8E8E93
    static let textMuted = Color(red: 0.431, green: 0.431, blue: 0.451)             // #6E6E73
    static let success = Color(red: 0.204, green: 0.780, blue: 0.349)               // #34C759
    static let error = Color(red: 1.0, green: 0.271, blue: 0.227)                   // #FF453A

    // MARK: - Layout
    static let cornerRadius: CGFloat = 18
    static let bubbleCornerRadius: CGFloat = 24
    static let screenPadding: CGFloat = 14

    // MARK: - Typography (Standard Apple SF Pro; monospace strictly for inline code)
    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.system(size: size, weight: weight, design: .default)
    }

    static func code(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        Font.system(size: size, weight: weight, design: .monospaced)
    }

    static let heroFont = Font.system(size: 22, weight: .bold, design: .default)
    static let titleFont = Font.system(size: 20, weight: .bold, design: .default)
    static let headlineFont = Font.system(size: 16, weight: .semibold, design: .default)
    static let bodyFont = Font.system(size: 16, weight: .regular, design: .default)
    static let calloutFont = Font.system(size: 14.5, weight: .regular, design: .default)
    static let captionFont = Font.system(size: 13, weight: .regular, design: .default)
    static let microFont = Font.system(size: 11.5, weight: .semibold, design: .default)
}

// MARK: - Reusable Glass Surface Modifiers

struct GlassCircleSurface: ViewModifier {
    var fill: Color = Color(white: 0.12).opacity(0.48)
    var lineWidth: CGFloat = 0.5
    var interactive: Bool = false
    var tint: Color? = nil
    var useNativeGlass: Bool = true

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), useNativeGlass {
            let base = tint != nil ? Glass.regular.tint(tint!) : Glass.regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: Circle())
        } else {
            content
                .background(
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(Circle().fill(fill))
                )
                .overlay(
                    Circle()
                        .stroke(AppTheme.glassStrokeGradient, lineWidth: lineWidth)
                        .allowsHitTesting(false)
                )
        }
    }
}

struct GlassCapsuleSurface: ViewModifier {
    var fill: Color = Color(white: 0.12).opacity(0.48)
    var lineWidth: CGFloat = 0.5
    var interactive: Bool = false
    var tint: Color? = nil
    var useNativeGlass: Bool = true

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), useNativeGlass {
            let base = tint != nil ? Glass.regular.tint(tint!) : Glass.regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: Capsule())
        } else {
            content
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().fill(fill))
                )
                .overlay(
                    Capsule()
                        .stroke(AppTheme.glassStrokeGradient, lineWidth: lineWidth)
                        .allowsHitTesting(false)
                )
        }
    }
}

struct GlassCardSurface: ViewModifier {
    var cornerRadius: CGFloat = 24
    var fill: Color = Color(white: 0.12).opacity(0.48)
    var lineWidth: CGFloat = 0.5
    var tint: Color? = nil
    var useNativeGlass: Bool = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *), useNativeGlass {
            content
                .glassEffect(tint != nil ? .regular.tint(tint!) : .regular, in: shape)
        } else {
            content
                .background(
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(fill))
                )
                .overlay(
                    shape
                        .stroke(AppTheme.glassStrokeGradient, lineWidth: lineWidth)
                        .allowsHitTesting(false)
                )
        }
    }
}

extension View {
    func sectionLabelStyle() -> some View {
        self
            .font(AppTheme.microFont)
            .tracking(0.6)
            .foregroundStyle(AppTheme.textMuted)
    }

    func glassCircle(
        fill: Color = Color(white: 0.12).opacity(0.48),
        lineWidth: CGFloat = 0.5,
        interactive: Bool = false,
        tint: Color? = nil,
        useNativeGlass: Bool = true
    ) -> some View {
        modifier(
            GlassCircleSurface(
                fill: fill,
                lineWidth: lineWidth,
                interactive: interactive,
                tint: tint,
                useNativeGlass: useNativeGlass
            )
        )
    }

    func glassCapsule(
        fill: Color = Color(white: 0.12).opacity(0.48),
        lineWidth: CGFloat = 0.5,
        interactive: Bool = false,
        tint: Color? = nil,
        useNativeGlass: Bool = true
    ) -> some View {
        modifier(
            GlassCapsuleSurface(
                fill: fill,
                lineWidth: lineWidth,
                interactive: interactive,
                tint: tint,
                useNativeGlass: useNativeGlass
            )
        )
    }

    func glassCard(
        cornerRadius: CGFloat = 24,
        fill: Color = Color(white: 0.12).opacity(0.48),
        lineWidth: CGFloat = 0.5,
        tint: Color? = nil,
        useNativeGlass: Bool = true
    ) -> some View {
        modifier(
            GlassCardSurface(
                cornerRadius: cornerRadius,
                fill: fill,
                lineWidth: lineWidth,
                tint: tint,
                useNativeGlass: useNativeGlass
            )
        )
    }

    func shoalSymbolStyle(
        size: CGFloat,
        weight: Font.Weight = .light,
        tint: Color = Color.white.opacity(0.92)
    ) -> some View {
        self
            .font(.system(size: size, weight: weight))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
    }
}

struct ShoalSymbol: View {
    let name: String
    var size: CGFloat = 16
    var weight: Font.Weight = .light
    var tint: Color = Color.white.opacity(0.92)

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: weight))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
    }
}

// MARK: - Button styles

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SquareIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 44, height: 44)
            .glassCircle(fill: configuration.isPressed ? AppTheme.surfaceHighlight : AppTheme.glassFill)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
