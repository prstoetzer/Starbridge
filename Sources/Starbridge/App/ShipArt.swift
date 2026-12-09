// ShipArt.swift — original vector silhouettes for every hull, in unit
// coordinates (bow at +x 0.5, stern at −0.5, starboard at +y).

import SwiftUI

enum ShipArt {
    struct Palette {
        let fillLight: Color
        let fillDark: Color
        let line: Color
        let detail: Color
        let engine: Color
        let shield: Color
    }

    static func palette(for s: Ship) -> Palette {
        if s.isPlayer {
            return Palette(fillLight: Theme.rgb(0x44678C), fillDark: Theme.rgb(0x18293D), line: Theme.rgb(0xD6F1FF),
                           detail: Theme.rgb(0x8EC6EC, 0.7), engine: Theme.rgb(0x7FE8FF), shield: Theme.rgb(0x66D9FF))
        }
        switch s.cls.faction {
        case .compact:
            return Palette(fillLight: Theme.rgb(0x3A5878), fillDark: Theme.rgb(0x16273A), line: Theme.rgb(0xA9DCFF),
                           detail: Theme.rgb(0x6FA6CF, 0.6), engine: Theme.rgb(0x7FE8FF), shield: Theme.rgb(0x66D9FF))
        case .kharsk:
            return Palette(fillLight: Theme.rgb(0x6E2E22), fillDark: Theme.rgb(0x2A100C), line: Theme.rgb(0xFF8A5C),
                           detail: Theme.rgb(0xC9643F, 0.6), engine: Theme.rgb(0xFF9440), shield: Theme.rgb(0xFF7A50))
        case .veyl:
            return Palette(fillLight: Theme.rgb(0x4A2E78), fillDark: Theme.rgb(0x1D1233), line: Theme.rgb(0xD6A8FF),
                           detail: Theme.rgb(0x9D78D6, 0.6), engine: Theme.rgb(0xC08CFF), shield: Theme.rgb(0xC890FF))
        case .corsair:
            return Palette(fillLight: Theme.rgb(0x5E5430), fillDark: Theme.rgb(0x262110), line: Theme.rgb(0xF2CC6A),
                           detail: Theme.rgb(0xB89A4C, 0.6), engine: Theme.rgb(0xFFD27A), shield: Theme.rgb(0xFFE08A))
        case .civilian:
            return Palette(fillLight: Theme.rgb(0x4A525C), fillDark: Theme.rgb(0x20252B), line: Theme.rgb(0xC7D2DC),
                           detail: Theme.rgb(0x8995A1, 0.6), engine: Theme.rgb(0xD8F0FF), shield: Theme.rgb(0xA8D8FF))
        case .drone:
            return Palette(fillLight: Theme.rgb(0x3C4248), fillDark: Theme.rgb(0x1A1D20), line: Theme.rgb(0xAAB4BE),
                           detail: Theme.rgb(0x6E7882, 0.6), engine: Theme.rgb(0xFFD27A), shield: Theme.rgb(0x9FB5C8))
        }
    }

    static func hull(_ style: HullStyle) -> Path {
        hulls[style] ?? Path()
    }

    static func details(_ style: HullStyle) -> Path {
        detailPaths[style] ?? Path()
    }

    static func engines(_ style: HullStyle) -> [CGPoint] {
        enginePoints[style] ?? []
    }

    // MARK: - Geometry helpers

    typealias Pt = (Double, Double)

    /// Builds a closed outline from the starboard half (bow to stern),
    /// mirroring it for the port side.
    static func mirrored(_ starboard: [Pt]) -> Path {
        var pts = starboard
        let port = starboard.reversed().filter { $0.1 != 0 }.map { ($0.0, -$0.1) }
        pts.append(contentsOf: port)
        return polygon(pts)
    }

    static func polygon(_ pts: [Pt]) -> Path {
        var p = Path()
        for (i, q) in pts.enumerated() {
            let c = CGPoint(x: q.0, y: q.1)
            if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
        }
        p.closeSubpath()
        return p
    }

    static func lines(_ segments: [(Pt, Pt)]) -> Path {
        var p = Path()
        for (a, b) in segments {
            p.move(to: CGPoint(x: a.0, y: a.1))
            p.addLine(to: CGPoint(x: b.0, y: b.1))
        }
        return p
    }

    static func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> CGRect {
        CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))
    }

    static func stationPath() -> Path {
        var p = Path()
        // hexagonal hub
        var hex: [Pt] = []
        for i in 0..<6 {
            let a = Double(i) * .pi / 3
            hex.append((cos(a) * 0.16, sin(a) * 0.16))
        }
        p.addPath(polygon(hex))
        // three arms ending in modules
        for k in 0..<3 {
            let a = Double(k) * 2 * .pi / 3
            let arm = Path(CGRect(x: 0.14, y: -0.028, width: 0.24, height: 0.056))
            let module = Path(CGRect(x: 0.36, y: -0.07, width: 0.13, height: 0.14))
            let t = CGAffineTransform(rotationAngle: a)
            p.addPath(arm, transform: t)
            p.addPath(module, transform: t)
        }
        // three solar wings between the arms
        for k in 0..<3 {
            let a = Double(k) * 2 * .pi / 3 + .pi / 3
            let wing = Path(CGRect(x: 0.17, y: -0.018, width: 0.27, height: 0.036))
            p.addPath(wing, transform: CGAffineTransform(rotationAngle: a))
        }
        return p
    }

    static func freighterPath() -> Path {
        var p = Path()
        p.addPath(polygon([(0.50, 0.0), (0.40, 0.11), (0.27, 0.12), (0.27, -0.12), (0.40, -0.11)]))
        p.addRect(rect(-0.50, -0.035, 0.27, 0.035))
        p.addRect(rect(0.20, -0.16, 0.04, 0.16))
        p.addRect(rect(0.01, -0.16, -0.15, 0.16))
        p.addRect(rect(-0.18, -0.16, -0.34, 0.16))
        p.addRect(rect(-0.50, -0.11, -0.39, 0.11))
        return p
    }

    // MARK: - Hulls

    static let hulls: [HullStyle: Path] = [
        .kite: mirrored([(0.50, 0.0), (0.26, 0.07), (0.04, 0.10), (-0.18, 0.30), (-0.34, 0.32), (-0.28, 0.13), (-0.50, 0.11)]),
        .sentinel: mirrored([(0.50, 0.0), (0.46, 0.09), (0.34, 0.13), (0.24, 0.10), (0.12, 0.07), (-0.06, 0.09),
                             (-0.16, 0.24), (-0.34, 0.36), (-0.42, 0.33), (-0.36, 0.15), (-0.50, 0.13)]),
        .bastion: mirrored([(0.50, 0.0), (0.42, 0.10), (0.24, 0.14), (0.16, 0.25), (0.02, 0.27), (-0.04, 0.17),
                            (-0.16, 0.18), (-0.22, 0.31), (-0.42, 0.33), (-0.47, 0.18), (-0.50, 0.15)]),
        .jackal: mirrored([(0.20, 0.0), (0.50, 0.09), (0.46, 0.17), (0.10, 0.24), (-0.20, 0.38), (-0.28, 0.22),
                           (-0.50, 0.16), (-0.42, 0.0)]),
        .maul: mirrored([(0.47, 0.0), (0.50, 0.12), (0.44, 0.32), (0.34, 0.33), (0.30, 0.13), (0.08, 0.10),
                         (-0.12, 0.20), (-0.36, 0.34), (-0.40, 0.22), (-0.50, 0.14), (-0.46, 0.0)]),
        .tyrant: mirrored([(0.50, 0.0), (0.34, 0.08), (0.30, 0.12), (0.44, 0.26), (0.28, 0.30), (0.10, 0.24),
                           (-0.10, 0.30), (-0.30, 0.40), (-0.42, 0.30), (-0.50, 0.20), (-0.46, 0.08), (-0.50, 0.0)]),
        .shade: mirrored([(0.50, 0.0), (0.18, 0.06), (0.02, 0.20), (-0.22, 0.38), (-0.46, 0.44), (-0.28, 0.26),
                          (-0.24, 0.10), (-0.40, 0.04)]),
        .specter: mirrored([(0.50, 0.0), (0.26, 0.08), (0.10, 0.26), (-0.06, 0.40), (-0.02, 0.22), (-0.14, 0.18),
                            (-0.30, 0.34), (-0.48, 0.42), (-0.36, 0.18), (-0.50, 0.08)]),
        .cutter: polygon([(0.50, 0.02), (0.20, 0.14), (0.04, 0.16), (-0.02, 0.30), (-0.32, 0.30), (-0.36, 0.14),
                          (-0.50, 0.12), (-0.50, -0.10), (-0.30, -0.14), (-0.10, -0.22), (-0.02, -0.12), (0.30, -0.08)]),
        .brigand: polygon([(0.50, 0.0), (0.38, 0.12), (0.20, 0.14), (0.16, 0.30), (-0.06, 0.32), (-0.10, 0.16),
                           (-0.30, 0.18), (-0.36, 0.28), (-0.50, 0.26), (-0.50, -0.20), (-0.30, -0.22), (-0.22, -0.34),
                           (-0.02, -0.34), (0.04, -0.14), (0.24, -0.12), (0.40, -0.08)]),
        .freighter: freighterPath(),
        .outpost: stationPath(),
        .drone: polygon([(0.50, 0.0), (0.05, 0.26), (-0.12, 0.12), (-0.50, 0.16), (-0.38, 0.0), (-0.50, -0.16),
                         (-0.12, -0.12), (0.05, -0.26)])
    ]

    static let detailPaths: [HullStyle: Path] = [
        .kite: lines([((0.40, 0.0), (-0.46, 0.0)), ((0.02, 0.10), (-0.26, 0.28)), ((0.02, -0.10), (-0.26, -0.28)),
                      ((0.12, 0.05), (0.12, -0.05))]),
        .sentinel: lines([((0.44, 0.0), (-0.46, 0.0)), ((0.34, 0.12), (0.34, -0.12)), ((0.24, 0.09), (0.24, -0.09)),
                          ((-0.12, 0.18), (-0.36, 0.33)), ((-0.12, -0.18), (-0.36, -0.33)), ((-0.40, 0.12), (-0.40, -0.12))]),
        .bastion: lines([((0.44, 0.0), (-0.47, 0.0)), ((0.20, 0.14), (0.20, -0.14)), ((0.10, 0.24), (-0.02, 0.24)),
                         ((0.10, -0.24), (-0.02, -0.24)), ((-0.24, 0.28), (-0.40, 0.28)), ((-0.24, -0.28), (-0.40, -0.28)),
                         ((-0.10, 0.17), (-0.10, -0.17))]),
        .jackal: lines([((0.22, 0.03), (0.46, 0.12)), ((0.22, -0.03), (0.46, -0.12)), ((0.10, 0.0), (-0.40, 0.0)),
                        ((-0.04, 0.24), (-0.22, 0.32)), ((-0.04, -0.24), (-0.22, -0.32))]),
        .maul: lines([((0.46, 0.08), (0.40, 0.28)), ((0.46, -0.08), (0.40, -0.28)), ((0.30, 0.0), (-0.44, 0.0)),
                      ((-0.14, 0.18), (-0.34, 0.30)), ((-0.14, -0.18), (-0.34, -0.30)), ((0.08, 0.08), (0.08, -0.08))]),
        .tyrant: lines([((0.44, 0.0), (-0.44, 0.0)), ((0.40, 0.24), (0.14, 0.20)), ((0.40, -0.24), (0.14, -0.20)),
                        ((0.06, 0.22), (0.06, -0.22)), ((-0.12, 0.28), (-0.34, 0.36)), ((-0.12, -0.28), (-0.34, -0.36)),
                        ((-0.30, 0.10), (-0.30, -0.10))]),
        .shade: lines([((0.44, 0.0), (-0.36, 0.0)), ((0.04, 0.16), (-0.36, 0.38)), ((0.04, -0.16), (-0.36, -0.38)),
                       ((-0.22, 0.09), (-0.22, -0.09))]),
        .specter: lines([((0.44, 0.0), (-0.46, 0.0)), ((0.14, 0.18), (-0.04, 0.34)), ((0.14, -0.18), (-0.04, -0.34)),
                         ((-0.18, 0.20), (-0.42, 0.38)), ((-0.18, -0.20), (-0.42, -0.38)), ((0.06, 0.12), (0.06, -0.12))]),
        .cutter: lines([((0.40, 0.02), (-0.46, 0.02)), ((-0.04, 0.24), (-0.30, 0.24)), ((0.10, 0.12), (0.10, -0.08))]),
        .brigand: lines([((0.42, 0.0), (-0.46, 0.0)), ((0.14, 0.24), (-0.04, 0.24)), ((-0.06, -0.28), (-0.22, -0.28)),
                         ((-0.32, 0.22), (-0.32, -0.18)), ((0.20, 0.10), (0.20, -0.10))]),
        .freighter: lines([((0.12, 0.16), (0.12, -0.16)), ((-0.07, 0.16), (-0.07, -0.16)), ((-0.26, 0.16), (-0.26, -0.16))]),
        .outpost: lines([((0.0, 0.0), (0.12, 0.0)), ((0.0, 0.0), (-0.06, 0.104)), ((0.0, 0.0), (-0.06, -0.104))]),
        .drone: lines([((0.30, 0.0), (-0.36, 0.0)), ((0.0, 0.16), (0.0, -0.16))])
    ]

    static let enginePoints: [HullStyle: [CGPoint]] = [
        .kite: [CGPoint(x: -0.50, y: 0.06), CGPoint(x: -0.50, y: -0.06)],
        .sentinel: [CGPoint(x: -0.50, y: 0.08), CGPoint(x: -0.50, y: -0.08), CGPoint(x: -0.39, y: 0.25), CGPoint(x: -0.39, y: -0.25)],
        .bastion: [CGPoint(x: -0.50, y: 0.09), CGPoint(x: -0.50, y: -0.09), CGPoint(x: -0.44, y: 0.27), CGPoint(x: -0.44, y: -0.27)],
        .jackal: [CGPoint(x: -0.47, y: 0.09), CGPoint(x: -0.47, y: -0.09)],
        .maul: [CGPoint(x: -0.48, y: 0.07), CGPoint(x: -0.48, y: -0.07), CGPoint(x: -0.39, y: 0.24), CGPoint(x: -0.39, y: -0.24)],
        .tyrant: [CGPoint(x: -0.49, y: 0.13), CGPoint(x: -0.49, y: -0.13), CGPoint(x: -0.48, y: 0.0)],
        .shade: [CGPoint(x: -0.38, y: 0.04), CGPoint(x: -0.38, y: -0.04)],
        .specter: [CGPoint(x: -0.49, y: 0.05), CGPoint(x: -0.49, y: -0.05), CGPoint(x: -0.40, y: 0.26), CGPoint(x: -0.40, y: -0.26)],
        .cutter: [CGPoint(x: -0.50, y: 0.06), CGPoint(x: -0.50, y: -0.05), CGPoint(x: -0.32, y: 0.24)],
        .brigand: [CGPoint(x: -0.50, y: 0.18), CGPoint(x: -0.50, y: 0.03), CGPoint(x: -0.50, y: -0.12)],
        .freighter: [CGPoint(x: -0.50, y: 0.06), CGPoint(x: -0.50, y: -0.06)],
        .outpost: [],
        .drone: [CGPoint(x: -0.42, y: 0.0)]
    ]
}
