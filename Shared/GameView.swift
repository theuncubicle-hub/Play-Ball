import SwiftUI

/// Draws the game exactly like the demo: same world units, camera, boards,
/// fireworks, crowd and players.
struct GameView: View {
    var engine: GameEngine = .shared
    var sky: SkyMode
    var showMeter = true
    var onMenu: () -> Void = {}
    @State private var touching = false
    @State private var consumed = false
    @State private var moved = false
    @State private var aimStart = (0.0, 0.0)

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                Canvas { g, size in
                    engine.sky = sky
                    engine.step(to: tl.date)
                    SoundBoard.shared.handle(&engine.events, now: engine.now)
                    Painter(e: engine, size: size, date: tl.date, showMeter: showMeter).draw(&g)
                }
            }
            .contentShape(Rectangle())
            // Fire on touch-down (not lift) so swings feel instant. When you're
            // pitching, a drag aims and a tap starts / stops the power bar.
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let size = geo.size
                        if !touching {
                            touching = true; moved = false; consumed = false
                            SoundBoard.shared.wake()
                            if engine.isPitching {
                                if let i = pitchButtonIndex(at: v.startLocation, size: size) { engine.selectPitch(i); consumed = true }
                                else if engine.pst?.phase == "meter" { engine.releasePitch(); consumed = true }
                                else { aimStart = (engine.pst?.ax ?? 0, engine.pst?.ay ?? 0) }
                            } else {
                                if engine.tap() { onMenu() }
                                consumed = true
                            }
                            return
                        }
                        guard !consumed, engine.isPitching else { return }
                        let k = size.width / 208
                        if hypot(v.translation.width, v.translation.height) > 6 { moved = true }
                        if moved { engine.aim(from: aimStart, dx: v.translation.width / k, dy: v.translation.height / k) }
                    }
                    .onEnded { _ in
                        if !consumed && !moved && engine.isPitching { engine.pitchTap() }
                        touching = false
                    }
            )
        }
    }
}

/// The FB / SL / CH / CB buttons down the right edge while you pitch.
func pitchButtonRects(_ size: CGSize) -> [CGRect] {
    let u = size.width / 200, w = 30 * u, h = 20 * u, gap = 5 * u
    let x = size.width - w - 6 * u, y0 = size.height * 0.5
    return (0..<4).map { CGRect(x: x, y: y0 + Double($0) * (h + gap), width: w, height: h) }
}
func pitchButtonIndex(at p: CGPoint, size: CGSize) -> Int? {
    pitchButtonRects(size).firstIndex { $0.insetBy(dx: -6, dy: -3).contains(p) }
}

private let hexL: [P] = [P(x: 24, y: 62), P(x: 88, y: 62), P(x: 93, y: 76), P(x: 88, y: 90), P(x: 24, y: 90), P(x: 19, y: 76)]
private let hexR: [P] = hexL.map { P(x: $0.x + 96, y: $0.y) }
private func inset(_ h: [P], left: Bool) -> [P] {
    let mid = left ? 56.0 : 152.0
    return h.enumerated().map { i, p in
        P(x: p.x + (i == 2 ? -3 : i == 5 ? 3 : p.x < mid ? 3 : -3), y: p.y + (p.y < 76 ? 3 : p.y > 76 ? -3 : 0))
    }
}
private func poly(_ pts: [P]) -> Path { var p = Path(); p.move(to: CGPoint(x: pts[0].x, y: pts[0].y)); for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x, y: q.y)) }; p.closeSubpath(); return p }

private func hex(_ s: String) -> Color {
    var v: UInt64 = 0; Scanner(string: String(s.dropFirst())).scanHexInt64(&v)
    return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
}
private let nightPal = ["#ffd24a", "#ff5a6a", "#5ad1ff", "#ffffff", "#c9a8ff", "#78ffa0", "#ff9a3c"].map(hex)
private let dayPal = ["#e6283c", "#ffaa00", "#c81ea0", "#143cc8", "#ff6a00", "#00965a"].map(hex)
private let muted = hex("#b7c3d9")
private let gold = hex("#f2c230"), navy = hex("#0d2c5a"), capBlue = hex("#16427e")
private let roadTrim = hex("#f26b1f"), roadShade = hex("#9a9aa0")
private let road = (body: hex("#b9b9be"), cap: hex("#1a1a1a")), homeU = (body: hex("#fafafa"), cap: hex("#16427e"))

private struct Fan { let x, y: Double; let c: Color; let ph: Double; let arm: Bool }
private let crowd: [Fan] = {
    var s: UInt64 = 9
    func r() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double((s >> 33) & 0x7fffffff) / Double(0x7fffffff) }
    let cc = ["#1e50a0", "#ffffff", "#3c3c3c", "#c83c3c", "#f0c8a0", "#e8c46a", "#1e50a0"].map(hex)
    var out: [Fan] = []
    for _ in 0..<1300 { let x = r() * 208, y = 102.5 + r() * 9.5; if x > 89 && x < 119 { continue }; out.append(Fan(x: x, y: y, c: cc[Int(r() * 7) % 7], ph: r() * 6.28, arm: r() < 0.35)) }
    return out
}()

private struct Painter {
    let e: GameEngine, size: CGSize, date: Date, showMeter: Bool

    func text(_ g: GraphicsContext, _ s: String, _ x: Double, _ y: Double, maxW: Double, size: Double, weight: Font.Weight = .bold, color: Color = .white, condensed: Bool = true, anchor: UnitPoint = .center) {
        var f = Font.system(size: size, weight: weight)
        if condensed { f = f.width(.condensed) }
        let r = g.resolve(Text(s).font(f).foregroundStyle(color))
        let m = r.measure(in: CGSize(width: 10000, height: 1000))
        let k = min(1, maxW / max(1, m.width))
        var c = g
        c.translateBy(x: x, y: y); c.scaleBy(x: k, y: k)
        c.draw(r, at: .zero, anchor: anchor)
    }

    func player(_ g: GraphicsContext, _ x: Double, _ y: Double, _ body: Color, _ cap: Color, _ sc: Double, stride st: Double = 0, belt: Color? = nil, bat: Double? = nil,
                num: String? = nil, trim: Color = capBlue, sock: Color = capBlue, shade: Color = hex("#d9dbe2"), glove: Bool = false) {
        func pt(_ px: Double, _ py: Double) -> CGPoint { CGPoint(x: px, y: py) }
        g.fill(Path(ellipseIn: CGRect(x: x - 3.2 * sc, y: y + 9.4 * sc, width: 6.4 * sc, height: 1.8 * sc)), with: .color(.black.opacity(0.28)))
        // Legs: pants, socks, cleats
        for (x1, x2) in [(x - 1 * sc, x - 1.6 * sc + st), (x + 1 * sc, x + 1.6 * sc - st)] {
            var l = Path(); l.move(to: pt(x1, y + 5 * sc)); l.addLine(to: pt(x2, y + 8.6 * sc))
            g.stroke(l, with: .color(body), style: StrokeStyle(lineWidth: 1.35 * sc, lineCap: .round))
            var so = Path(); so.move(to: pt(x2, y + 8.4 * sc)); so.addLine(to: pt(x2, y + 9.6 * sc))
            g.stroke(so, with: .color(sock), style: StrokeStyle(lineWidth: 1.15 * sc, lineCap: .round))
            g.fill(Path(ellipseIn: CGRect(x: x2 + 0.4 * sc - 1 * sc, y: y + 10 * sc - 0.5 * sc, width: 2 * sc, height: 1 * sc)), with: .color(hex("#111111")))
        }
        // Torso with shading, piping, number, belt
        let torso = Path(roundedRect: CGRect(x: x - 2.3 * sc, y: y - 1 * sc, width: 4.6 * sc, height: 6.4 * sc), cornerRadius: 1.3 * sc)
        g.fill(torso, with: .linearGradient(Gradient(colors: [body, shade]), startPoint: pt(x - 2.3 * sc, y), endPoint: pt(x + 2.3 * sc, y)))
        g.stroke(torso, with: .color(.black.opacity(0.3)), lineWidth: 0.25)
        var pipe = Path(); pipe.move(to: pt(x, y - 0.8 * sc)); pipe.addLine(to: pt(x, y + 4 * sc))
        g.stroke(pipe, with: .color(trim), lineWidth: 0.3 * sc)
        if let num {
            let r = g.resolve(Text(num).font(.system(size: 2.1 * sc, weight: .heavy)).foregroundStyle(trim))
            g.draw(r, at: pt(x + 1.25 * sc, y + 1.4 * sc), anchor: .center)
        }
        g.fill(Path(CGRect(x: x - 2.3 * sc, y: y + 4.2 * sc, width: 4.6 * sc, height: 0.6 * sc)), with: .color(belt ?? trim))
        // Arms and glove
        var arms = Path()
        arms.move(to: pt(x - 2.1 * sc, y)); arms.addLine(to: pt(x - 2.8 * sc, y + 2.6 * sc))
        arms.move(to: pt(x + 2.1 * sc, y)); arms.addLine(to: pt(x + 2.8 * sc, y + 2.6 * sc))
        g.stroke(arms, with: .color(body), style: StrokeStyle(lineWidth: 1 * sc, lineCap: .round))
        if glove { g.fill(Path(ellipseIn: CGRect(x: x - 4 * sc, y: y + 1.9 * sc, width: 2 * sc, height: 2 * sc)), with: .color(hex("#8a5a2b"))) }
        // Head, cap with brim and button
        g.fill(Path(ellipseIn: CGRect(x: x - 1.75 * sc, y: y - 4.45 * sc, width: 3.5 * sc, height: 3.5 * sc)), with: .color(hex("#d9a67c")))
        g.fill(Path(ellipseIn: CGRect(x: x - 0.5 * sc, y: y - 3.4 * sc, width: 2.2 * sc, height: 2.2 * sc)), with: .color(.black.opacity(0.12)))
        var capP = Path(); capP.addArc(center: pt(x, y - 3.3 * sc), radius: 1.95 * sc, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        g.fill(capP, with: .color(cap))
        g.fill(Path(ellipseIn: CGRect(x: x + 0.6 * sc, y: y - 3.72 * sc, width: 2.8 * sc, height: 0.84 * sc)), with: .color(cap))
        g.fill(Path(ellipseIn: CGRect(x: x - 1.1 * sc, y: y - 4.9 * sc, width: 1 * sc, height: 1 * sc)), with: .color(.white.opacity(0.35)))
        if let a = bat {
            let h0 = pt(x + 1.6 * sc, y + 1 * sc)
            var b = Path(); b.move(to: h0); b.addLine(to: pt(h0.x + cos(a) * 11 * sc, h0.y + sin(a) * 11 * sc))
            g.stroke(b, with: .color(hex("#c9a06a")), style: StrokeStyle(lineWidth: 1.15 * sc, lineCap: .round))
            var hl = Path(); hl.move(to: pt(h0.x + cos(a) * 5 * sc, h0.y + sin(a) * 5 * sc)); hl.addLine(to: pt(h0.x + cos(a) * 10.5 * sc, h0.y + sin(a) * 10.5 * sc))
            g.stroke(hl, with: .color(hex("#e8c48e")), lineWidth: 0.4 * sc)
            g.fill(Path(ellipseIn: CGRect(x: h0.x - 0.75 * sc, y: h0.y - 0.75 * sc, width: 1.5 * sc, height: 1.5 * sc)), with: .color(capBlue))
        }
    }

    func draw(_ g: inout GraphicsContext) {
        let night = e.isNight
        let cam = e.cam
        let vh = cam.vw * Double(size.height / size.width)
        let x0 = clamp(cam.cx - cam.vw / 2, 0, World.W - cam.vw)
        // If the view is taller than the art, anchor the field at the bottom and
        // let extra sky fill the top, so nothing stretches.
        let lo = min(-World.OY, World.H - vh)
        let y0 = clamp(cam.cy - vh / 2, lo, World.H - vh)
        let k = Double(size.width) / cam.vw
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        g.scaleBy(x: k, y: k); g.translateBy(x: -x0, y: -y0)

        if y0 < -World.OY {
            let top = night ? hex("#070f2a") : hex("#3a7fd6")
            g.fill(Path(CGRect(x: 0, y: y0 - 1, width: World.W, height: -World.OY - y0 + 2)), with: .color(top))
            if night {
                var r: UInt64 = 77
                for _ in 0..<Int((-World.OY - y0) * 0.6) {
                    r = r &* 6364136223846793005 &+ 1442695040888963407; let a = Double((r >> 33) & 0xffff) / 65535
                    r = r &* 6364136223846793005 &+ 1442695040888963407; let b = Double((r >> 33) & 0xffff) / 65535
                    let x = a * 208, y = y0 + b * (-World.OY - y0)
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 0.5, height: 0.5)), with: .color(.white.opacity(0.5 + a * 0.4)))
                }
            }
        }
        g.draw(Image(night ? "FieldNight" : "FieldDay").resizable(), in: CGRect(x: 0, y: -World.OY, width: World.W, height: World.H + World.OY))

        if e.slamT > 0 {
            let st = Int(e.slamT * 8) % 2
            for (i, bx) in [36.0, 132.0].enumerated() {
                let lit = (st + i) % 2 == 0
                g.fill(Path(CGRect(x: bx, y: 11, width: 40, height: 9)), with: .color(lit ? Color(red: 1, green: 0.98, blue: 0.86, opacity: 0.97) : Color(red: 0.95, green: 0.76, blue: 0.19, opacity: 0.9)))
                let rad = lit ? 50.0 : 32.0
                g.fill(Path(ellipseIn: CGRect(x: bx + 20 - rad, y: 15 - rad, width: rad * 2, height: rad * 2)),
                       with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.98, blue: 0.86, opacity: lit ? 0.75 : 0.5), .clear]), center: CGPoint(x: bx + 20, y: 15), startRadius: 2, endRadius: rad))
            }
            if Int(e.slamT * 4) % 2 == 0 { g.fill(Path(CGRect(x: 0, y: -60, width: 208, height: 308)), with: .color(.white.opacity(0.07))) }
        }

        // Scoreboards
        let celebrating = e.flash > 0 || e.winShow != nil
        let on: Bool = {
            if let w = e.winShow { return Int(w.t * 3) % 2 == 0 }
            return e.flash > 0 && Int(e.flash * (e.slamT > 0 ? 5 : 3.3)) % 2 == 0
        }()
        let cal = Calendar.current
        let h12 = cal.component(.hour, from: date) % 12 == 0 ? 12 : cal.component(.hour, from: date) % 12
        let mm = String(format: "%02d", cal.component(.minute, from: date))
        for (i, h) in [hexL, hexR].enumerated() {
            let cx = i == 0 ? 56.0 : 152.0
            if celebrating {
                if on { g.fill(poly(inset(h, left: i == 0)), with: .color(gold)) }
                let word = e.winShow != nil ? (i == 1 ? "WINS" : "LA") : e.slamT > 0 ? (i == 1 ? "SLAM" : "GRAND") : (i == 1 ? "RUN" : "HOME")
                text(g, word, cx, 77, maxW: 62, size: 15, color: on ? navy : .white)
            } else {
                text(g, i == 0 ? "\(h12)" : mm, cx, 77.5, maxW: 62, size: 25)
            }
        }

        // Wall line score
        g.fill(Path(CGRect(x: 64, y: 114.5, width: 80, height: 6)), with: .color(navy))
        let s = e.g
        let cells = e.slamT > 0 ? ["GRAND SLAM!", "LA \(s.us)", "SF \(s.them)"]
            : s.mode == "derby" ? ["HR \(e.derby.hr)", "OUTS \(e.derby.outs)/10", "BEST \(e.derby.best)"]
            : s.final ? ["FINAL", "LA \(s.us)", "SF \(s.them)"]
            : ["LA \(s.us)", "SF \(s.them)", "\(s.top ? "TOP" : "BOT") \(s.inn)", "\(s.outs) OUT", "\(s.b)-\(s.s)"]
        let cw = 78.0 / Double(cells.count)
        for (i, c) in cells.enumerated() {
            text(g, c, 65 + cw * Double(i) + cw / 2, 117.75, maxW: cw - 2.2, size: 3.4, weight: .semibold, color: (i == (s.top ? 1 : 0) && !s.final && s.mode != "derby") ? gold : .white, condensed: false)
        }
        // Date on the center pavilion
        let df = DateFormatter(); df.dateFormat = "EEE"
        let dm = DateFormatter(); dm.dateFormat = "MMM d"
        text(g, df.string(from: date).uppercased(), 104, 99, maxW: 22, size: 5.4, weight: .medium, color: .white.opacity(0.92))
        text(g, dm.string(from: date).uppercased(), 104, 107, maxW: 23, size: 6.6, color: .white.opacity(0.92))

        // Fireworks
        if e.flashSky > 0 { g.fill(Path(CGRect(x: 0, y: -60, width: 208, height: 180)), with: .color(Color(red: 1, green: 0.94, blue: 0.86, opacity: e.flashSky * 0.5))) }
        var fw = g
        if night { fw.blendMode = .plusLighter }
        let pal = night ? nightPal : dayPal
        for p in e.parts {
            if p.shell {
                var tr = Path(); tr.move(to: CGPoint(x: p.x, y: p.y)); tr.addLine(to: CGPoint(x: p.x - p.vx * 0.05, y: p.y - p.vy * 0.05))
                fw.stroke(tr, with: .color(Color(red: 1, green: 0.9, blue: 0.7, opacity: 0.9)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round)); continue
            }
            let a = max(0, 1 - p.age / p.life), c = pal[p.c % pal.count]
            if p.smoke && p.age > 0.35 { let r = 1.6 + p.age * 2.2; fw.fill(Path(ellipseIn: CGRect(x: p.x - p.vx * 0.04 - r, y: p.y - p.vy * 0.04 - r, width: r * 2, height: r * 2)), with: .color(Color(red: 0.94, green: 0.94, blue: 0.96, opacity: 0.16 * a))) }
            let al = night ? a : min(1, a * 1.6)
            var tr = Path(); tr.move(to: CGPoint(x: p.x - p.vx * 0.07, y: p.y - p.vy * 0.07)); tr.addLine(to: CGPoint(x: p.x, y: p.y))
            fw.stroke(tr, with: .color(c.opacity(al)), style: StrokeStyle(lineWidth: night ? 1.1 : 1.5, lineCap: .round))
            if night { fw.fill(Path(ellipseIn: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2)), with: .color(c.opacity(a * 0.22))) }
            let r = night ? 0.75 : 1.2
            fw.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color((night ? Color.white : c).opacity(al)))
        }

        // Crowd on its feet
        if e.crowdT > 0 {
            let I = min(1, e.crowdT / 1.2)
            for f in crowd {
                let off = -abs(sin(e.now * 11 + f.ph)) * 1.1 * I
                g.fill(Path(CGRect(x: f.x - 0.5, y: f.y - 0.5 + off, width: 1, height: 1)), with: .color(f.c))
                if f.arm && I > 0.3 { g.fill(Path(CGRect(x: f.x - 0.15, y: f.y - 1.6 + off, width: 0.3, height: 1.1)), with: .color(f.c)) }
            }
            if night { for _ in 0..<10 where rnd() < 0.5 { let x = rnd() * 208; if x > 90 && x < 118 { continue }; g.fill(Path(CGRect(x: x, y: 102 + rnd() * 10, width: 0.7, height: 0.7)), with: .color(.white.opacity(0.95))) } }
        }

        // Players: in the top half of Play Ball the home team is in the field.
        let top = e.g.top && e.g.mode == "play"
        let fBody = top ? homeU.body : road.body, fCap = top ? homeU.cap : road.cap
        let fTrim = top ? capBlue : roadTrim, fSock = top ? capBlue : road.cap, fShade = top ? hex("#d9dbe2") : roadShade
        let bBody = top ? road.body : homeU.body, bCap = top ? road.cap : homeU.cap
        let bTrim = top ? roadTrim : capBlue, bSock = top ? road.cap : capBlue, bShade = top ? roadShade : hex("#d9dbe2")
        for key in World.fielderKeys {
            let p = e.fp[key]!; var yy = p.y
            if key == "cf", let b = e.ball, b.kind == .hr { yy = p.y - min(6, b.t * 4) }
            player(g, p.x, yy, fBody, fCap, 0.75, stride: (e.fpMoving[key] ?? false) ? sin(e.now * 13) * 1.2 : 0, trim: fTrim, sock: fSock, shade: fShade, glove: true)
        }
        let pk = (e.ball?.kind == .pitch) ? min(1, e.ball!.t * 6) : 0
        player(g, 104, 179, fBody, fCap, 1.0, stride: pk > 0 ? -1.2 : 0, num: top ? "50" : "27", trim: fTrim, sock: fSock, shade: fShade, glove: true)
        for r in e.runners {
            var c = g; c.opacity = r.out ? clamp(r.fade) : 1
            player(c, r.x, r.y - 9, bBody, bCap, 0.85, stride: r.moving ? sin(e.now * 12) * 1.3 : 0, trim: bTrim, sock: bSock, shade: bShade)
        }
        if e.batterState == "box" || (e.batterBat > 0 && e.batterBat < 1) {
            let a = e.batterBat > 0 ? lerp(-2.2, 0.3, ease(e.batterBat)) : -2.2
            player(g, 93, 221, bBody, bCap, 1.2, bat: a, num: "\(e.curB.num)", trim: bTrim, sock: bSock, shade: bShade)
        }
        if showMeter { meter(g) }
        crouch(g, 104, 233, fBody, fCap, 0.95, mitt: true)
        if showMeter { pitchZone(g) }
        crouch(g, 108.5, 238, hex("#2a2d36"), hex("#16181d"), 1.0, mitt: false)
        if let b = e.ball {
            let r = b.r
            if b.h > 1 { g.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - r * 0.5, width: r * 2, height: r)), with: .color(.black.opacity(0.25))) }
            g.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - b.h - r, width: r * 2, height: r * 2)), with: .color(.white))
        }

        // Screen-space overlays
        g.translateBy(x: x0, y: y0); g.scaleBy(x: 1 / k, y: 1 / k)
        overlays(g)
    }

    /// Catcher and umpire, crouched behind the plate.
    func crouch(_ g: GraphicsContext, _ x: Double, _ y: Double, _ body: Color, _ cap: Color, _ sc: Double, mitt: Bool) {
        g.fill(Path(ellipseIn: CGRect(x: x - 3.4 * sc, y: y + 6.2 * sc, width: 6.8 * sc, height: 1.6 * sc)), with: .color(.black.opacity(0.28)))
        let pants = mitt ? body : hex("#8a8d96")
        var legs = Path()
        legs.move(to: CGPoint(x: x - 1.2 * sc, y: y + 3 * sc)); legs.addLine(to: CGPoint(x: x - 3 * sc, y: y + 4.6 * sc)); legs.addLine(to: CGPoint(x: x - 2.2 * sc, y: y + 7 * sc))
        legs.move(to: CGPoint(x: x + 1.2 * sc, y: y + 3 * sc)); legs.addLine(to: CGPoint(x: x + 3 * sc, y: y + 4.6 * sc)); legs.addLine(to: CGPoint(x: x + 2.2 * sc, y: y + 7 * sc))
        g.stroke(legs, with: .color(pants), style: StrokeStyle(lineWidth: 1.3 * sc, lineCap: .round, lineJoin: .round))
        let torso = Path(roundedRect: CGRect(x: x - 2.5 * sc, y: y - 1.4 * sc, width: 5 * sc, height: 5 * sc), cornerRadius: 1.4 * sc)
        g.fill(torso, with: .color(body)); g.stroke(torso, with: .color(.black.opacity(0.25)), lineWidth: 0.3)
        if mitt {
            // chest protector and mask
            g.fill(Path(roundedRect: CGRect(x: x - 1.6 * sc, y: y - 1 * sc, width: 3.2 * sc, height: 3.6 * sc), cornerRadius: 0.8 * sc), with: .color(hex("#2a2a2e")))
        }
        g.fill(Path(ellipseIn: CGRect(x: x - 1.7 * sc, y: y - 4.6 * sc, width: 3.4 * sc, height: 3.4 * sc)), with: .color(hex("#dcac84")))
        var capP = Path(); capP.addArc(center: CGPoint(x: x, y: y - 3.5 * sc), radius: 1.9 * sc, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        g.fill(capP, with: .color(cap))
        // face mask
        g.stroke(Path(roundedRect: CGRect(x: x - 1.3 * sc, y: y - 3.6 * sc, width: 2.6 * sc, height: 2.4 * sc), cornerRadius: 0.6 * sc), with: .color(hex("#1a1a1a")), lineWidth: 0.45 * sc)
        if mitt {
            g.fill(Path(ellipseIn: CGRect(x: x - 4.6 * sc, y: y - 0.6 * sc, width: 2.8 * sc, height: 2.8 * sc)), with: .color(hex("#8a5a2b")))
        }
    }

    func meter(_ g: GraphicsContext) {
        guard e.cam.vw >= 200, e.ball?.kind != .hr, e.flash <= 0 else { return }
        let derby = e.g.mode == "derby"
        if derby { guard !e.derby.over, !e.derby.celebrate else { return } }
        else { guard e.takeover != nil, !e.g.final, !e.g.top else { return } }
        let p = derby ? e.derby.pitch : e.upitch, b = e.curB
        let left = derby ? "#\(b.num) \(b.name) · \(b.style)" : "#\(b.num) \(b.name) · \(b.style) · \(e.g.b)-\(e.g.s)"
        let right = p.map { "\($0.type) \($0.mph)" } ?? (derby ? (e.derby.msg.isEmpty ? "" : e.derby.msg) : "Get ready")
        let x = 60.0, y = 197.0, w = 88.0, span = p?.span ?? 1
        g.fill(Path(roundedRect: CGRect(x: x - 4, y: y - 6.5, width: w + 8, height: 15), cornerRadius: 4), with: .color(Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.42)))
        text(g, left, x, y - 1.2, maxW: w * 0.66, size: 5, weight: .semibold, color: .white.opacity(0.95), condensed: false, anchor: .leading)
        text(g, right, x + w, y - 1.2, maxW: w * 0.32, size: 5, weight: .semibold, color: gold, condensed: false, anchor: .trailing)
        g.fill(Path(CGRect(x: x, y: y + 3.6, width: w, height: 2.8)), with: .color(Color(red: 0.23, green: 0.26, blue: 0.34, opacity: 0.85)))
        if let p {
            func z(_ t: Double) -> Double { clamp((t - p.t0) / span) }
            let z0 = z(p.sweet - p.w), z1 = z(p.sweet + p.w), h0 = z(p.sweet - p.w * 0.5), h1 = z(p.sweet + p.w * 0.5)
            g.fill(Path(CGRect(x: x + w * z0, y: y + 3.6, width: w * (z1 - z0), height: 2.8)), with: .color(gold.opacity(0.5)))
            g.fill(Path(CGRect(x: x + w * h0, y: y + 3.1, width: w * (h1 - h0), height: 3.8)), with: .color(gold))
            let kk = z(e.now)
            g.fill(Path(CGRect(x: x + w * kk - 0.55, y: y + 1.9, width: 1.1, height: 6.2)), with: .color(.white))
        }
    }

    /// Strike zone, aim target and power bar while you pitch (Play Ball, top half).
    func pitchZone(_ g: GraphicsContext) {
        guard e.g.mode == "play", e.g.top, !e.g.final, e.cam.vw >= 200 else { return }
        let cx = 104.0, cy = 198.0, h = 9.0
        g.fill(Path(CGRect(x: cx - h * 1.8, y: cy - h * 1.8, width: h * 3.6, height: h * 3.6)), with: .color(Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.28)))
        g.stroke(Path(CGRect(x: cx - h, y: cy - h, width: h * 2, height: h * 2)), with: .color(.white.opacity(0.85)), lineWidth: 0.45)
        var grid = Path()
        for i in 1..<3 {
            let d = Double(i) * h * 2 / 3
            grid.move(to: CGPoint(x: cx - h + d, y: cy - h)); grid.addLine(to: CGPoint(x: cx - h + d, y: cy + h))
            grid.move(to: CGPoint(x: cx - h, y: cy - h + d)); grid.addLine(to: CGPoint(x: cx + h, y: cy - h + d))
        }
        g.stroke(grid, with: .color(.white.opacity(0.3)), lineWidth: 0.25)
        if let l = e.lastLoc {
            var c = g; c.opacity = min(1, l.t)
            let x = cx + clamp(l.x, -1.8, 1.8) * h, y = cy - clamp(l.y, -1.8, 1.8) * h
            c.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)), with: .color(l.res == "ball" ? hex("#5ad1ff") : hex("#ff5a6a")))
        }
        guard let p = e.pst else { return }
        if p.phase != "wait" {
            let ax = cx + p.ax * h, ay = cy - p.ay * h
            var t = Path()
            t.addEllipse(in: CGRect(x: ax - 2.2, y: ay - 2.2, width: 4.4, height: 4.4))
            t.move(to: CGPoint(x: ax - 3.4, y: ay)); t.addLine(to: CGPoint(x: ax - 1.2, y: ay))
            t.move(to: CGPoint(x: ax + 1.2, y: ay)); t.addLine(to: CGPoint(x: ax + 3.4, y: ay))
            t.move(to: CGPoint(x: ax, y: ay - 3.4)); t.addLine(to: CGPoint(x: ax, y: ay - 1.2))
            t.move(to: CGPoint(x: ax, y: ay + 1.2)); t.addLine(to: CGPoint(x: ax, y: ay + 3.4))
            g.stroke(t, with: .color(gold), lineWidth: 0.6)
        }
        if p.phase == "meter" {
            let mx = cx + h * 1.8 + 3, my0 = cy + h * 1.8, mh = h * 3.6
            g.fill(Path(CGRect(x: mx, y: my0 - mh, width: 2.6, height: mh)), with: .color(Color(red: 0.23, green: 0.26, blue: 0.34, opacity: 0.85)))
            g.fill(Path(CGRect(x: mx - 0.3, y: my0 - mh * 0.8, width: 3.2, height: mh * 0.2)), with: .color(gold))
            g.fill(Path(CGRect(x: mx, y: my0 - mh, width: 2.6, height: mh * 0.2)), with: .color(gold.opacity(0.45)))
            g.fill(Path(CGRect(x: mx - 0.8, y: my0 - mh * clamp(p.mt) - 0.5, width: 4.2, height: 1)), with: .color(.white))
        }
    }

    func overlays(_ g: GraphicsContext) {
        let W = Double(size.width), H = Double(size.height), u = W / 200
        func pill(_ t: String, _ y: Double, bg: Color, fg: Color, fs: Double) {
            let r = g.resolve(Text(t).font(.system(size: fs, weight: .semibold)).foregroundStyle(fg))
            let m = r.measure(in: CGSize(width: W, height: 100))
            let rect = CGRect(x: (W - m.width) / 2 - 10 * u, y: y - m.height / 2 - 5 * u, width: m.width + 20 * u, height: m.height + 10 * u)
            g.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(bg))
            g.draw(r, at: CGPoint(x: W / 2, y: y), anchor: .center)
        }
        if let w = e.winShow {
            let a = min(1, w.t * 2), on = Int(w.t * 3) % 2 == 0, sc = 1 + 0.04 * sin(w.t * 6)
            var c = g; c.opacity = a
            c.fill(Path(CGRect(x: 0, y: H * 0.55, width: W, height: H * 0.2)), with: .color(Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.55)))
            var t = c; t.translateBy(x: W / 2, y: H * 0.62); t.scaleBy(x: sc, y: sc)
            let city = t.resolve(Text(e.city).font(.system(size: 26 * u, weight: .bold).width(.condensed)).foregroundStyle(on ? gold : .white))
            t.draw(city, at: .zero, anchor: .center)
            c.draw(c.resolve(Text("WIN · LA \(e.g.us), SF \(e.g.them)").font(.system(size: 9 * u, weight: .semibold)).foregroundStyle(.white)), at: CGPoint(x: W / 2, y: H * 0.71), anchor: .center)
            if w.t > 1.2 { pill(e.g.mode == "play" ? "Tap for menu" : "Tap for next game", H * 0.88, bg: gold.opacity(0.95), fg: navy, fs: 8.5 * u) }
            return
        }
        func panel(_ title: String, _ line: String, _ hint: String) {
            let rect = CGRect(x: W * 0.12, y: H * 0.38, width: W * 0.76, height: H * 0.26)
            g.fill(Path(roundedRect: rect, cornerRadius: 14 * u), with: .color(Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.86)))
            g.draw(g.resolve(Text(title).font(.system(size: 20 * u, weight: .bold).width(.condensed)).foregroundStyle(gold)), at: CGPoint(x: W / 2, y: rect.minY + rect.height * 0.3), anchor: .center)
            g.draw(g.resolve(Text(line).font(.system(size: 9 * u, weight: .semibold)).foregroundStyle(.white)), at: CGPoint(x: W / 2, y: rect.minY + rect.height * 0.58), anchor: .center)
            g.draw(g.resolve(Text(hint).font(.system(size: 8 * u)).foregroundStyle(muted)), at: CGPoint(x: W / 2, y: rect.minY + rect.height * 0.8), anchor: .center)
        }
        if e.loseShow { panel("FINAL", "SF \(e.g.them), LA \(e.g.us)", "Tough loss. Tap for menu."); return }
        if e.g.mode == "derby" {
            if e.derby.over { panel("\(e.derby.hr) home runs", "Best round: \(e.derby.best)", "Tap to go again · ☰ to change hitter"); return }
            if e.derby.celebrate { pill("Tap to continue", H * 0.9, bg: gold.opacity(0.95), fg: navy, fs: 8.5 * u); return }
            pill("#\(e.curB.num) \(e.curB.name)  ·  HR \(e.derby.hr)  ·  Outs \(e.derby.outs)/10", 16 * u, bg: Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.6), fg: .white, fs: 7.5 * u)
            // Only "Get ready" between pitches; nothing covers the plate during a pitch.
            if e.derby.ready { pill("Get ready", H * 0.9, bg: Color(red: 0.04, green: 0.08, blue: 0.16, opacity: 0.7), fg: .white, fs: 8.5 * u) }
            return
        }
        if e.isPitching {
            let b = e.curB
            pill("Pitching to #\(b.num) \(b.name) · \(e.g.b)-\(e.g.s)", 16 * u, bg: Color(red: 0.03, green: 0.06, blue: 0.13, opacity: 0.6), fg: .white, fs: 7.5 * u)
            let sel = e.pst?.type ?? 0, active = e.pst?.phase == "aim"
            for (i, r) in pitchButtonRects(size).enumerated() {
                g.fill(Path(roundedRect: r, cornerRadius: r.height / 2), with: .color(i == sel ? gold.opacity(0.95) : Color(red: 0.03, green: 0.06, blue: 0.13, opacity: active ? 0.62 : 0.35)))
                g.draw(g.resolve(Text(myPitches[i].k).font(.system(size: 8 * u, weight: .semibold)).foregroundStyle(i == sel ? navy : .white)), at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
            }
            if e.banner == nil, let p = e.pst, p.phase != "wait" {
                pill(p.phase == "aim" ? "Drag to aim · tap to throw" : "Tap in the gold to release", H * 0.9, bg: Color(red: 0.04, green: 0.08, blue: 0.16, opacity: 0.7), fg: .white, fs: 8 * u)
            }
        }
        if e.ball?.kind == .hr { return }
        if let b = e.banner { pill(b.text, H * 0.9, bg: Color(red: 0.04, green: 0.08, blue: 0.16, opacity: 0.85), fg: .white, fs: 9 * u) }
        else if e.takeover == nil && e.flash <= 0 && !e.g.final && e.ball?.kind != .hr && e.cam.vw > 200 {
            // quiet hint, no box
        } else if e.flash > 0 && e.ball?.kind != .hr {
            pill("Tap to continue", H * 0.9, bg: gold.opacity(0.95), fg: navy, fs: 8.5 * u)
        }
    }
}
