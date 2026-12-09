// Renderer.swift — draws the tactical plot into a SwiftUI Canvas every frame.
// Pure immediate-mode drawing; all state lives in the Simulation.

import SwiftUI

/// Background stars, generated once from a fixed seed.
enum StarField {
    struct Star {
        let x: Double
        let y: Double
        let size: Double
        let bright: Bool
    }

    static let tile = 2400.0
    static let parallax: [Double] = [0.03, 0.08, 0.18]

    static let layers: [[Star]] = {
        let d = Dice(seed: 1977)
        var result: [[Star]] = []
        let counts = [260, 170, 90]
        for (li, n) in counts.enumerated() {
            var layer: [Star] = []
            for _ in 0..<n {
                let size = d.range(0.6, 1.3) + Double(li) * 0.45
                layer.append(Star(x: d.range(0, tile), y: d.range(0, tile), size: size, bright: d.chance(0.12)))
            }
            result.append(layer)
        }
        return result
    }()
}

struct TacticalRenderer {
    let game: GameController
    let sim: Simulation
    let size: CGSize
    let time: Double
    let zoom: Double
    let center: Vec2
    let shakeX: Double
    let shakeY: Double
    let high: Bool

    init(game: GameController, size: CGSize, time: Double) {
        self.game = game
        self.sim = game.sim
        self.size = size
        self.time = time
        self.zoom = game.camera.zoom
        self.center = game.camera.center
        var sx = 0.0
        var sy = 0.0
        if game.shakeEnabled && game.sim.shake > 0.01 {
            let m = game.sim.shake * 7
            sx = sin(time * 91) * m
            sy = cos(time * 77) * m
        }
        self.shakeX = sx
        self.shakeY = sy
        self.high = game.highEffects
    }

    // MARK: - Coordinates

    func pt(_ w: Vec2) -> CGPoint {
        CGPoint(x: (w.x - center.x) * zoom + Double(size.width) / 2 + shakeX,
                y: (w.y - center.y) * zoom + Double(size.height) / 2 + shakeY)
    }

    func len(_ l: Double) -> Double { l * zoom }

    /// Ships are drawn a little larger than true scale when zoomed far out.
    var shipBoost: Double { max(1, 0.75 / zoom) }

    func onScreen(_ p: CGPoint, margin: Double) -> Bool {
        let x = Double(p.x)
        let y = Double(p.y)
        return x > -margin && y > -margin && x < Double(size.width) + margin && y < Double(size.height) + margin
    }

    func circle(_ c: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: Double(c.x) - r, y: Double(c.y) - r, width: r * 2, height: r * 2))
    }

    func segment(_ a: CGPoint, _ b: CGPoint) -> Path {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        return p
    }

    func arcPath(center c: CGPoint = .zero, radius r: Double, from a0: Double, to a1: Double, segments: Int = 16) -> Path {
        var p = Path()
        for i in 0...segments {
            let a = a0 + (a1 - a0) * Double(i) / Double(segments)
            let q = CGPoint(x: Double(c.x) + cos(a) * r, y: Double(c.y) + sin(a) * r)
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        return p
    }

    func label(_ s: String, size: CGFloat, color: Color, weight: Font.Weight = .semibold) -> Text {
        Text(s).font(Theme.mono(size, weight)).foregroundColor(color)
    }

    // MARK: - Frame

    func draw(_ ctx: inout GraphicsContext) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.space))
        drawStars(&ctx)
        drawNebulae(&ctx)
        drawGrid(&ctx)
        drawBoundary(&ctx)
        drawMarkers(&ctx)
        drawAsteroids(&ctx)
        if game.showArcs { drawArcs(&ctx) }
        drawPlayerRings(&ctx)
        drawCourse(&ctx)
        drawShips(&ctx)
        drawProjectiles(&ctx)
        drawEffects(&ctx)
        drawParticles(&ctx)
        drawEjectedCores(&ctx)
        drawLabels(&ctx)
        drawTargetReticle(&ctx)
        drawOffscreen(&ctx)
        drawHover(&ctx)
        drawMiniPlot(&ctx)
        drawCameraHint(&ctx)
    }

    // MARK: - Backdrop

    func drawStars(_ ctx: inout GraphicsContext) {
        let w = Double(size.width)
        let h = Double(size.height)
        let T = StarField.tile
        for (li, layer) in StarField.layers.enumerated() {
            let par = StarField.parallax[li]
            let ox = center.x * par
            let oy = center.y * par
            var dim = Path()
            var bright = Path()
            for s in layer {
                var x = (s.x - ox).truncatingRemainder(dividingBy: T)
                if x < 0 { x += T }
                var y = (s.y - oy).truncatingRemainder(dividingBy: T)
                if y < 0 { y += T }
                var tx = x
                while tx < w {
                    var ty = y
                    while ty < h {
                        let r = CGRect(x: tx, y: ty, width: s.size, height: s.size)
                        if s.bright { bright.addEllipse(in: r) } else { dim.addRect(r) }
                        ty += T
                    }
                    tx += T
                }
            }
            ctx.fill(dim, with: .color(Color.white.opacity(0.22 + 0.16 * Double(li))))
            ctx.fill(bright, with: .color(Theme.rgb(0xCFE6FF, 0.85)))
        }
    }

    func drawNebulae(_ ctx: inout GraphicsContext) {
        for n in sim.nebulae {
            let c = pt(n.center)
            let rr = len(n.radius)
            if !onScreen(c, margin: rr * 1.4) { continue }
            let base = Theme.nebulaColor(n.hue)
            for puff in n.puffs {
                let p = pt(n.center + puff.offset)
                let r = len(puff.radius)
                let g = Gradient(colors: [base.opacity(puff.alpha), base.opacity(puff.alpha * 0.45), base.opacity(0)])
                ctx.fill(circle(p, r), with: .radialGradient(g, center: p, startRadius: 0, endRadius: CGFloat(r)))
            }
            ctx.stroke(circle(c, rr), with: .color(base.opacity(0.16)), style: StrokeStyle(lineWidth: 1, dash: [3, 9]))
        }
    }

    func drawGrid(_ ctx: inout GraphicsContext) {
        let spacing = zoom < 0.4 ? 1000.0 : 500.0
        let halfW = Double(size.width) / 2 / zoom
        let halfH = Double(size.height) / 2 / zoom
        let minX = center.x - halfW
        let maxX = center.x + halfW
        let minY = center.y - halfH
        let maxY = center.y + halfH
        var path = Path()
        var x = (minX / spacing).rounded(.down) * spacing
        while x <= maxX {
            path.move(to: pt(Vec2(x, minY)))
            path.addLine(to: pt(Vec2(x, maxY)))
            x += spacing
        }
        var y = (minY / spacing).rounded(.down) * spacing
        while y <= maxY {
            path.move(to: pt(Vec2(minX, y)))
            path.addLine(to: pt(Vec2(maxX, y)))
            y += spacing
        }
        ctx.stroke(path, with: .color(Theme.grid), lineWidth: 0.6)
    }

    func drawBoundary(_ ctx: inout GraphicsContext) {
        let c = pt(.zero)
        let r = len(sim.boundary)
        ctx.stroke(circle(c, r), with: .color(Theme.danger.opacity(0.22)), style: StrokeStyle(lineWidth: 1.2, dash: [10, 8]))
    }

    func drawMarkers(_ ctx: inout GraphicsContext) {
        for m in sim.markers {
            let c = pt(m.position)
            let r = len(m.radius)
            if !onScreen(c, margin: r + 60) { continue }
            let pulse = 0.5 + 0.5 * sin(time * 2.2)
            ctx.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Theme.good.opacity(0.10), Theme.good.opacity(0.02)]),
                                                        center: c, startRadius: 0, endRadius: CGFloat(r)))
            ctx.stroke(circle(c, r), with: .color(Theme.good.opacity(0.5)), style: StrokeStyle(lineWidth: 1.4, dash: [6, 6]))
            ctx.stroke(circle(c, r * (0.3 + 0.7 * pulse)), with: .color(Theme.good.opacity(0.35 * (1 - pulse))), lineWidth: 2)
            ctx.draw(label(m.label, size: 10, color: Theme.good), at: CGPoint(x: Double(c.x), y: Double(c.y) - r - 10), anchor: .center)
        }
    }

    func drawAsteroids(_ ctx: inout GraphicsContext) {
        let gradient = Gradient(colors: [Theme.rockLight, Theme.rockDark])
        for a in sim.asteroids {
            let c = pt(a.position)
            let r = len(a.radius)
            if !onScreen(c, margin: r + 4) { continue }
            var path = Path()
            let n = a.shape.count
            for (i, m) in a.shape.enumerated() {
                let ang = a.rotation + Double(i) / Double(n) * 2 * .pi
                let p = CGPoint(x: Double(c.x) + cos(ang) * r * m, y: Double(c.y) + sin(ang) * r * m)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
            ctx.fill(path, with: .linearGradient(gradient,
                                                 startPoint: CGPoint(x: Double(c.x) - r, y: Double(c.y) - r),
                                                 endPoint: CGPoint(x: Double(c.x) + r, y: Double(c.y) + r)))
            ctx.stroke(path, with: .color(Theme.rockEdge), lineWidth: 1)
        }
    }

    // MARK: - Player overlays

    func drawArcs(_ ctx: inout GraphicsContext) {
        guard let p = sim.player, p.isActive else { return }
        let c = pt(p.position)
        for w in p.weapons where p.weaponOperational(w) {
            let r = len(min(w.spec.range, 1700))
            let start = p.heading + w.angle - w.arc / 2
            let end = p.heading + w.angle + w.arc / 2
            var wedge = arcPath(center: c, radius: r, from: start, to: end, segments: 40)
            wedge.addLine(to: c)
            wedge.closeSubpath()
            let color: Color = w.spec.isBeam ? Theme.accent : Theme.amber
            let a = w.isReady ? 0.06 : 0.025
            ctx.fill(wedge, with: .color(color.opacity(a)))
            ctx.stroke(wedge, with: .color(color.opacity(0.18)), lineWidth: 0.8)
        }
    }

    func drawPlayerRings(_ ctx: inout GraphicsContext) {
        guard let p = sim.player, p.isActive else { return }
        let c = pt(p.position)
        let beam = len(p.bestBeamRange)
        ctx.stroke(circle(c, beam), with: .color(Theme.accent.opacity(0.13)), style: StrokeStyle(lineWidth: 1, dash: [2, 6]))
        let sensor = len(sim.sensorRange(of: p))
        ctx.stroke(circle(c, sensor), with: .color(Theme.accent.opacity(0.07)), style: StrokeStyle(lineWidth: 1, dash: [12, 10]))
        if p.jumpCharging || p.jumpCharge > 0 {
            let r = max(30, len(p.cls.length) * shipBoost * 0.9)
            let arc = arcPath(center: c, radius: r, from: -.pi / 2, to: -.pi / 2 + 2 * .pi * p.jumpCharge, segments: 48)
            ctx.stroke(arc, with: .color(Theme.good.opacity(0.8)), lineWidth: 2.5)
        }
    }

    func drawCourse(_ ctx: inout GraphicsContext) {
        guard let p = sim.player, p.isActive else { return }
        let c = pt(p.position)
        if let m = p.courseMarker, p.helmMode == .manual, m.distance(to: p.position) > 40 {
            let e = pt(m)
            ctx.stroke(segment(c, e), with: .color(Theme.accent.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
            var x = Path()
            x.move(to: CGPoint(x: Double(e.x) - 5, y: Double(e.y) - 5))
            x.addLine(to: CGPoint(x: Double(e.x) + 5, y: Double(e.y) + 5))
            x.move(to: CGPoint(x: Double(e.x) + 5, y: Double(e.y) - 5))
            x.addLine(to: CGPoint(x: Double(e.x) - 5, y: Double(e.y) + 5))
            ctx.stroke(x, with: .color(Theme.accent.opacity(0.7)), lineWidth: 1.2)
        }
        // Desired heading chevron
        let r = max(34, len(p.cls.length) * shipBoost * 0.95)
        let a = p.desiredHeading
        let tip = CGPoint(x: Double(c.x) + cos(a) * (r + 7), y: Double(c.y) + sin(a) * (r + 7))
        let l = CGPoint(x: Double(c.x) + cos(a - 0.08) * r, y: Double(c.y) + sin(a - 0.08) * r)
        let rt = CGPoint(x: Double(c.x) + cos(a + 0.08) * r, y: Double(c.y) + sin(a + 0.08) * r)
        var chev = Path()
        chev.move(to: l)
        chev.addLine(to: tip)
        chev.addLine(to: rt)
        ctx.stroke(chev, with: .color(Theme.accent.opacity(0.55)), lineWidth: 1.4)
    }

    // MARK: - Ships

    func shipVisible(_ s: Ship) -> Bool {
        s.team == .allied || sim.canSee(.allied, s)
    }

    func drawShips(_ ctx: inout GraphicsContext) {
        for s in sim.ships where s.isActive && shipVisible(s) {
            drawShip(&ctx, s)
        }
    }

    func shroudAlpha(_ s: Ship) -> Double {
        switch s.shroud {
        case .off: return 1
        case .engaging: return max(0.2, s.shroudTimer / 2.0)
        case .on: return 0.2 + 0.08 * sin(time * 9 + Double(s.id))
        case .disengaging: return max(0.25, 1 - s.shroudTimer / 1.5)
        }
    }

    func drawShip(_ ctx: inout GraphicsContext, _ s: Ship) {
        let c = pt(s.position)
        let L = len(s.cls.length) * shipBoost
        if !onScreen(c, margin: L * 1.6 + 30) { return }
        let pal = ShipArt.palette(for: s)
        let alpha = shroudAlpha(s) * (s.surrendered ? 0.8 : 1)

        var g = ctx
        g.opacity = alpha
        g.translateBy(x: c.x, y: c.y)
        g.rotate(by: .radians(s.heading))

        // Engine glow
        if !s.cls.isStation {
            let k = 0.25 + 0.75 * clamp(s.speed / max(1, s.cls.maxSpeed), 0, 1)
            let flicker = 0.85 + 0.15 * sin(time * 37 + Double(s.id) * 3)
            var eg = g
            eg.blendMode = .plusLighter
            for e in ShipArt.engines(s.cls.style) {
                let p = CGPoint(x: Double(e.x) * L, y: Double(e.y) * L)
                let r = max(3, L * 0.09) * (0.8 + 0.6 * k) * flicker
                let tail = CGPoint(x: Double(p.x) - r * 2.2 * k, y: Double(p.y))
                eg.fill(circle(p, r * 1.8), with: .radialGradient(Gradient(colors: [pal.engine.opacity(0.75 * k), pal.engine.opacity(0)]),
                                                                center: p, startRadius: 0, endRadius: CGFloat(r * 1.8)))
                eg.stroke(segment(p, tail), with: .linearGradient(Gradient(colors: [pal.engine.opacity(0.6 * k), pal.engine.opacity(0)]),
                                                                 startPoint: p, endPoint: tail), lineWidth: CGFloat(r * 0.9))
                eg.fill(circle(p, r * 0.45), with: .color(Color.white.opacity(0.85 * k)))
            }
        }

        // Hull
        var h = g
        h.scaleBy(x: CGFloat(L), y: CGFloat(L))
        let hull = ShipArt.hull(s.cls.style)
        let lw = 1.0 / L
        h.fill(hull, with: .linearGradient(Gradient(colors: [pal.fillLight, pal.fillDark]),
                                           startPoint: CGPoint(x: 0.1, y: -0.35), endPoint: CGPoint(x: -0.1, y: 0.35)))
        h.stroke(ShipArt.details(s.cls.style), with: .color(pal.detail), lineWidth: CGFloat(0.8 * lw))
        h.stroke(hull, with: .color(pal.line), lineWidth: CGFloat((s.isPlayer ? 1.6 : 1.2) * lw))

        // Hull damage tint
        if s.hullFraction < 0.5 {
            let k = (0.5 - s.hullFraction) * 0.9
            h.fill(hull, with: .color(Theme.rgb(0x2A0A05, k)))
        }

        // Running lights
        let blink = (time + Double(s.id) * 0.37).truncatingRemainder(dividingBy: 1.6) < 0.12
        if blink && L > 14 {
            var lg = g
            lg.blendMode = .plusLighter
            let ports = CGPoint(x: -0.1 * L, y: -0.22 * L)
            let stbd = CGPoint(x: -0.1 * L, y: 0.22 * L)
            lg.fill(circle(ports, 1.6), with: .color(Theme.rgb(0xFF4040)))
            lg.fill(circle(stbd, 1.6), with: .color(Theme.rgb(0x40FF80)))
        }

        drawShields(&g, s, L, pal)
    }

    func drawShields(_ g: inout GraphicsContext, _ s: Ship, _ L: Double, _ pal: ShipArt.Palette) {
        let R = max(L * 0.62, 14)
        let maxFlash = s.shieldFlash.max() ?? 0
        let showStatus = s.shieldsActive && (s.isPlayer || s.id == sim.player?.targetID)
        if showStatus {
            for f in Facing.allCases {
                let frac = min(1, s.shieldFraction(f))
                if frac <= 0.01 { continue }
                let arc = arcPath(radius: R + 4, from: f.centerAngle - deg(38), to: f.centerAngle + deg(38), segments: 14)
                let col = Theme.fractionColor(frac)
                g.stroke(arc, with: .color(col.opacity(0.25 + 0.4 * frac)), lineWidth: CGFloat(1 + 2.2 * frac))
                if s.reinforced == f {
                    let outer = arcPath(radius: R + 8, from: f.centerAngle - deg(30), to: f.centerAngle + deg(30), segments: 10)
                    g.stroke(outer, with: .color(Theme.accent.opacity(0.5)), lineWidth: 1)
                }
            }
        }
        guard maxFlash > 0.01 else { return }
        var fg = g
        fg.blendMode = .plusLighter
        for f in Facing.allCases {
            let k = s.shieldFlash[f.rawValue]
            if k <= 0.01 { continue }
            let arc = arcPath(radius: R, from: f.centerAngle - deg(46), to: f.centerAngle + deg(46), segments: 18)
            fg.stroke(arc, with: .color(pal.shield.opacity(0.35 * k)), lineWidth: CGFloat(6 + 8 * k))
            fg.stroke(arc, with: .color(pal.shield.opacity(0.9 * k)), lineWidth: CGFloat(1.5 + 2 * k))
            fg.stroke(arc, with: .color(Color.white.opacity(0.7 * k)), lineWidth: 0.8)
        }
    }

    // MARK: - Projectiles

    func drawProjectiles(_ ctx: inout GraphicsContext) {
        guard !sim.projectiles.isEmpty else { return }
        var g = ctx
        g.blendMode = .plusLighter
        let zs = max(0.8, min(1.6, zoom * 1.2))
        for p in sim.projectiles where p.alive {
            let c = pt(p.position)
            if !onScreen(c, margin: 40) { continue }
            let col = Theme.projectileColor(p.visual)
            switch p.kind {
            case .pulse:
                let dir = p.velocity.normalized
                let tail = pt(p.position - dir * 26)
                let path = segment(tail, c)
                g.stroke(path, with: .color(col.opacity(0.3)), lineWidth: 6)
                g.stroke(path, with: .color(col), lineWidth: 2.2)
                g.stroke(path, with: .color(Color.white.opacity(0.85)), lineWidth: 0.9)
            case .torpedo:
                let big = p.visual == .siegeTorpedo
                let r = (big ? 8.5 : 6.5) * zs * (1 + 0.22 * sin(time * 22 + Double(p.id)))
                let tail = pt(p.position - p.velocity * 0.14)
                g.stroke(segment(tail, c), with: .linearGradient(Gradient(colors: [col.opacity(0), col.opacity(0.55)]),
                                                               startPoint: tail, endPoint: c), lineWidth: CGFloat(r * 0.8))
                g.fill(circle(c, r * 2.3), with: .radialGradient(Gradient(colors: [col.opacity(0.85), col.opacity(0.22), col.opacity(0)]),
                                                               center: c, startRadius: 0, endRadius: CGFloat(r * 2.3)))
                g.fill(circle(c, r * 0.5), with: .color(Color.white))
            case .missile:
                let tail = pt(p.position - p.velocity * 0.08)
                g.stroke(segment(tail, c), with: .linearGradient(Gradient(colors: [col.opacity(0), col.opacity(0.6)]),
                                                               startPoint: tail, endPoint: c), lineWidth: 2)
                g.fill(circle(c, 2.6 * zs), with: .color(col))
                g.fill(circle(c, 1.2 * zs), with: .color(Color.white))
            default:
                g.fill(circle(c, 2), with: .color(col))
            }
        }
    }

    // MARK: - Effects

    func drawEffects(_ ctx: inout GraphicsContext) {
        guard !sim.effects.isEmpty else { return }
        var g = ctx
        g.blendMode = .plusLighter
        for e in sim.effects {
            switch e.kind {
            case .beam:
                drawBeam(&g, e)
            case .explosion:
                let k = e.progress
                let c = pt(e.position)
                let r = len(e.size) * shipBoost * (0.35 + 0.9 * k)
                if !onScreen(c, margin: r) { continue }
                let col = Theme.explosionColor(e.tint)
                let a = 1 - k
                let grad = Gradient(colors: [Color.white.opacity(a), Theme.rgb(0xFFE7A8, 0.9 * a), col.opacity(0.7 * a), col.opacity(0)])
                g.fill(circle(c, r), with: .radialGradient(grad, center: c, startRadius: 0, endRadius: CGFloat(r)))
            case .shockwave:
                let k = e.progress
                let c = pt(e.position)
                let r = len(e.size) * shipBoost * k
                let col = Theme.explosionColor(e.tint)
                g.stroke(circle(c, r), with: .color(col.opacity(0.55 * (1 - k))), lineWidth: CGFloat(1.5 + 6 * (1 - k)))
            case .flash:
                let k = e.progress
                let c = pt(e.position)
                let r = max(6, len(26 * e.size)) * (0.6 + 0.6 * k)
                let col = Theme.projectileColor(e.visual)
                g.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Color.white.opacity(1 - k), col.opacity(0.6 * (1 - k)), col.opacity(0)]),
                                                         center: c, startRadius: 0, endRadius: CGFloat(r)))
            case .torpedoBurst:
                let k = e.progress
                let c = pt(e.position)
                let r = max(10, len(48 * e.size)) * (0.4 + 0.9 * k)
                let col = Theme.projectileColor(e.visual)
                g.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Color.white.opacity(1 - k), col.opacity(0.8 * (1 - k)), col.opacity(0)]),
                                                         center: c, startRadius: 0, endRadius: CGFloat(r)))
                g.stroke(circle(c, r * 1.3), with: .color(col.opacity(0.4 * (1 - k))), lineWidth: 1.5)
            case .jumpFlash:
                let k = e.progress
                let c = pt(e.position)
                let L = len(e.size) * shipBoost
                let col = Theme.explosionColor(e.tint == 0 ? 4 : e.tint)
                let r = L * (1.6 - 1.2 * k)
                g.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Color.white.opacity(1 - k), col.opacity(0.5 * (1 - k)), col.opacity(0)]),
                                                         center: c, startRadius: 0, endRadius: CGFloat(max(1, r))))
                let streak = L * (1 + 5 * k)
                g.stroke(segment(CGPoint(x: Double(c.x) - streak, y: Double(c.y)), CGPoint(x: Double(c.x) + streak, y: Double(c.y))),
                         with: .color(Color.white.opacity(0.7 * (1 - k))), lineWidth: 1.5)
                g.stroke(circle(c, L * (0.5 + 2.5 * k)), with: .color(col.opacity(0.5 * (1 - k))), lineWidth: 1.5)
            case .shroudRipple:
                let k = e.progress
                var c = pt(e.position)
                var L = len(e.size) * shipBoost
                if let sid = e.shipID, let s = sim.ship(sid), s.isActive {
                    c = pt(s.position)
                    L = len(s.cls.length) * shipBoost
                }
                for i in 0..<3 {
                    let phase = (k + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    g.stroke(circle(c, L * (0.35 + 0.6 * phase)), with: .color(Theme.violet.opacity(0.4 * (1 - phase) * (1 - k * 0.5))), lineWidth: 1.2)
                }
            case .sweepRing:
                let k = e.progress
                var c = pt(e.position)
                if let sid = e.shipID, let s = sim.ship(sid), s.isActive { c = pt(s.position) }
                let r = len(e.size) * k
                g.stroke(circle(c, r), with: .color(Theme.accent.opacity(0.5 * (1 - k))), lineWidth: CGFloat(1 + 3 * (1 - k)))
            }
        }
    }

    func drawBeam(_ g: inout GraphicsContext, _ e: Effect) {
        // Offsets are scaled with the ship drawing so beams meet the drawn hull or shield.
        var start = e.position
        if let sid = e.shipID, let s = sim.ship(sid), s.isActive {
            start = s.position + e.startOffset.rotated(by: s.heading) * shipBoost
        }
        var end = e.end
        if e.hit, let tid = e.targetID, let t = sim.ship(tid), t.isActive {
            end = t.position + e.endOffset.rotated(by: t.heading) * shipBoost
        }
        let a = pt(start)
        let b = pt(end)
        let k = e.progress
        let fade = k < 0.12 ? k / 0.12 : (k > 0.6 ? (1 - k) / 0.4 : 1)
        let col = Theme.beamColor(e.visual)
        var path = Path()
        path.move(to: a)
        if e.visual == .ionLance {
            let dx = Double(b.x - a.x)
            let dy = Double(b.y - a.y)
            let l = max(1, (dx * dx + dy * dy).squareRoot())
            let nx = -dy / l
            let ny = dx / l
            let segs = 9
            for i in 1..<segs {
                let t = Double(i) / Double(segs)
                let j = sin(time * 60 + Double(i) * 1.7 + e.seed * 10) * 4
                path.addLine(to: CGPoint(x: Double(a.x) + dx * t + nx * j, y: Double(a.y) + dy * t + ny * j))
            }
        }
        path.addLine(to: b)
        let w = Theme.beamWidth(e.visual) * max(0.75, min(1.4, zoom))
        g.stroke(path, with: .color(col.opacity(0.16 * fade)), lineWidth: CGFloat(w * 4.5))
        g.stroke(path, with: .color(col.opacity(0.6 * fade)), lineWidth: CGFloat(w * 1.7))
        g.stroke(path, with: .color(Color.white.opacity(0.9 * fade)), lineWidth: CGFloat(max(0.7, w * 0.5)))
        if e.hit {
            let r = 6 + 10 * fade
            g.fill(circle(b, r), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.9 * fade), col.opacity(0.6 * fade), col.opacity(0)]),
                                                     center: b, startRadius: 0, endRadius: CGFloat(r)))
        }
        let m = 4 + 4 * fade
        g.fill(circle(a, m), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.8 * fade), col.opacity(0)]),
                                                 center: a, startRadius: 0, endRadius: CGFloat(m)))
    }

    // MARK: - Particles

    func drawParticles(_ ctx: inout GraphicsContext) {
        guard !sim.particles.isEmpty else { return }
        let z = zoom
        var smoke = [Path](repeating: Path(), count: 4)
        var fire = [Path](repeating: Path(), count: 4)
        var sparks = Path()
        var debris = Path()
        let step = high ? 1 : 2
        var index = 0
        for p in sim.particles {
            index += 1
            if step > 1 && index % step != 0 && p.kind != .debris { continue }
            let c = pt(p.position)
            if !onScreen(c, margin: 20) { continue }
            let k = p.progress
            let bucket = min(3, Int(k * 4))
            switch p.kind {
            case .fire, .plasma:
                let r = max(0.8, p.size * z * (1 - 0.5 * k))
                fire[bucket].addEllipse(in: CGRect(x: Double(c.x) - r, y: Double(c.y) - r, width: r * 2, height: r * 2))
            case .smoke:
                let r = max(1.0, p.size * z * (0.6 + 1.2 * k))
                smoke[bucket].addEllipse(in: CGRect(x: Double(c.x) - r, y: Double(c.y) - r, width: r * 2, height: r * 2))
            case .spark:
                let tail = pt(p.position - p.velocity * 0.03)
                sparks.move(to: tail)
                sparks.addLine(to: c)
            case .debris:
                let r = max(1.0, p.size * z)
                let a = p.rotation
                let q1 = CGPoint(x: Double(c.x) + cos(a) * r, y: Double(c.y) + sin(a) * r)
                let q2 = CGPoint(x: Double(c.x) + cos(a + 2.2) * r * 0.7, y: Double(c.y) + sin(a + 2.2) * r * 0.7)
                let q3 = CGPoint(x: Double(c.x) + cos(a + 4.0) * r * 0.9, y: Double(c.y) + sin(a + 4.0) * r * 0.9)
                debris.move(to: q1)
                debris.addLine(to: q2)
                debris.addLine(to: q3)
                debris.closeSubpath()
            }
        }
        let smokeAlpha: [Double] = [0.22, 0.16, 0.1, 0.05]
        for i in 0..<4 {
            ctx.fill(smoke[i], with: .color(Theme.rgb(0x6A7078, smokeAlpha[i])))
        }
        ctx.fill(debris, with: .color(Theme.rgb(0x8A8F96, 0.9)))
        var g = ctx
        g.blendMode = .plusLighter
        let fireColors: [Color] = [Theme.rgb(0xFFF2C2, 0.95), Theme.rgb(0xFFB347, 0.8), Theme.rgb(0xFF6A2A, 0.6), Theme.rgb(0xA0281A, 0.4)]
        for i in 0..<4 {
            g.fill(fire[i], with: .color(fireColors[i]))
        }
        g.stroke(sparks, with: .color(Theme.rgb(0xFFE29A, 0.9)), lineWidth: 1.2)
    }

    func drawEjectedCores(_ ctx: inout GraphicsContext) {
        guard !sim.ejectedCores.isEmpty else { return }
        var g = ctx
        g.blendMode = .plusLighter
        for core in sim.ejectedCores {
            let c = pt(core.position)
            let urgency = 1 - core.timer / 4
            let r = 6 + 6 * urgency + 3 * sin(time * (8 + 20 * urgency))
            g.fill(circle(c, r * 2), with: .radialGradient(Gradient(colors: [Theme.rgb(0xAFFFEA, 0.9), Theme.rgb(0x40E0C0, 0)]),
                                                         center: c, startRadius: 0, endRadius: CGFloat(r * 2)))
            g.fill(circle(c, r * 0.5), with: .color(Color.white))
        }
    }

    // MARK: - Labels and reticles

    func drawLabels(_ ctx: inout GraphicsContext) {
        let targetID = sim.player?.targetID
        for s in sim.ships where s.isActive && !s.isPlayer && shipVisible(s) {
            let c = pt(s.position)
            let L = len(s.cls.length) * shipBoost
            if !onScreen(c, margin: 60) { continue }
            let color = s.surrendered ? Theme.dim : Theme.teamColor(s.team)
            let top = CGPoint(x: Double(c.x), y: Double(c.y) - max(L * 0.6, 14) - 12)
            let isTarget = s.id == targetID
            ctx.draw(label(s.name, size: isTarget ? 10.5 : 9.5, color: color.opacity(isTarget ? 1 : 0.8)), at: top, anchor: .bottom)
            var status = ""
            if s.surrendered {
                status = "SURRENDERED"
            } else if s.shroud == .on {
                status = "SHROUDED"
            } else if s.jumpCharging {
                status = "JUMP CHARGING"
            } else if s.coreBreachTimer != nil {
                status = "CORE BREACH"
            }
            if !status.isEmpty {
                ctx.draw(label(status, size: 8.5, color: Theme.warn), at: CGPoint(x: Double(top.x), y: Double(top.y) + 1), anchor: .top)
            }
            // Hull bar under the ship
            if !s.cls.isStation || isTarget {
                let w = max(28.0, min(70.0, L * 1.1))
                let y = Double(c.y) + max(L * 0.6, 14) + 7
                let x0 = Double(c.x) - w / 2
                ctx.fill(Path(CGRect(x: x0, y: y, width: w, height: 3)), with: .color(Theme.faint.opacity(0.5)))
                let f = s.hullFraction
                ctx.fill(Path(CGRect(x: x0, y: y, width: w * f, height: 3)), with: .color(Theme.fractionColor(f)))
            }
        }
        // Player's own name tag
        if let p = sim.player, p.isActive {
            let c = pt(p.position)
            let L = len(p.cls.length) * shipBoost
            ctx.draw(label(p.name, size: 9.5, color: Theme.accent.opacity(0.75)),
                     at: CGPoint(x: Double(c.x), y: Double(c.y) + max(L * 0.6, 14) + 18), anchor: .top)
        }
    }

    func drawTargetReticle(_ ctx: inout GraphicsContext) {
        guard let p = sim.player, p.isActive, let t = sim.ship(p.targetID), t.isActive, shipVisible(t) else { return }
        let c = pt(t.position)
        let L = len(t.cls.length) * shipBoost
        let r = max(L * 0.78, 20)
        let col = t.team == .hostile ? Theme.danger : (t.team == .allied ? Theme.accent : Theme.dim)
        let spin = time * 0.8
        var brackets = Path()
        for i in 0..<4 {
            let a = spin + Double(i) * .pi / 2
            let corner = CGPoint(x: Double(c.x) + cos(a) * r, y: Double(c.y) + sin(a) * r)
            let p1 = CGPoint(x: Double(c.x) + cos(a - 0.25) * r * 0.82, y: Double(c.y) + sin(a - 0.25) * r * 0.82)
            let p2 = CGPoint(x: Double(c.x) + cos(a + 0.25) * r * 0.82, y: Double(c.y) + sin(a + 0.25) * r * 0.82)
            brackets.move(to: p1)
            brackets.addLine(to: corner)
            brackets.addLine(to: p2)
        }
        ctx.stroke(brackets, with: .color(col.opacity(0.9)), lineWidth: 1.5)

        // Line from us to the target, with range
        let me = pt(p.position)
        ctx.stroke(segment(me, c), with: .color(col.opacity(0.15)), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
        let d = Int(p.position.distance(to: t.position))
        ctx.draw(label("\(d)", size: 9, color: col.opacity(0.85)),
                 at: CGPoint(x: Double(c.x) + r + 6, y: Double(c.y)), anchor: .leading)

        // Torpedo lead marker
        if let w = p.weapons.first(where: { $0.spec.kind == .torpedo && $0.isReady && p.weaponOperational($0) }), t.team == .hostile {
            let from = p.mountWorldPosition(w)
            if from.distance(to: t.position) < w.spec.range {
                let aim = interceptPoint(shooter: from, target: t.position, targetVelocity: t.velocity, projectileSpeed: w.spec.projectileSpeed)
                let q = pt(aim)
                var diamond = Path()
                diamond.move(to: CGPoint(x: Double(q.x), y: Double(q.y) - 5))
                diamond.addLine(to: CGPoint(x: Double(q.x) + 5, y: Double(q.y)))
                diamond.addLine(to: CGPoint(x: Double(q.x), y: Double(q.y) + 5))
                diamond.addLine(to: CGPoint(x: Double(q.x) - 5, y: Double(q.y)))
                diamond.closeSubpath()
                ctx.stroke(diamond, with: .color(Theme.amber.opacity(0.7)), lineWidth: 1)
            }
        }
    }

    func drawOffscreen(_ ctx: inout GraphicsContext) {
        guard let p = sim.player, p.isActive else { return }
        let w = Double(size.width)
        let h = Double(size.height)
        let cx = w / 2
        let cy = h / 2
        for s in sim.ships where s.isActive && !s.isPlayer && s.team != .allied && sim.canSee(.allied, s) {
            let c = pt(s.position)
            if onScreen(c, margin: -10) { continue }
            let dx = Double(c.x) - cx
            let dy = Double(c.y) - cy
            let scale = min((cx - 22) / max(1, abs(dx)), (cy - 22) / max(1, abs(dy)))
            let ex = cx + dx * scale
            let ey = cy + dy * scale
            let a = atan2(dy, dx)
            var arrow = Path()
            arrow.move(to: CGPoint(x: ex + cos(a) * 9, y: ey + sin(a) * 9))
            arrow.addLine(to: CGPoint(x: ex + cos(a + 2.5) * 7, y: ey + sin(a + 2.5) * 7))
            arrow.addLine(to: CGPoint(x: ex + cos(a - 2.5) * 7, y: ey + sin(a - 2.5) * 7))
            arrow.closeSubpath()
            let col = s.surrendered ? Theme.dim : Theme.teamColor(s.team)
            let isTarget = s.id == p.targetID
            ctx.fill(arrow, with: .color(col.opacity(isTarget ? 1 : 0.75)))
            let dist = Int(p.position.distance(to: s.position))
            ctx.draw(label("\(dist)", size: 8.5, color: col.opacity(0.8)),
                     at: CGPoint(x: ex - cos(a) * 16, y: ey - sin(a) * 16), anchor: .center)
        }
    }

    func drawHover(_ ctx: inout GraphicsContext) {
        guard let hp = game.hover, let p = sim.player, p.isActive else { return }
        let world = game.screenToWorld(hp)
        if let s = game.shipNear(hp), !s.isPlayer {
            let c = pt(s.position)
            let r = max(len(s.cls.length) * shipBoost * 0.7, 18)
            ctx.stroke(circle(c, r), with: .color(Color.white.opacity(0.35)), lineWidth: 1)
        }
        let d = Int(p.position.distance(to: world))
        let b = compassBearing((world - p.position).angle)
        ctx.draw(label("RNG \(d)  BRG \(pad3(b))", size: 9, color: Theme.dim, weight: .regular),
                 at: CGPoint(x: Double(hp.x) + 14, y: Double(hp.y) + 14), anchor: .topLeading)
    }

    // MARK: - Mini sensor plot

    func drawMiniPlot(_ ctx: inout GraphicsContext) {
        guard let p = sim.player else { return }
        let r = 64.0
        let cx = Double(size.width) - r - 14
        let cy = r + 14
        let c = CGPoint(x: cx, y: cy)
        let range = max(1200, sim.sensorRange(of: p) * 1.15)
        let k = r / range
        ctx.fill(circle(c, r), with: .color(Theme.panel.opacity(0.82)))
        ctx.stroke(circle(c, r), with: .color(Theme.border), lineWidth: 1)
        ctx.stroke(circle(c, r * 0.5), with: .color(Theme.border.opacity(0.6)), lineWidth: 0.5)
        var cross = Path()
        cross.move(to: CGPoint(x: cx - r, y: cy))
        cross.addLine(to: CGPoint(x: cx + r, y: cy))
        cross.move(to: CGPoint(x: cx, y: cy - r))
        cross.addLine(to: CGPoint(x: cx, y: cy + r))
        ctx.stroke(cross, with: .color(Theme.border.opacity(0.6)), lineWidth: 0.5)

        func mp(_ w: Vec2) -> CGPoint? {
            let rel = (w - p.position) * k
            if rel.length > r - 2 { return nil }
            return CGPoint(x: cx + rel.x, y: cy + rel.y)
        }
        for n in sim.nebulae {
            let rel = (n.center - p.position) * k
            let rr = n.radius * k
            if rel.length - rr > r { continue }
            ctx.fill(circle(CGPoint(x: cx + rel.x, y: cy + rel.y), rr), with: .color(Theme.nebulaColor(n.hue).opacity(0.18)))
        }
        for a in sim.asteroids {
            if let q = mp(a.position) {
                ctx.fill(circle(q, 0.9), with: .color(Theme.rockEdge))
            }
        }
        for m in sim.markers {
            if let q = mp(m.position) {
                ctx.stroke(circle(q, 3.5), with: .color(Theme.good), lineWidth: 1)
            }
        }
        for s in sim.ships where s.isActive && !s.isPlayer && shipVisible(s) {
            guard let q = mp(s.position) else { continue }
            let col = s.surrendered ? Theme.dim : Theme.teamColor(s.team)
            let size = s.id == p.targetID ? 3.4 : 2.4
            ctx.fill(circle(q, size), with: .color(col))
        }
        // our ship
        var tri = Path()
        let a = p.heading
        tri.move(to: CGPoint(x: cx + cos(a) * 6, y: cy + sin(a) * 6))
        tri.addLine(to: CGPoint(x: cx + cos(a + 2.5) * 4, y: cy + sin(a + 2.5) * 4))
        tri.addLine(to: CGPoint(x: cx + cos(a - 2.5) * 4, y: cy + sin(a - 2.5) * 4))
        tri.closeSubpath()
        ctx.fill(tri, with: .color(Theme.accent))
        ctx.draw(label("SENSORS \(Int(range))", size: 8, color: Theme.faint), at: CGPoint(x: cx, y: cy + r + 9), anchor: .center)
    }

    func drawCameraHint(_ ctx: inout GraphicsContext) {
        if !game.camera.follow {
            ctx.draw(label("FREE CAMERA — press Z to follow your ship", size: 9.5, color: Theme.amber.opacity(0.85)),
                     at: CGPoint(x: Double(size.width) / 2, y: 14), anchor: .center)
        }
        ctx.draw(label("ZOOM \(String(Int((zoom * 100).rounded())))%", size: 8.5, color: Theme.faint),
                 at: CGPoint(x: 10, y: Double(size.height) - 10), anchor: .bottomLeading)
    }
}
