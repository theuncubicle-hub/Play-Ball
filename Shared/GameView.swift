import SwiftUI

/// Draws the game exactly like the demo: same world units, camera, boards,
/// fireworks, crowd and players.
struct GameView: View {
    var engine: GameEngine = .shared
    var sky: SkyMode
    var showMeter = true
    var onMenu: () -> Void = {}
    /// Watch: a tap in the top-left corner opens the menu.
    var menuCorner = false
    @State private var touching = false
    @State private var consumed = false
    @State private var moved = false
    @State private var aimStart = (0.0, 0.0)

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                Canvas { g, size in
                    engine.sky = sky
                    WeatherStore.shared.refreshIfNeeded()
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
                            if menuCorner && v.startLocation.x < 64 && v.startLocation.y < 74 { consumed = true; onMenu(); return }
                            if engine.egg?.type == "raindelay" { engine.playThroughRain(); consumed = true; return }
                            if engine.egg?.blocks == true { consumed = true; return }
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
private let july4Pal = ["#d0243a", "#ffffff", "#3c64dc", "#ff4a5a", "#9db7ff"].map(hex)
private let dayPal = ["#e6283c", "#ffaa00", "#c81ea0", "#143cc8", "#ff6a00", "#00965a"].map(hex)
private let muted = hex("#b7c3d9")
private let gold = hex("#f2c230"), navy = hex("#0d2c5a"), capBlue = hex("#16427e")
private let roadTrim = hex("#f26b1f"), roadShade = hex("#9a9aa0")
private let road = (body: hex("#b9b9be"), cap: hex("#1a1a1a")), homeU = (body: hex("#fafafa"), cap: hex("#16427e"))

private struct Fan { let x, y: Double; let c: Color; let ph: Double; let arm: Bool }

/// How each park looks: uniforms, clock slots, digit color and where the crowd sits.
struct Uniform { let body, cap, trim, sock, shade: Color; let pin: Bool }
struct ParkLook {
    let home, road: Uniform
    let slots: [CGRect]          // empty = LA's hexagon boards
    let digits: Color
    let crowdZones: [CGRect]
    let crowdColors: [Color]
}
private func U(_ b: String, _ c: String, _ t: String, _ s: String, _ sh: String, pin: Bool = false) -> Uniform { Uniform(body: hex(b), cap: hex(c), trim: hex(t), sock: hex(s), shade: hex(sh), pin: pin) }
private let gray = "#b9b9be", grayShade = "#9a9aa0", white = "#fafafa", whiteShade = "#d9dbe2"
let parkLooks: [String: ParkLook] = [
    "la": ParkLook(home: U(white, "#16427e", "#16427e", "#16427e", whiteShade), road: U(gray, "#1a1a1a", "#f26b1f", "#1a1a1a", grayShade), slots: [], digits: .white,
                   crowdZones: [CGRect(x: 0, y: 102.5, width: 89, height: 9.5), CGRect(x: 119, y: 102.5, width: 89, height: 9.5)], crowdColors: ["#1e50a0", "#ffffff", "#3c3c3c", "#c83c3c", "#f0c8a0", "#e8c46a"].map(hex)),
    "sf": ParkLook(home: U("#f3efe2", "#1a1a1a", "#f26b1f", "#1a1a1a", "#d8d2bf"), road: U(gray, "#16427e", "#16427e", "#16427e", grayShade), slots: [CGRect(x: 74, y: 42, width: 28, height: 19), CGRect(x: 106, y: 42, width: 28, height: 19)], digits: hex("#ffe9a0"),
                   crowdZones: [CGRect(x: 0, y: 100, width: 132, height: 12)], crowdColors: ["#1a1a1a", "#f26b1f", "#ffffff", "#f0c8a0", "#3c3c3c"].map(hex)),
    "nyb": ParkLook(home: U(white, "#0c2340", "#0c2340", "#0c2340", whiteShade, pin: true), road: U(gray, "#0c2340", "#c8102e", "#0c2340", grayShade), slots: [CGRect(x: 66, y: 44, width: 36, height: 20), CGRect(x: 106, y: 44, width: 36, height: 20)], digits: hex("#ffe9a0"),
                    crowdZones: [CGRect(x: 0, y: 101, width: 88, height: 11), CGRect(x: 120, y: 101, width: 88, height: 11)], crowdColors: ["#0c2340", "#ffffff", "#1a1a1a", "#f0c8a0", "#c8ccd4"].map(hex)),
    "bos": ParkLook(home: U(white, "#0c2340", "#c8102e", "#c8102e", whiteShade), road: U(gray, "#0c2340", "#0c2340", "#0c2340", grayShade), slots: [CGRect(x: 34, y: 84, width: 28, height: 12), CGRect(x: 66, y: 84, width: 28, height: 12)], digits: hex("#f4f5f7"),
                    crowdZones: [CGRect(x: 104, y: 93, width: 104, height: 19)], crowdColors: ["#c8102e", "#ffffff", "#0c2340", "#f0c8a0", "#3c3c3c"].map(hex)),
    "chi": ParkLook(home: U(white, "#0e3386", "#0e3386", "#0e3386", whiteShade, pin: true), road: U(gray, "#0c2340", "#c41e3a", "#c41e3a", grayShade), slots: [CGRect(x: 80, y: 48, width: 22, height: 15), CGRect(x: 106, y: 48, width: 22, height: 15)], digits: hex("#f4f5f7"),
                    crowdZones: [CGRect(x: 0, y: 97, width: 96, height: 14), CGRect(x: 112, y: 97, width: 96, height: 14)], crowdColors: ["#0e3386", "#ffffff", "#cc3433", "#f0c8a0", "#3c3c3c"].map(hex)),
    "atl": ParkLook(home: U(white, "#13274f", "#ce1141", "#13274f", whiteShade), road: U(gray, "#e81828", "#e81828", "#e81828", grayShade), slots: [CGRect(x: 128, y: 40, width: 32, height: 20), CGRect(x: 164, y: 40, width: 32, height: 20)], digits: hex("#ffe9a0"),
                    crowdZones: [CGRect(x: 0, y: 101, width: 208, height: 11)], crowdColors: ["#13274f", "#ce1141", "#ffffff", "#f0c8a0", "#3c3c3c"].map(hex)),
    "den": ParkLook(home: U(white, "#1a1a1a", "#33006f", "#33006f", whiteShade, pin: true), road: U(gray, "#a71930", "#30ced8", "#a71930", grayShade), slots: [CGRect(x: 38, y: 40, width: 28, height: 20), CGRect(x: 70, y: 40, width: 28, height: 20)], digits: hex("#ffe9a0"),
                    crowdZones: [CGRect(x: 0, y: 95, width: 100, height: 17), CGRect(x: 150, y: 101, width: 58, height: 11)], crowdColors: ["#33006f", "#ffffff", "#1a1a1a", "#c4ced4", "#f0c8a0"].map(hex)),
]
func look(_ id: String) -> ParkLook { parkLooks[id] ?? parkLooks["la"]! }

private var crowdCache: [String: [Fan]] = [:]
private func crowdFor(_ id: String) -> [Fan] {
    if let c = crowdCache[id] { return c }
    var s: UInt64 = 9
    func r() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double((s >> 33) & 0x7fffffff) / Double(0x7fffffff) }
    let L = look(id); var out: [Fan] = []
    let total = L.crowdZones.reduce(0.0) { $0 + Double($1.width * $1.height) }
    for z in L.crowdZones {
        let n = Int(1300 * Double(z.width * z.height) / max(1, total) * (total / 1600))
        for _ in 0..<n { out.append(Fan(x: Double(z.minX) + r() * Double(z.width), y: Double(z.minY) + r() * Double(z.height), c: L.crowdColors[Int(r() * Double(L.crowdColors.count)) % L.crowdColors.count], ph: r() * 6.28, arm: r() < 0.35)) }
    }
    crowdCache[id] = out; return out
}

private struct Painter {
    let e: GameEngine, size: CGSize, date: Date, showMeter: Bool
    var crowd: [Fan] { crowdFor(e.g.park) }
    var L: ParkLook { look(e.g.park) }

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
                num: String? = nil, trim: Color = capBlue, sock: Color = capBlue, shade: Color = hex("#d9dbe2"), glove: Bool = false, arms showArms: Bool = true, pin: Bool = false) {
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
        if pin {
            var ps = Path(); for i in -2...2 { ps.move(to: pt(x + Double(i) * 0.9 * sc, y - 0.8 * sc)); ps.addLine(to: pt(x + Double(i) * 0.9 * sc, y + 5.2 * sc)) }
            g.stroke(ps, with: .color(trim.opacity(0.55)), lineWidth: 0.12 * sc)
        }
        g.stroke(torso, with: .color(.black.opacity(0.3)), lineWidth: 0.25)
        var pipe = Path(); pipe.move(to: pt(x, y - 0.8 * sc)); pipe.addLine(to: pt(x, y + 4 * sc))
        g.stroke(pipe, with: .color(trim), lineWidth: 0.3 * sc)
        if let num {
            let r = g.resolve(Text(num).font(.system(size: 2.1 * sc, weight: .heavy)).foregroundStyle(trim))
            g.draw(r, at: pt(x + 1.25 * sc, y + 1.4 * sc), anchor: .center)
        }
        g.fill(Path(CGRect(x: x - 2.3 * sc, y: y + 4.2 * sc, width: 4.6 * sc, height: 0.6 * sc)), with: .color(belt ?? trim))
        // Arms and glove
        if showArms {
            var arms = Path()
            arms.move(to: pt(x - 2.1 * sc, y)); arms.addLine(to: pt(x - 2.8 * sc, y + 2.6 * sc))
            arms.move(to: pt(x + 2.1 * sc, y)); arms.addLine(to: pt(x + 2.8 * sc, y + 2.6 * sc))
            g.stroke(arms, with: .color(body), style: StrokeStyle(lineWidth: 1 * sc, lineCap: .round))
        }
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
        let bgName = e.g.park == "la" ? (night ? "FieldNight" : "FieldDay") : "Park_\(e.g.park)_\(night ? "Night" : "Day")"
        g.draw(Image(bgName).resizable(), in: CGRect(x: 0, y: -World.OY, width: World.W, height: World.H + World.OY))
        skyEggs(g, night)
        parkFX(g, night)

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
        let shown = ShotMode.clock ?? date
        let h12 = cal.component(.hour, from: shown) % 12 == 0 ? 12 : cal.component(.hour, from: shown) % 12
        let mm = String(format: "%02d", cal.component(.minute, from: shown))
        for i in 0..<2 {
            let cx = i == 0 ? 56.0 : 152.0
            let (bg, h) = boardSpace(g, i)
            if celebrating {
                if on { bg.fill(h, with: .color(gold)) }
                let word = e.winShow != nil ? (i == 1 ? "WINS" : e.park.abbr) : e.slamT > 0 ? (i == 1 ? "SLAM" : "GRAND") : (i == 1 ? "RUN" : "HOME")
                text(bg, word, cx, 77, maxW: 62, size: 15, color: on ? navy : .white)
            } else if let E = e.egg, eggBoard(bg, E, i, h, cx) {
                // an Easter egg is using the board
            } else {
                text(bg, i == 0 ? "\(h12)" : mm, cx, 77.5, maxW: 62, size: 25, color: L.digits)
            }
        }

        // Wall line score
        g.fill(Path(CGRect(x: 64, y: 114.5, width: 80, height: 6)), with: .color(navy))
        let s = e.g
        let A = e.park.abbr, B = e.park.rival
        let cells = e.slamT > 0 ? ["GRAND SLAM!", "\(A) \(s.us)", "\(B) \(s.them)"]
            : s.mode == "derby" ? ["HR \(e.derby.hr)", "OUTS \(e.derby.outs)/10", "BEST \(e.derby.best)"]
            : s.final ? ["FINAL", "\(A) \(s.us)", "\(B) \(s.them)"]
            : ["\(A) \(s.us)", "\(B) \(s.them)", "\(s.top ? "TOP" : "BOT") \(s.inn)", "\(s.outs) OUT", "\(s.b)-\(s.s)"]
        let cw = 78.0 / Double(cells.count)
        for (i, c) in cells.enumerated() {
            text(g, c, 65 + cw * Double(i) + cw / 2, 117.75, maxW: cw - 2.2, size: 3.4, weight: .semibold, color: (i == (s.top ? 1 : 0) && !s.final && s.mode != "derby") ? gold : .white, condensed: false)
        }
        // Date: LA's centre pavilion; elsewhere a small plate under the clock panels.
        let df = DateFormatter(); df.dateFormat = "EEE"
        let dm = DateFormatter(); dm.dateFormat = "MMM d"
        if L.slots.count == 2 {
            let r0 = L.slots[0], r1 = L.slots[1], mx = Double(r0.minX + r1.maxX) / 2, y = Double(max(r0.maxY, r1.maxY)) + 3.6
            let label = "\(df.string(from: date).uppercased()) \(dm.string(from: date).uppercased())"
            g.fill(Path(roundedRect: CGRect(x: mx - 13, y: y - 2.6, width: 26, height: 5.2), cornerRadius: 1.2), with: .color(.black.opacity(0.55)))
            text(g, label, mx, y + 0.1, maxW: 24, size: 3.8, color: .white.opacity(0.95))
        } else {
            text(g, df.string(from: date).uppercased(), 104, 99, maxW: 22, size: 5.4, weight: .medium, color: .white.opacity(0.92))
            text(g, dm.string(from: date).uppercased(), 104, 107, maxW: 23, size: 6.6, color: .white.opacity(0.92))
        }

        // Fireworks
        if e.flashSky > 0 { g.fill(Path(CGRect(x: 0, y: -60, width: 208, height: 180)), with: .color(Color(red: 1, green: 0.94, blue: 0.86, opacity: e.flashSky * 0.5))) }
        var fw = g
        if night { fw.blendMode = .plusLighter }
        let pal = e.holiday == "july4" ? july4Pal : night ? nightPal : dayPal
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

        crowdEggs(g)

        // Players: in the top half of Play Ball the home team is in the field.
        let top = e.g.top && e.g.mode == "play"
        let F = top ? L.home : L.road, Bt = top ? L.road : L.home
        let fBody = F.body, fCap = F.cap, fTrim = F.trim, fSock = F.sock, fShade = F.shade, fPin = F.pin
        let bBody = Bt.body, bCap = Bt.cap, bTrim = Bt.trim, bSock = Bt.sock, bShade = Bt.shade, bPin = Bt.pin
        for key in World.fielderKeys {
            let p = e.fp[key]!; var yy = p.y
            if key == "cf", let b = e.ball, b.kind == .hr { yy = p.y - min(6, b.t * 4) }
            player(g, p.x, yy, fBody, fCap, 0.75, stride: (e.fpMoving[key] ?? false) ? sin(e.now * 13) * 1.2 : 0, trim: fTrim, sock: fSock, shade: fShade, glove: true, pin: fPin)
        }
        let pk = (e.ball?.kind == .pitch) ? min(1, e.ball!.t * 6) : 0
        player(g, 104, 179, fBody, fCap, 1.0, stride: pk > 0 ? -1.2 : 0, num: top ? "50" : "27", trim: fTrim, sock: fSock, shade: fShade, glove: true, pin: fPin)
        for r in e.runners {
            var c = g; c.opacity = r.out ? clamp(r.fade) : 1
            player(c, r.x, r.y - 9, bBody, bCap, 0.85, stride: r.moving ? sin(e.now * 12) * 1.3 : 0, trim: bTrim, sock: bSock, shade: bShade, pin: bPin)
        }
        if e.batterState == "box" || (e.batterBat > 0 && e.batterBat < 1) {
            hitter(g, 93, 221, bBody, bCap, 1.2, s: e.batterBat, num: "\(e.curB.num)", trim: bTrim, sock: bSock, shade: bShade, pin: bPin)
        }
        if showMeter { meter(g) }
        crouch(g, 104, 233, fBody, fCap, 0.95, mitt: true)
        if showMeter { pitchZone(g) }
        crouch(g, 108.5, 238, hex("#2a2d36"), hex("#16181d"), 1.0, mitt: false)
        // "Go get it out of the ocean!"
        if e.oceanBubble > 0, let r = e.runners.first(where: { $0.trot }) { speech(g, r.x, r.y - 22, "Go get it out of the ocean!") }
        if e.angryT > 0 && Int(e.angryT * 4) % 2 == 0 {
            for x in [100.0, 108.0] { var m = Path(); m.move(to: CGPoint(x: x - 1.4, y: 168)); m.addLine(to: CGPoint(x: x + 1.4, y: 170)); m.move(to: CGPoint(x: x + 1.4, y: 168)); m.addLine(to: CGPoint(x: x - 1.4, y: 170)); g.stroke(m, with: .color(hex("#e33333")), lineWidth: 0.6) }
        }
        fieldEggs(g)
        if let b = e.ball {
            let r = b.r
            if b.h > 1 { g.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - r * 0.5, width: r * 2, height: r)), with: .color(.black.opacity(0.25))) }
            g.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - b.h - r, width: r * 2, height: r * 2)), with: .color(.white))
        }

        weatherFront(g, night)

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
            c.draw(c.resolve(Text("WIN · \(e.park.abbr) \(e.g.us), \(e.park.rival) \(e.g.them)").font(.system(size: 9 * u, weight: .semibold)).foregroundStyle(.white)), at: CGPoint(x: W / 2, y: H * 0.71), anchor: .center)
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
        if e.loseShow { panel("FINAL", "\(e.park.rival) \(e.g.them), \(e.park.abbr) \(e.g.us)", "Tough loss. Tap for menu."); return }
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
        if e.egg?.type == "raindelay" { pill("Tap to play through the rain", H * 0.9, bg: gold.opacity(0.95), fg: navy, fs: 8.5 * u); return }
        if let b = e.banner { pill(b.text, H * 0.9, bg: Color(red: 0.04, green: 0.08, blue: 0.16, opacity: 0.85), fg: .white, fs: 9 * u) }
        else if e.takeover == nil && e.flash <= 0 && !e.g.final && e.ball?.kind != .hr && e.cam.vw > 200 {
            // quiet hint, no box
        } else if e.flash > 0 && e.ball?.kind != .hr && ShotMode.scene == nil {
            pill("Tap to continue", H * 0.9, bg: gold.opacity(0.95), fg: navy, fs: 8.5 * u)
        }
    }
}


// MARK: - Easter egg drawing
extension Painter {
    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    func dot(_ g: GraphicsContext, _ x: Double, _ y: Double, _ r: Double, _ c: Color) {
        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(c))
    }

    /// The two clock boards. In LA they're the hexagons; elsewhere each park's own
    /// scoreboard panels. Board content is drawn in LA's board coordinates and
    /// scaled into the park's panel, so every egg and celebration works anywhere.
    func boardSpace(_ g: GraphicsContext, _ i: Int) -> (GraphicsContext, Path) {
        let cx = i == 0 ? 56.0 : 152.0
        guard L.slots.count == 2 else { return (g, poly(inset(i == 0 ? hexL : hexR, left: i == 0))) }
        let r = L.slots[i], s = min(Double(r.width) / 64, Double(r.height) / 24)
        var c = g
        c.translateBy(x: r.midX, y: r.midY); c.scaleBy(x: s, y: s); c.translateBy(x: -cx, y: -76)
        let w = Double(r.width) / s, hh = Double(r.height) / s
        let rect = Path(CGRect(x: cx - w / 2, y: 76 - hh / 2, width: w, height: hh))
        c.clip(to: rect)
        return (c, rect)
    }

    func boardText(_ g: GraphicsContext, _ h: Path, _ cx: Double, _ txt: String, _ on: Bool, accent: Color? = nil, size: Double = 15) {
        g.fill(h, with: .color(on ? gold : (accent ?? hex("#0a224a"))))
        text(g, txt, cx, 77, maxW: 56, size: size, color: on ? navy : .white)
    }
    func boardMeter(_ g: GraphicsContext, _ h: Path, _ cx: Double, _ lv: Double, _ full: Bool) {
        g.fill(h, with: .color(hex("#0a224a")))
        for i in 0..<8 {
            let lit = Double(i) / 8 < lv
            let c: Color = lit ? (i > 5 ? hex("#ff4a4a") : i > 3 ? gold : hex("#4cd964")) : .white.opacity(0.12)
            g.fill(Path(CGRect(x: cx - 26 + Double(i) * 6.6, y: 70, width: 5.2, height: 14)), with: .color(c))
        }
        if full { text(g, "LOUDER!", cx, 77, maxW: 50, size: 9) }
    }
    func boardPic(_ g: GraphicsContext, _ h: Path, _ cx: Double, _ who: String, _ t: Double) {
        var c = g; c.clip(to: h)
        c.fill(Path(CGRect(x: cx - 40, y: 60, width: 80, height: 32)), with: .linearGradient(Gradient(colors: [hex("#2a3b5c"), hex("#101a2c")]), startPoint: pt(0, 64), endPoint: pt(0, 88)))
        c.fill(Path(CGRect(x: cx - 40, y: 60, width: 80, height: 32)), with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.94, blue: 0.78, opacity: 0.35), .clear]), center: pt(cx, 74), startRadius: 1, endRadius: 22))
        let skin = hex("#d9a77f")
        switch who {
        case "him":
            c.fill(Path(roundedRect: CGRect(x: cx - 6, y: 72, width: 8, height: 9), cornerRadius: 2), with: .color(hex("#1e50a0")))
            c.fill(Path(CGRect(x: cx - 6, y: 80, width: 10, height: 3)), with: .color(hex("#2a2a2e")))
            c.fill(Path(CGRect(x: cx + 2, y: 80, width: 3, height: 7)), with: .color(hex("#2a2a2e")))
            dot(c, cx - 2, 68.5, 3.2, skin)
            var hair = Path(); hair.addArc(center: pt(cx - 2, 67.5), radius: 3.2, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false); c.fill(hair, with: .color(hex("#3b2a1e")))
            var arm = Path(); arm.move(to: pt(cx, 74)); arm.addLine(to: pt(cx + 7, 73)); c.stroke(arm, with: .color(hex("#1e50a0")), lineWidth: 1.6)
            c.fill(Path(CGRect(x: cx + 6.5, y: 71.3, width: 3, height: 2.4)), with: .color(hex("#7a1f2b")))
            if Int(t * 4) % 2 == 0 { dot(c, cx + 8, 71, 0.8, .white) }
        case "her":
            var dress = Path(); dress.move(to: pt(cx - 5, 72)); dress.addLine(to: pt(cx + 5, 72)); dress.addLine(to: pt(cx + 7, 88)); dress.addLine(to: pt(cx - 7, 88)); dress.closeSubpath()
            c.fill(dress, with: .color(hex("#e8eaf0")))
            dot(c, cx, 67, 3.2, skin)
            var hair = Path(); hair.addArc(center: pt(cx, 66), radius: 3.6, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false); c.fill(hair, with: .color(hex("#5a3a22")))
            c.fill(Path(CGRect(x: cx - 3.6, y: 66, width: 1.6, height: 6)), with: .color(hex("#5a3a22"))); c.fill(Path(CGRect(x: cx + 2, y: 66, width: 1.6, height: 6)), with: .color(hex("#5a3a22")))
            dot(c, cx - 2.4, 69, 1.1, skin); dot(c, cx + 2.4, 69, 1.1, skin)
            for i in 0..<3 {
                let hx = cx + 9 + Double(i) * 3, hy = 70 - (t * 6 + Double(i) * 3).truncatingRemainder(dividingBy: 10)
                dot(c, hx - 0.6, hy, 0.8, Color(red: 1, green: 0.47, blue: 0.63, opacity: 0.9)); dot(c, hx + 0.6, hy, 0.8, Color(red: 1, green: 0.47, blue: 0.63, opacity: 0.9))
            }
        default: // fan
            c.fill(Path(CGRect(x: cx - 40, y: 82, width: 80, height: 10)), with: .color(hex("#e8c46a")))
            c.fill(Path(roundedRect: CGRect(x: cx - 4, y: 72, width: 8, height: 10), cornerRadius: 2), with: .color(hex("#1e50a0")))
            dot(c, cx, 68, 3, skin)
            var cap = Path(); cap.addArc(center: pt(cx, 67.3), radius: 3.2, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false); c.fill(cap, with: .color(capBlue))
            var arm = Path(); arm.move(to: pt(cx + 3, 73)); arm.addLine(to: pt(cx + 6, 66)); c.stroke(arm, with: .color(skin), lineWidth: 1.4)
            dot(c, cx + 6.3, 64.8, 1.5, .white)
            for (dx, dy) in [(-14.0, 80.0), (-9, 79), (10, 79), (15, 80)] { dot(c, cx + dx, dy - 3, 2.4, hex("#b0b6c4")) }
        }
        dot(c, cx - 22, 67, 1.1, hex("#ff3b30"))
        c.draw(c.resolve(Text("LIVE").font(.system(size: 3.2, weight: .semibold)).foregroundStyle(.white)), at: pt(cx - 20, 67.2), anchor: .leading)
    }
    func capBoard(_ g: GraphicsContext, _ h: Path, _ cx: Double, _ E: Egg) {
        g.fill(h, with: .color(hex("#0a224a")))
        let (p, anim) = e.capPositions(E)
        func X(_ slot: Int) -> Double { cx - 17 + Double(slot) * 17 }
        for cap in 0..<3 {
            let s = p.firstIndex(of: cap)!; var x = X(s), y = 79.0
            if let a = anim {
                let sa = p.firstIndex(of: a.sw.0)!, sb = p.firstIndex(of: a.sw.1)!
                if cap == a.sw.0 { x = lerp(X(sa), X(sb), ease(a.f)); y -= sin(a.f * .pi) * 4 }
                if cap == a.sw.1 { x = lerp(X(sb), X(sa), ease(a.f)); y += sin(a.f * .pi) * 2 }
            }
            let lift = (E.t < 1.2 && cap == E.ballCap) || (E.res != nil && (cap == E.ballCap || cap == E.pick)) ? 6.0 : 0
            if cap == E.ballCap && (lift > 0 || E.t < 1.2) {
                dot(g, x, 82, 2.2, .white)
                var st = Path(); st.addArc(center: pt(x - 1.2, 82), radius: 1.4, startAngle: .radians(-0.8), endAngle: .radians(0.8), clockwise: false)
                g.stroke(st, with: .color(hex("#c8102e")), lineWidth: 0.35)
            }
            var dome = Path(); dome.addArc(center: pt(x, y - lift), radius: 6, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            g.fill(dome, with: .color(hex("#2f6fd0")))
            g.fill(Path(CGRect(x: x - 1, y: y - lift - 0.4, width: 9, height: 1.6)), with: .color(hex("#2f6fd0")))
            g.fill(Path(CGRect(x: x - 0.6, y: y - lift - 6.5, width: 1.2, height: 1)), with: .color(.white))
        }
    }

    /// Draws an egg's scoreboard. Returns false when the egg doesn't use the boards.
    func eggBoard(_ g: GraphicsContext, _ E: Egg, _ i: Int, _ h: Path, _ cx: Double) -> Bool {
        let blink2 = Int(E.t * 2) % 2 == 0, blink3 = Int(E.t * 3) % 2 == 0
        let pink = hex("#c8326e")
        switch E.type {
        case "runner": boardText(g, h, cx, i == 1 ? "THE FIELD" : "STAY OFF", blink2)
        case "stretch": boardText(g, h, cx, i == 1 ? "STRETCH" : "7TH INNING", false)
        case "fancatch": if i == 1 { boardText(g, h, cx, "NICE GRAB!", blink3) } else { boardPic(g, h, cx, "fan", E.t) }
        case "proposal":
            let ph = E.t < 3.4 ? 0 : E.t < 6.8 ? 1 : 2
            if ph == 0 { boardText(g, h, cx, i == 1 ? "MARRY ME?" : "WILL YOU", false, accent: pink) }
            else if ph == 1 { boardPic(g, h, cx, i == 1 ? "her" : "him", E.t) }
            else { boardText(g, h, cx, i == 1 ? "YES!" : "SHE SAID", blink3, accent: pink) }
        case "birthday": boardText(g, h, cx, i == 1 ? "BIRTHDAY" : "HAPPY", blink3)
        case "july4": boardText(g, h, cx, i == 1 ? "4TH!" : "HAPPY", blink3, accent: hex("#b22234"))
        case "opening": boardText(g, h, cx, i == 1 ? "DAY" : "OPENING", blink3)
        case "raindelay": boardText(g, h, cx, i == 1 ? "DELAY" : "RAIN", false)
        case "noise":
            let lv = E.t < 2.4 ? 0 : clamp((E.t - 2.4) / 4)
            if E.t < 2.4 { boardText(g, h, cx, i == 1 ? "NOISE!" : "MAKE SOME", blink3) } else { boardMeter(g, h, cx, clamp(lv * 2 - Double(i)), lv >= 1) }
        case "capshuffle":
            if i == 0 { capBoard(g, h, cx, E) } else {
                let sw = E.t - 1.8
                let cd = sw - Double(E.swaps.count) * 0.55
                if E.res == nil && cd >= 0 { boardText(g, h, cx, "\(max(1, 3 - Int(cd)))", false, size: 26) }
                else {
                    let msg = E.res != nil ? "THERE IT IS!" : E.t < 1.8 ? "WATCH" : "SHUFFLE"
                    boardText(g, h, cx, msg, E.res != nil && blink3)
                }
            }
        default: return false
        }
        return true
    }

    func skyEggs(_ g: GraphicsContext, _ night: Bool) {
        let w = e.effWeather
        if ["clouds", "rain", "storm", "windy"].contains(w) {
            let dark = w == "rain" ? 0.16 : w == "storm" ? 0.26 : 0
            if dark > 0 { g.fill(Path(CGRect(x: 0, y: -60, width: 208, height: 308)), with: .color(Color(red: 0.08, green: 0.1, blue: 0.16, opacity: dark))) }
            let sp = w == "windy" ? 9.0 : 2.5
            let cc: Color = night ? Color(red: 0.27, green: 0.31, blue: 0.39, opacity: 0.75) : (w == "clouds" || w == "windy") ? Color(red: 0.92, green: 0.93, blue: 0.96, opacity: 0.85) : Color(red: 0.59, green: 0.62, blue: 0.67, opacity: 0.9)
            for (i, c) in [(20.0, 10.0, 22.0), (90, -10, 28), (160, 18, 24), (60, 40, 16), (190, -30, 20)].enumerated() {
                let xx = (c.0 + e.now * sp * (1 + Double(i) * 0.15)).truncatingRemainder(dividingBy: 260) - 30, y = c.1, r = c.2
                g.fill(Path(ellipseIn: CGRect(x: xx - r * 1.5, y: y - r * 0.45, width: r * 3, height: r * 0.9)), with: .color(cc))
                g.fill(Path(ellipseIn: CGRect(x: xx + r * 0.6 - r * 0.9, y: y - r * 0.2 - r * 0.4, width: r * 1.8, height: r * 0.8)), with: .color(cc))
            }
        }
        if let E = e.egg, E.type == "blimp" {
            let x = 230 - E.t * 14, y = 30.0
            var line = Path(); line.move(to: pt(x + 14, y + 1)); line.addLine(to: pt(x + 20, y + 1)); g.stroke(line, with: .color(.gray), lineWidth: 0.3)
            g.fill(Path(CGRect(x: x + 20, y: y - 3.5, width: 62, height: 7)), with: .color(.white))
            g.stroke(Path(CGRect(x: x + 20, y: y - 3.5, width: 62, height: 7)), with: .color(hex("#123e7a")), lineWidth: 0.5)
            text(g, E.msg, x + 51, y + 0.2, maxW: 58, size: 4.6, color: hex("#123e7a"))
            g.fill(Path(ellipseIn: CGRect(x: x - 14, y: y - 5.6, width: 28, height: 11.2)), with: .linearGradient(Gradient(colors: [hex("#f4f6fa"), hex("#aeb6c6")]), startPoint: pt(0, y - 6), endPoint: pt(0, y + 6)))
            var fin = Path(); fin.move(to: pt(x + 11, y)); fin.addLine(to: pt(x + 16, y - 5)); fin.addLine(to: pt(x + 16, y + 5)); fin.closeSubpath()
            g.fill(fin, with: .color(hex("#123e7a"))); g.fill(Path(CGRect(x: x - 3, y: y + 5, width: 6, height: 2)), with: .color(hex("#123e7a")))
            g.fill(Path(CGRect(x: x - 9, y: y - 1, width: 14, height: 2)), with: .color(gold))
            if night && Int(e.now * 2) % 2 == 0 { dot(g, x - 14, y, 0.8, hex("#ff3b30")) }
        }
        // Flags on the light towers wave with the wind (LA's towers).
        let wind = w == "windy" ? 1.0 : w == "storm" ? 0.8 : 0.25
        for (x, y) in (e.g.park == "la" ? [(56.0, 11.0), (152.0, 11.0)] : []) {
            var pole = Path(); pole.move(to: pt(x, y)); pole.addLine(to: pt(x, y - 7)); g.stroke(pole, with: .color(Color(white: 0.87)), lineWidth: 0.4)
            var flag = Path(); flag.move(to: pt(x, y - 7))
            for i in 0...6 { flag.addLine(to: pt(x - Double(i) * 1.3, y - 7 + sin(e.now * (6 + wind * 8) - Double(i) * 0.9) * wind * 0.9)) }
            for i in stride(from: 6, through: 0, by: -1) { flag.addLine(to: pt(x - Double(i) * 1.3, y - 4 + sin(e.now * (6 + wind * 8) - Double(i) * 0.9) * wind * 0.9)) }
            flag.closeSubpath(); g.fill(flag, with: .color(capBlue))
        }
    }

    func crowdEggs(_ g: GraphicsContext) {
        guard let E = e.egg else { return }
        switch E.type {
        case "wave":
            let crest = -12 + E.t * 30
            for c in crowd {
                let d = c.x - crest, a = exp(-(d * d) / 60); if a < 0.05 { continue }
                g.fill(Path(CGRect(x: c.x - 0.6, y: c.y - 0.6 - a * 4, width: 1.2, height: 1.2)), with: .color(c.c))
                if c.arm || a > 0.4 { g.fill(Path(CGRect(x: c.x - 0.2, y: c.y - 2.6 - a * 4, width: 0.4, height: 2)), with: .color(hex("#f0c8a0"))) }
            }
        case "stretch":
            for c in crowd { let o = -1.2 - sin(e.now * 2 + c.x * 0.08) * 0.4; g.fill(Path(CGRect(x: c.x - 0.5 + sin(e.now * 2 + c.ph) * 0.3, y: c.y - 0.5 + o, width: 1, height: 1)), with: .color(c.c)) }
        case "beach":
            if !E.grab { for c in crowd { let d = abs(c.x - E.bx); if d > 9 { continue }; let a = 1 - d / 9; g.fill(Path(CGRect(x: c.x - 0.15, y: c.y - 1.9 - a * 1.5, width: 0.3, height: 1.4)), with: .color(c.c)) } }
            if E.guardOn {
                g.fill(Path(CGRect(x: E.guardX - 1.3, y: 101.5, width: 2.6, height: 4)), with: .color(gold)); dot(g, E.guardX, 100.6, 1.1, hex("#dcac84"))
                g.fill(Path(CGRect(x: E.guardX - 1.2, y: 99.4, width: 2.4, height: 0.6)), with: .color(hex("#222222")))
            }
            let r = 3.3
            g.fill(Path(ellipseIn: CGRect(x: E.bx - r, y: 103.2, width: r * 2, height: 1.6)), with: .color(.black.opacity(0.25)))
            for (i, col) in ["#ff3b30", "#ffffff", "#1e50a0", "#f2c230"].enumerated() {
                var w = Path(); w.move(to: pt(E.bx, E.by))
                w.addArc(center: pt(E.bx, E.by), radius: r, startAngle: .radians(Double(i) * .pi / 2 + E.t * 3), endAngle: .radians(Double(i + 1) * .pi / 2 + E.t * 3), clockwise: false)
                w.closeSubpath(); g.fill(w, with: .color(hex(col)))
            }
            g.stroke(Path(ellipseIn: CGRect(x: E.bx - r, y: E.by - r, width: r * 2, height: r * 2)), with: .color(.black.opacity(0.35)), lineWidth: 0.3)
        case "fancatch":
            let x = 10.0, y = 104.0
            for c in crowd { if abs(c.x - x) > 14 { continue }; g.fill(Path(CGRect(x: c.x - 0.5, y: c.y - 1.4, width: 1, height: 1)), with: .color(c.c)); if c.arm { g.fill(Path(CGRect(x: c.x - 0.15, y: c.y - 2.8, width: 0.3, height: 1.2)), with: .color(c.c)) } }
            g.fill(Path(CGRect(x: x - 1.4, y: y - 3, width: 2.8, height: 4)), with: .color(hex("#1e50a0"))); dot(g, x, y - 4.2, 1.2, hex("#dcac84"))
            var arm = Path(); arm.move(to: pt(x + 1, y - 2.5)); arm.addLine(to: pt(x + 2.2, y - 6.5)); g.stroke(arm, with: .color(hex("#dcac84")), lineWidth: 0.6)
            dot(g, x + 2.3, y - 7.2, 0.9, .white)
        default: break
        }
    }

    func fieldEggs(_ g: GraphicsContext) {
        let t = e.now
        if e.tarp > 0 {
            let k = ease(e.tarp)
            let tarp = poly([P(x: 104, y: 246), P(x: lerp(104, 162, k), y: lerp(246, 190, k)), P(x: 104, y: lerp(246, 140, k)), P(x: lerp(104, 46, k), y: lerp(246, 190, k))])
            g.fill(tarp, with: .color(Color(red: 0.16, green: 0.27, blue: 0.55, opacity: 0.95)))
            var seams = Path()
            for i in 1..<5 {
                let f = Double(i) / 5
                seams.move(to: pt(lerp(46, 104, f) * k + 104 * (1 - k), lerp(190, 140, f) * k + 246 * (1 - k)))
                seams.addLine(to: pt(lerp(104, 162, f) * k + 104 * (1 - k), lerp(246, 190, f) * k + 246 * (1 - k)))
            }
            g.stroke(seams, with: .color(.white.opacity(0.25)), lineWidth: 0.4)
            if e.tarp < 1 { for i in 0..<4 { player(g, lerp(60, 148, Double(i) / 3), 200 - e.tarp * 20 + Double(i % 2) * 4, hex("#3a4a6a"), hex("#222222"), 0.7, stride: sin(t * 12 + Double(i)) * 1.2) } }
        }
        if let bt = e.barrel {
            let k = min(1, bt / 0.9), x = lerp(97, 74, k), y = lerp(214, 200, k) - sin(k * .pi) * 10
            var c = g; c.translateBy(x: x, y: y); c.rotate(by: .radians(bt < 0.9 ? bt * 22 : 1.2))
            var b = Path(); b.move(to: pt(-3.2, 0)); b.addLine(to: pt(3.2, 0))
            c.stroke(b, with: .color(hex("#c9a06a")), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        if let E = e.egg, E.type == "runner" {
            let T = 6.4
            if E.t < T + 2 { player(g, E.fan.x, E.fan.y - 9, hex("#1e50a0"), hex("#1e50a0"), 0.8, stride: E.t < T ? sin(t * 15) * 1.4 : 0) }
            else {
                var c = g; c.translateBy(x: E.fan.x, y: E.fan.y - 5)
                c.fill(Path(roundedRect: CGRect(x: -4, y: -1.4, width: 7, height: 2.8), cornerRadius: 1), with: .color(hex("#1e50a0")))
                dot(c, 4.2, 0, 1.4, hex("#dcac84"))
                var legs = Path(); legs.move(to: pt(-4, 0)); legs.addLine(to: pt(-6.5, sin(t * 14) * 1.5)); legs.move(to: pt(-4, 0)); legs.addLine(to: pt(-6.5, -sin(t * 14) * 1.5))
                c.stroke(legs, with: .color(hex("#1e50a0")), lineWidth: 0.9)
            }
            for (i, gd) in E.guards.enumerated() { player(g, gd.x, gd.y - 9, gold, hex("#222222"), 0.8, stride: E.guardMv[i] ? sin(t * 14) * 1.3 : 0) }
            if E.t > T && E.t < T + 2 { for i in 0..<6 { dot(g, E.fan.x + sin(Double(i) * 2.1 + t * 5) * 4, E.fan.y + 1 + cos(Double(i) * 1.7) * 1.2, 1.2, Color(red: 0.78, green: 0.7, blue: 0.55, opacity: 0.5)) } }
        }
    }

    func weatherFront(_ g: GraphicsContext, _ night: Bool) {
        if !e.rain.isEmpty {
            var p = Path(); for r in e.rain { p.move(to: pt(r.x, r.y)); p.addLine(to: pt(r.x + 1.2, r.y - 5)) }
            g.stroke(p, with: .color(night ? Color(red: 0.75, green: 0.82, blue: 0.94, opacity: 0.45) : Color(red: 0.86, green: 0.9, blue: 0.96, opacity: 0.6)), lineWidth: 0.35)
        }
        for s in e.snow { dot(g, s.x, s.y, 0.6, .white.opacity(0.9)) }
        if e.effWeather == "fog" {
            let top = night ? Color(red: 0.63, green: 0.67, blue: 0.75, opacity: 0.55) : Color(red: 0.92, green: 0.93, blue: 0.95, opacity: 0.7)
            g.fill(Path(CGRect(x: 0, y: -60, width: 208, height: 308)), with: .linearGradient(Gradient(colors: [top, top.opacity(0.6), Color(red: 0.92, green: 0.93, blue: 0.95, opacity: 0.12)]), startPoint: pt(0, -60), endPoint: pt(0, 248)))
        }
        if e.holiday == "opening" || e.holiday == "july4" {
            for x in stride(from: 1.0, to: 206, by: 10) where !(x > 56 && x < 146) {
                for (i, c) in ["#b22234", "#ffffff", "#16427e"].enumerated() {
                    var b = Path(); let r = 4.2 - Double(i) * 1.3
                    b.addArc(center: pt(x + 4.5, 101), radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                    g.fill(b, with: .color(hex(c)))
                }
            }
        }
    }
}


// MARK: - Batter swing
/// A real swing, seen from behind the plate: load with the bat up over the
/// back shoulder, stride, hands drop and the barrel whips around through the
/// zone (level across the plate at contact), extends toward the pitcher, then
/// wraps up over the front shoulder. The bat is a 3D stick projected to the
/// screen, so it foreshortens as it points at the pitcher.
private struct SwingKey { let s, yaw, elev, hx, hh, hd: Double }
private let swingKeys: [SwingKey] = [
    SwingKey(s: 0.00, yaw: 200, elev: 50, hx: 1.0, hh: 11.0, hd: 1.4),   // load: bat up and back over the head
    SwingKey(s: 0.18, yaw: 265, elev: 12, hx: 1.8, hh: 9.2, hd: 1.2),    // launch: hands drop, barrel lags behind
    SwingKey(s: 0.40, yaw: 360, elev: -3, hx: 3.6, hh: 7.0, hd: -0.2),   // contact: level across the plate
    SwingKey(s: 0.60, yaw: 430, elev: 6, hx: 4.4, hh: 7.6, hd: -2.4),    // extension toward the pitcher
    SwingKey(s: 1.00, yaw: 545, elev: 45, hx: 0.6, hh: 11.6, hd: -1.2)]  // follow-through over the front shoulder

private func swingPose(_ s: Double) -> SwingKey {
    let s = clamp(s)
    var i = 0; while i < swingKeys.count - 2 && s > swingKeys[i + 1].s { i += 1 }
    let a = swingKeys[i], b = swingKeys[i + 1], f = ease(clamp((s - a.s) / (b.s - a.s)))
    return SwingKey(s: s, yaw: lerp(a.yaw, b.yaw, f), elev: lerp(a.elev, b.elev, f), hx: lerp(a.hx, b.hx, f), hh: lerp(a.hh, b.hh, f), hd: lerp(a.hd, b.hd, f))
}

extension Painter {
    func hitter(_ g: GraphicsContext, _ x: Double, _ y: Double, _ body: Color, _ cap: Color, _ sc: Double, s: Double,
                num: String, trim: Color, sock: Color, shade: Color, pin: Bool = false) {
        // Stride: front foot lifts and plants as the swing starts.
        let stride = s <= 0 ? 0 : s < 0.25 ? -sin(s / 0.25 * .pi) * 1.2 : 0.5
        let lean = s <= 0 ? 0 : s < 0.4 ? s / 0.4 * 0.8 : 0.8 - (s - 0.4) * 0.5
        player(g, x + lean, y, body, cap, sc, stride: stride, num: num, trim: trim, sock: sock, shade: shade, arms: false, pin: pin)
        func screen(_ hx: Double, _ hh: Double, _ hd: Double) -> CGPoint {
            CGPoint(x: x + lean + hx * sc, y: y + 10 * sc - hh * sc + hd * 0.45 * sc)
        }
        func bat(_ k: SwingKey, _ alpha: Double) {
            let L = 11.0, yaw = k.yaw * .pi / 180, el = k.elev * .pi / 180
            let bx = L * cos(el) * cos(yaw), bd = L * cos(el) * sin(yaw), bh = L * sin(el)
            let h0 = screen(k.hx, k.hh, k.hd)
            let tip = CGPoint(x: h0.x + bx * sc, y: h0.y - (bh + bd * 0.45) * sc)
            let mid = CGPoint(x: h0.x + (tip.x - h0.x) * 0.45, y: h0.y + (tip.y - h0.y) * 0.45)
            var handle = Path(); handle.move(to: h0); handle.addLine(to: mid)
            var barrel = Path(); barrel.move(to: mid); barrel.addLine(to: tip)
            var c = g; c.opacity = alpha
            c.stroke(handle, with: .color(hex("#b8905a")), style: StrokeStyle(lineWidth: 0.75 * sc, lineCap: .round))
            c.stroke(barrel, with: .color(hex("#c9a06a")), style: StrokeStyle(lineWidth: 1.35 * sc, lineCap: .round))
            c.fill(Path(ellipseIn: CGRect(x: h0.x - 0.6 * sc, y: h0.y - 0.6 * sc, width: 1.2 * sc, height: 1.2 * sc)), with: .color(capBlue))
        }
        let k = swingPose(s)
        // Motion blur through the zone
        if s > 0.12 && s < 0.75 {
            bat(swingPose(s - 0.10), 0.18)
            bat(swingPose(s - 0.05), 0.35)
        }
        // Arms from both shoulders to the hands
        let hands = screen(k.hx, k.hh, k.hd)
        var arms = Path()
        arms.move(to: CGPoint(x: x + lean - 1.6 * sc, y: y + 0.2 * sc)); arms.addLine(to: hands)
        arms.move(to: CGPoint(x: x + lean + 1.6 * sc, y: y - 0.2 * sc)); arms.addLine(to: hands)
        g.stroke(arms, with: .color(body), style: StrokeStyle(lineWidth: 1 * sc, lineCap: .round, lineJoin: .round))
        bat(k, 1)
    }
}


// MARK: - Park home-run effects
extension Painter {
    func parkFX(_ g: GraphicsContext, _ night: Bool) {
        let t = e.now
        switch e.g.park {
        case "sf":
            // Boats in the water beyond right field; on a splash homer they race to the ball.
            let homes: [(Double, Double)] = [(150, 99), (168, 101), (188, 98)]
            let cols = ["#e64b3c", "#f2c230", "#3aa0e6"].map(hex)
            for (i, h0) in homes.enumerated() {
                var x = h0.0 + sin(t * 0.4 + Double(i)) * 2, y = h0.1 + sin(t * 1.3 + Double(i) * 2) * 0.3
                if let sp = e.splash { let k = min(1, sp.t / 2.5); x = lerp(x, sp.x + Double(i - 1) * 4, ease(k)); y = lerp(y, 98.5, ease(k)) }
                g.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 0.8, width: 6, height: 1.6)), with: .color(cols[i]))
                g.fill(Path(ellipseIn: CGRect(x: x - 0.6, y: y - 1.8, width: 1.2, height: 1.2)), with: .color(hex("#f0c8a0")))
            }
            if let sp = e.splash {
                let k = sp.t, x = sp.x, y = 98.0
                for j in 0..<14 {
                    let a = Double(j) / 14 * .pi, v = 9 + Double(j % 3) * 3
                    let px = x + cos(a) * v * k * 0.5, py = y - sin(a) * v * k + 12 * k * k
                    if py < y + 1 { g.fill(Path(ellipseIn: CGRect(x: px - 0.5, y: py - 0.5, width: 1, height: 1)), with: .color(.white.opacity(max(0, 1 - k / 1.2)))) }
                }
                let r = 2 + k * 6
                g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.25, width: r * 2, height: r * 0.5)), with: .color(.white.opacity(max(0, 0.8 - k / 3))), lineWidth: 0.4)
            }
        case "nyb":
            // The elevated train crossing beyond right field.
            if e.trainX > -70 {
                var c = g; c.clip(to: Path(CGRect(x: 150, y: 50, width: 58, height: 30)))
                for car in 0..<3 {
                    let x = e.trainX + Double(car) * 17
                    c.fill(Path(roundedRect: CGRect(x: x, y: 64, width: 16, height: 8), cornerRadius: 1), with: .color(night ? hex("#8a929e") : hex("#c9ced6")))
                    for w in 0..<3 { c.fill(Path(CGRect(x: x + 1.5 + Double(w) * 5, y: 66, width: 3, height: 2.6)), with: .color(night ? hex("#ffe9a0") : hex("#2e3440"))) }
                }
                if e.trainHorn && night { c.fill(Path(ellipseIn: CGRect(x: e.trainX - 2, y: 66.5, width: 3, height: 3)), with: .color(.white)) }
            }
        case "chi":
            // Pennants above the scoreboard; they snap in the wind on a homer.
            let amp = e.flash > 0 || e.fountainT > 0 ? 1.2 : 0.25
            for i in 0..<7 {
                let x = 68.0 + Double(i) * 12
                var pole = Path(); pole.move(to: pt(x, 40)); pole.addLine(to: pt(x, 27)); g.stroke(pole, with: .color(Color(white: 0.87)), lineWidth: 0.35)
                var f = Path(); f.move(to: pt(x, 27))
                f.addLine(to: pt(x + 6.5, 29.5 + sin(t * 8 + Double(i)) * amp)); f.addLine(to: pt(x, 32)); f.closeSubpath()
                g.fill(f, with: .color([hex("#0e3386"), hex("#cc3433"), .white][i % 3]))
            }
        case "den":
            // The centre-field waterfall becomes a fountain on a homer.
            if e.fountainT > 0 || (e.g.mode == "derby" && e.derby.celebrate) {
                let I = min(1, max(e.fountainT, 1) / 1.5)
                for j in 0..<40 {
                    let ph = (t * 1.6 + Double(j) * 0.137).truncatingRemainder(dividingBy: 1)
                    let spread = (Double(j % 9) - 4) * 2.2
                    let x = 124 + spread * ph, y = 93 - 34 * ph * (1.6 - ph) * 1.4 * I
                    g.fill(Path(ellipseIn: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2)), with: .color(Color(red: 0.75, green: 0.9, blue: 1, opacity: 0.85 * (1 - ph * 0.6))))
                }
            }
        default: break
        }
    }
}


extension Painter {
    func speech(_ g: GraphicsContext, _ x: Double, _ y: Double, _ t: String) {
        let r = g.resolve(Text(t).font(.system(size: 4.2, weight: .bold)).foregroundStyle(Color(white: 0.07)))
        let m = r.measure(in: CGSize(width: 200, height: 20))
        let w = Double(m.width) + 6, h = 8.0
        let box = CGRect(x: x - w / 2, y: y - h, width: w, height: h)
        var tail = Path(); tail.move(to: CGPoint(x: x - 2, y: y - 0.3)); tail.addLine(to: CGPoint(x: x + 1, y: y + 3.4)); tail.addLine(to: CGPoint(x: x + 2.5, y: y - 0.3)); tail.closeSubpath()
        g.fill(Path(roundedRect: box, cornerRadius: 3), with: .color(.white)); g.fill(tail, with: .color(.white))
        g.stroke(Path(roundedRect: box, cornerRadius: 3), with: .color(Color(white: 0.07)), lineWidth: 0.5)
        g.draw(r, at: CGPoint(x: x, y: y - h / 2), anchor: .center)
    }
}
