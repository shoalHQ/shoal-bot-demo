import SwiftUI

// MARK: - Flat Architectural Shoal Bot Emblems (zero gradients, zero glow)

struct BotMascotView: View {
    let mascot: BotMascotStyle
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            switch mascot {
            case .whiteOrb:
                pearlEmblem
            case .blueBean:
                currentEmblem
            case .pinkDrop:
                coralEmblem
            case .emeraldOrb:
                seafoamEmblem
            case .amberBean:
                nautilusEmblem
            case .violetDrop:
                abyssEmblem
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var rimWidth: CGFloat { max(0.5, size * 0.015) }
    private var discSize: CGFloat { size * 0.90 }

    private func flatDisc(fill: Color) -> some View {
        Circle()
            .fill(fill)
            .frame(width: discSize, height: discSize)
            .overlay(
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: rimWidth)
            )
    }

    // 1. Pearl (Shoal Bot): Pure white flat circle + crisp obsidian twin-fin shoal wave
    private var pearlEmblem: some View {
        ZStack {
            flatDisc(fill: .white)

            ShoalTwinFinShape()
                .stroke(
                    Color(red: 0.039, green: 0.039, blue: 0.043),
                    style: StrokeStyle(lineWidth: max(1.6, size * 0.072), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size * 0.46, height: size * 0.38)
                .offset(y: size * 0.01)
        }
    }

    // 2. Current: Flat cobalt blue circle + crisp white double wave
    private var currentEmblem: some View {
        ZStack {
            flatDisc(fill: Color(red: 0.039, green: 0.518, blue: 1.0))

            OceanCurrentWaveShape()
                .stroke(
                    .white,
                    style: StrokeStyle(lineWidth: max(1.5, size * 0.068), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size * 0.46, height: size * 0.34)
        }
    }

    // 3. Coral: Flat rose-crimson circle + crisp white geometric 3-petal coral mark
    private var coralEmblem: some View {
        ZStack {
            flatDisc(fill: Color(red: 0.882, green: 0.114, blue: 0.282))

            ZStack {
                Ellipse()
                    .fill(Color.white)
                    .frame(width: size * 0.16, height: size * 0.28)
                    .offset(y: -size * 0.06)
                Ellipse()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: size * 0.145, height: size * 0.26)
                    .rotationEffect(.degrees(-42))
                    .offset(x: -size * 0.095, y: size * 0.05)
                Ellipse()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: size * 0.145, height: size * 0.26)
                    .rotationEffect(.degrees(42))
                    .offset(x: size * 0.095, y: size * 0.05)
            }
        }
    }

    // 4. Seafoam: Flat emerald circle + crisp white swept fin arcs
    private var seafoamEmblem: some View {
        ZStack {
            flatDisc(fill: Color(red: 0.063, green: 0.725, blue: 0.506))

            SwirlFinShape()
                .stroke(
                    .white,
                    style: StrokeStyle(lineWidth: max(1.5, size * 0.068), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size * 0.48, height: size * 0.42)
        }
    }

    // 5. Nautilus: Flat amber circle + crisp white minimalist nautilus spiral
    private var nautilusEmblem: some View {
        ZStack {
            flatDisc(fill: Color(red: 0.851, green: 0.467, blue: 0.024))

            NautilusArcShape()
                .stroke(
                    .white,
                    style: StrokeStyle(lineWidth: max(1.5, size * 0.068), lineCap: .round)
                )
                .frame(width: size * 0.46, height: size * 0.46)
        }
    }

    // 6. Abyss: Flat violet circle + crisp white 4-point starlight + thin orbital ring
    private var abyssEmblem: some View {
        ZStack {
            flatDisc(fill: Color(red: 0.486, green: 0.227, blue: 0.929))

            Ellipse()
                .stroke(Color.white.opacity(0.40), lineWidth: max(0.8, size * 0.032))
                .frame(width: size * 0.60, height: size * 0.22)
                .rotationEffect(.degrees(-24))

            StarlightSigilShape()
                .fill(.white)
                .frame(width: size * 0.34, height: size * 0.34)
        }
    }
}

// MARK: - Bespoke Vector Emblem Paths

private struct ShoalTwinFinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.06, y: h * 0.44))
        path.addCurve(
            to: CGPoint(x: w * 0.94, y: h * 0.26),
            control1: CGPoint(x: w * 0.34, y: h * 0.02),
            control2: CGPoint(x: w * 0.66, y: h * 0.62)
        )
        path.move(to: CGPoint(x: w * 0.18, y: h * 0.78))
        path.addCurve(
            to: CGPoint(x: w * 0.88, y: h * 0.62),
            control1: CGPoint(x: w * 0.42, y: h * 0.42),
            control2: CGPoint(x: w * 0.68, y: h * 0.96)
        )
        return path
    }
}

private struct OceanCurrentWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.06, y: h * 0.32))
        path.addCurve(
            to: CGPoint(x: w * 0.94, y: h * 0.32),
            control1: CGPoint(x: w * 0.32, y: -h * 0.06),
            control2: CGPoint(x: w * 0.68, y: h * 0.70)
        )
        path.move(to: CGPoint(x: w * 0.06, y: h * 0.74))
        path.addCurve(
            to: CGPoint(x: w * 0.94, y: h * 0.74),
            control1: CGPoint(x: w * 0.32, y: h * 0.36),
            control2: CGPoint(x: w * 0.68, y: h * 1.12)
        )
        return path
    }
}

private struct SwirlFinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.16, y: h * 0.24))
        path.addQuadCurve(to: CGPoint(x: w * 0.84, y: h * 0.50), control: CGPoint(x: w * 0.52, y: h * 0.04))
        path.move(to: CGPoint(x: w * 0.84, y: h * 0.76))
        path.addQuadCurve(to: CGPoint(x: w * 0.16, y: h * 0.50), control: CGPoint(x: w * 0.48, y: h * 0.96))
        return path
    }
}

private struct NautilusArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.46
        var path = Path()
        path.addArc(center: c, radius: r, startAngle: .degrees(20), endAngle: .degrees(255), clockwise: false)
        path.addArc(
            center: CGPoint(x: c.x + r * 0.12, y: c.y + r * 0.12),
            radius: r * 0.58,
            startAngle: .degrees(255),
            endAngle: .degrees(80),
            clockwise: false
        )
        path.addArc(
            center: CGPoint(x: c.x + r * 0.04, y: c.y - r * 0.02),
            radius: r * 0.24,
            startAngle: .degrees(80),
            endAngle: .degrees(270),
            clockwise: false
        )
        return path
    }
}

private struct StarlightSigilShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let rx = rect.width * 0.5
        let ry = rect.height * 0.5
        let pinch: CGFloat = 0.20
        var path = Path()
        path.move(to: CGPoint(x: cx, y: cy - ry))
        path.addQuadCurve(to: CGPoint(x: cx + rx, y: cy), control: CGPoint(x: cx + rx * pinch, y: cy - ry * pinch))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + ry), control: CGPoint(x: cx + rx * pinch, y: cy + ry * pinch))
        path.addQuadCurve(to: CGPoint(x: cx - rx, y: cy), control: CGPoint(x: cx - rx * pinch, y: cy + ry * pinch))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - ry), control: CGPoint(x: cx - rx * pinch, y: cy - ry * pinch))
        path.closeSubpath()
        return path
    }
}

// MARK: - Minimalist Custom Chrome Icons

/// Asymmetric menu icon — thin 1.55pt strokes, shorter bottom bar
struct TwoLineMenuIcon: View {
    var color: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            Capsule()
                .fill(color)
                .frame(width: 16, height: 1.55)
            Capsule()
                .fill(color)
                .frame(width: 11, height: 1.55)
        }
        .frame(width: 16)
    }
}

/// Sleek 5-bar sonar wave icon for the solid white circular composer button
struct VoiceEqualizerIcon: View {
    var color: Color = .black
    var barWidth: CGFloat = 1.85
    var spacing: CGFloat = 2.4
    var heights: [CGFloat] = [5, 11, 16, 11, 5]

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                Capsule()
                    .fill(color)
                    .frame(width: barWidth, height: h)
            }
        }
    }
}

/// Open-arc ring with inner wave crescent + thin '+' badge (never clipped)
struct CreateBotGlyph: View {
    var color: Color = .white

    var body: some View {
        ZStack {
            OpenCircleArc(radius: 8.0)
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(width: 22, height: 22)

            MiniWaveCrescent()
                .stroke(color, style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round))
                .frame(width: 9.5, height: 6)
                .offset(x: -0.2, y: -0.2)

            PlusShape()
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(width: 6.6, height: 6.6)
                .offset(x: 6.2, y: 6.2)
        }
        .frame(width: 22, height: 22)
    }
}

private struct MiniWaveCrescent: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h * 0.62))
        path.addCurve(
            to: CGPoint(x: w, y: h * 0.38),
            control1: CGPoint(x: w * 0.32, y: -h * 0.15),
            control2: CGPoint(x: w * 0.68, y: h * 1.15)
        )
        return path
    }
}

private struct OpenCircleArc: Shape {
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(98),
            endAngle: .degrees(352),
            clockwise: false
        )
        return path
    }
}

private struct PlusShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
