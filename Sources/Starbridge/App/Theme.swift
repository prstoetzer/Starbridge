// Theme.swift — colours, fonts and the small reusable pieces of the bridge
// console look: notched panels, segmented meters, readouts and buttons.

import SwiftUI

enum Theme {
    static func rgb(_ hex: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255,
              opacity: alpha)
    }

    static let background = rgb(0x05080D)
    static let space = rgb(0x03050A)
    static let panel = rgb(0x0B121D)
    static let panelHi = rgb(0x111B2A)
    static let border = rgb(0x1F2E42)
    static let grid = rgb(0x5CE1FF, 0.05)

    static let accent = rgb(0x5CE1FF)
    static let amber = rgb(0xFFB547)
    static let good = rgb(0x5CFFA1)
    static let warn = rgb(0xFFC857)
    static let danger = rgb(0xFF4D5E)
    static let violet = rgb(0xC48BFF)

    static let text = rgb(0xD7E3F4)
    static let dim = rgb(0x8090A6)
    static let faint = rgb(0x4A586B)

    static let rockLight = rgb(0x5A5248)
    static let rockDark = rgb(0x221F1B)
    static let rockEdge = rgb(0x8A7F70, 0.6)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func fractionColor(_ f: Double) -> Color {
        if f > 0.6 { return good }
        if f > 0.3 { return warn }
        return danger
    }

    static func teamColor(_ t: Team) -> Color {
        switch t {
        case .allied: return accent
        case .hostile: return rgb(0xFF6A5C)
        case .neutral: return dim
        }
    }

    static func factionColor(_ f: Faction) -> Color {
        switch f {
        case .compact: return accent
        case .kharsk: return rgb(0xFF8A5C)
        case .veyl: return violet
        case .corsair: return rgb(0xF2CC6A)
        case .civilian: return rgb(0xC7D2DC)
        case .drone: return rgb(0xAAB4BE)
        }
    }

    static func nebulaColor(_ hue: Int) -> Color {
        switch hue {
        case 1: return rgb(0x9B5CFF)
        case 2: return rgb(0xFF9F43)
        default: return rgb(0x2EC4B6)
        }
    }

    static func beamColor(_ v: WeaponVisual) -> Color {
        switch v {
        case .compactBeam: return rgb(0x7FE8FF)
        case .heavyBeam: return rgb(0x9AD8FF)
        case .stationBeam: return rgb(0x8CF2D8)
        case .ionLance: return rgb(0xE070FF)
        case .needleBeam: return rgb(0xC9A0FF)
        case .corsairBeam: return rgb(0xD4FF6B)
        case .droneZap: return rgb(0xFFE08A)
        default: return rgb(0xFFFFFF)
        }
    }

    static func beamWidth(_ v: WeaponVisual) -> Double {
        switch v {
        case .heavyBeam, .stationBeam: return 2.6
        case .ionLance: return 3.6
        case .needleBeam, .droneZap: return 1.2
        default: return 2.0
        }
    }

    static func projectileColor(_ v: WeaponVisual) -> Color {
        switch v {
        case .novaTorpedo: return rgb(0x8FE3FF)
        case .siegeTorpedo: return rgb(0xFF6A2A)
        case .kharskPulse: return rgb(0xFF5A2A)
        case .kharskTurret: return rgb(0xFF8A3A)
        case .scatterMissile: return rgb(0xFFC14E)
        default: return rgb(0xFFFFFF)
        }
    }

    static func explosionColor(_ tint: Int) -> Color {
        switch tint {
        case 1: return rgb(0xFF6A2A)
        case 2: return rgb(0xC77DFF)
        case 3: return rgb(0xFFC14E)
        case 4: return rgb(0x7FFFD4)
        default: return rgb(0xFF9A3C)
        }
    }

    static func severityColor(_ s: LogSeverity) -> Color {
        switch s {
        case .info: return text
        case .good: return good
        case .warning: return warn
        case .critical: return danger
        case .transmission: return rgb(0x9CC8FF)
        }
    }
}

// MARK: - Panel chrome

/// A rectangle with two clipped corners: the bridge console's signature shape.
struct NotchedRect: Shape {
    var notch: CGFloat = 8

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + notch, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - notch))
        p.addLine(to: CGPoint(x: r.maxX - notch, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + notch))
        p.closeSubpath()
        return p
    }
}

struct Panel<Content: View>: View {
    let title: String
    let code: String
    var accent: Color = Theme.accent
    var fillHeight: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Rectangle().fill(accent).frame(width: 3, height: 11)
                Text(title)
                    .font(Theme.mono(10.5, .bold))
                    .tracking(1.6)
                    .foregroundColor(Theme.text)
                Spacer(minLength: 4)
                Text(code)
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.faint)
            }
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? CGFloat.infinity : nil, alignment: .topLeading)
        .background(
            ZStack {
                NotchedRect().fill(Theme.panel)
                NotchedRect().stroke(Theme.border, lineWidth: 1)
            }
        )
    }
}

/// A horizontal meter made of lit segments.
struct SegmentBar: View {
    var fraction: Double
    var color: Color
    var segments: Int = 20
    var height: CGFloat = 7

    var body: some View {
        Canvas { ctx, size in
            let n = max(1, segments)
            let gap: CGFloat = 1.5
            let w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
            let f = min(1, max(0, fraction))
            let lit = f <= 0 ? 0 : Int((f * Double(n)).rounded(.up))
            for i in 0..<n {
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: 0, width: max(1, w), height: size.height)
                ctx.fill(Path(rect), with: .color(i < lit ? color : Theme.faint.opacity(0.28)))
            }
        }
        .frame(height: height)
    }
}

struct Readout: View {
    let label: String
    let value: String
    var color: Color = Theme.text
    var labelWidth: CGFloat = 40

    init(_ label: String, _ value: String, color: Color = Theme.text, labelWidth: CGFloat = 40) {
        self.label = label
        self.value = value
        self.color = color
        self.labelWidth = labelWidth
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
                .font(Theme.mono(9, .semibold))
                .foregroundColor(Theme.dim)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .font(Theme.mono(11, .medium))
                .foregroundColor(color)
                .lineLimit(1)
        }
    }
}

struct ConsoleButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var active: Bool = false
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(compact ? 9 : 10, .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundColor(active ? Theme.background : color)
            .padding(.horizontal, compact ? 4 : 7)
            .padding(.vertical, compact ? 3 : 5)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 2)
                    .fill(active ? color : color.opacity(configuration.isPressed ? 0.3 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(color.opacity(active ? 0.9 : 0.45), lineWidth: 1)
            )
            .contentShape(Rectangle())
    }
}

/// Big menu buttons used on the title and setup screens.
struct MenuButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(14, .semibold))
            .tracking(2)
            .foregroundColor(prominent ? Theme.background : color)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minWidth: 240)
            .background(
                NotchedRect(notch: 10)
                    .fill(prominent ? color.opacity(configuration.isPressed ? 0.75 : 1) : color.opacity(configuration.isPressed ? 0.25 : 0.07))
            )
            .overlay(NotchedRect(notch: 10).stroke(color.opacity(0.7), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// A small label/value tag used in briefings and the debrief.
struct TagLabel: View {
    let text: String
    var color: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(Theme.mono(9, .bold))
            .tracking(1.2)
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(color.opacity(0.6), lineWidth: 1))
    }
}

func formatClock(_ t: Double) -> String {
    let s = max(0, Int(t))
    let m = s / 60
    let r = s % 60
    return "\(m < 10 ? "0" : "")\(m):\(r < 10 ? "0" : "")\(r)"
}

func percent(_ f: Double) -> String {
    "\(Int((max(0, f) * 100).rounded()))%"
}
