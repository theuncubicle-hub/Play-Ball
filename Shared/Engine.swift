import Foundation
import CoreGraphics

struct P { var x: Double; var y: Double; init(x: Double, y: Double) { self.x = x; self.y = y } }

// The ballgame, ported from the playable demo. World units: the park is
// 208 wide; y runs from -60 (top of the sky) to 248 (behind home plate).

@inline(__always) func rnd() -> Double { Double.random(in: 0..<1) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func clamp(_ v: Double, _ a: Double = 0, _ b: Double = 1) -> Double { max(a, min(b, v)) }
@inline(__always) func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }

struct Batter { let num: Int; let name: String; let style: String; let off: Double; let w: Double; let pow: Double }

enum World {
    static let W = 208.0, H = 248.0, OY = 60.0
    static let bases: [P] = [P(x: 104, y: 232), P(x: 146, y: 190), P(x: 104, y: 154), P(x: 62, y: 190)]   // first and third sit on the foul lines
    static let field: [String: P] = [
        "1b": P(x: 148, y: 180), "2b": P(x: 126, y: 165), "ss": P(x: 82, y: 165), "3b": P(x: 60, y: 180),
        "lf": P(x: 46, y: 138), "cf": P(x: 104, y: 130), "rf": P(x: 162, y: 138)]
    static let fielderKeys = ["1b", "2b", "ss", "3b", "lf", "cf", "rf"]
    static let lineup: [Batter] = [
        Batter(num: 3, name: "Bartlett", style: "Contact", off: 0, w: 0.075, pow: 0.35),
        Batter(num: 8, name: "Valencia", style: "Oppo", off: 0.03, w: 0.06, pow: 0.5),
        Batter(num: 5, name: "Castillo", style: "Pull", off: -0.028, w: 0.05, pow: 0.8),
        Batter(num: 44, name: "Brandt", style: "Power", off: -0.012, w: 0.04, pow: 1),
        Batter(num: 13, name: "Nakamura", style: "Pull", off: -0.032, w: 0.055, pow: 0.65),
        Batter(num: 31, name: "Delgado", style: "Oppo", off: 0.026, w: 0.06, pow: 0.55),
        Batter(num: 9, name: "Hayes", style: "Contact", off: 0.008, w: 0.08, pow: 0.3),
        Batter(num: 18, name: "Moreno", style: "Power", off: -0.018, w: 0.042, pow: 0.9),
        Batter(num: 2, name: "Whitlock", style: "Contact", off: 0.012, w: 0.085, pow: 0.25)]
    /// Every team has its own roster. Batting profiles (contact / power / timing)
    /// follow the slot in the order, so every team plays fair; names and numbers
    /// belong to the team.
    static let rosters: [String: [(Int, String)]] = [
        "la":  [(3, "Bartlett"), (8, "Valencia"), (5, "Castillo"), (44, "Brandt"), (13, "Nakamura"), (31, "Delgado"), (9, "Hayes"), (18, "Moreno"), (2, "Whitlock")],
        "sf":  [(7, "Kessler"), (15, "Ruiz"), (23, "Navarro"), (28, "Okafor"), (11, "Bauer"), (6, "Lindqvist"), (1, "Tamura"), (30, "Fontaine"), (4, "Grady")],
        "nyb": [(2, "Callahan"), (12, "Reyes"), (24, "Marchetti"), (99, "Holloway"), (17, "Kowalski"), (6, "Dorsey"), (55, "Abernathy"), (26, "Santana"), (11, "Pike")],
        "bos": [(16, "Doyle"), (2, "Medeiros"), (19, "Sullivan"), (34, "Ortega"), (28, "Fitzgerald"), (5, "Brennan"), (11, "Pacheco"), (44, "Lynch"), (3, "Haskins")],
        "chi": [(9, "Novak"), (2, "Ramos"), (18, "Kaminski"), (41, "Bishop"), (23, "Whitfield"), (6, "Lopez"), (12, "O'Hare"), (27, "Dunleavy"), (4, "Cruz")],
        "atl": [(1, "Wilkerson"), (13, "Dawson"), (22, "Ellison"), (8, "Patterson"), (5, "Okoye"), (17, "Harmon"), (10, "Castellanos"), (24, "Brooks"), (3, "Tate")],
        "den": [(28, "Haverty"), (12, "Archuleta"), (19, "Lindgren"), (7, "Simmerman"), (9, "Bustamante"), (2, "Rourke"), (14, "Yazzie"), (21, "Cordova"), (6, "Wheeler")],
        "stl": [(4, "Hartman"), (16, "Delacroix"), (28, "Voss"), (46, "Kingsley"), (11, "Mercado"), (2, "Price"), (20, "Ostrowski"), (33, "Bell"), (9, "Durant")],
        "phi": [(5, "Kowal"), (17, "Barrett"), (7, "Rinaldi"), (28, "Thorne"), (3, "Esposito"), (12, "Mack"), (25, "Vance"), (19, "Petrakis"), (2, "Ruggiero")],
        "ari": [(4, "Cardenas"), (11, "Begay"), (27, "Holt"), (30, "Montoya"), (8, "Reyna"), (15, "Fisk"), (2, "Aguilar"), (19, "Tsosie"), (6, "Larkin")]]
    /// Roster key of the team visiting each park.
    static let rivalTeam: [String: String] = ["la": "sf", "sf": "la", "nyb": "bos", "bos": "nyb", "chi": "stl", "atl": "phi", "den": "ari"]

    /// A team's batting order. `team` is a park id (home) or a rival key.
    static func lineup(_ team: String) -> [Batter] {
        let names = rosters[team] ?? rosters["la"]!
        return zip(lineup, names).map { base, n in Batter(num: n.0, name: n.1, style: base.style, off: base.off, w: base.w, pow: base.pow) }
    }
    static func visitors(_ park: String) -> [Batter] { lineup(rivalTeam[park] ?? "sf") }

    static let vlineup: [Batter] = [
        Batter(num: 3, name: "Vega", style: "Contact", off: 0, w: 0.07, pow: 0.35),
        Batter(num: 11, name: "Larkin", style: "Oppo", off: 0, w: 0.06, pow: 0.5),
        Batter(num: 27, name: "Duarte", style: "Power", off: 0, w: 0.04, pow: 1),
        Batter(num: 8, name: "Sato", style: "Pull", off: 0, w: 0.05, pow: 0.75),
        Batter(num: 35, name: "Kimbrough", style: "Power", off: 0, w: 0.045, pow: 0.85),
        Batter(num: 16, name: "Rios", style: "Contact", off: 0, w: 0.08, pow: 0.3),
        Batter(num: 4, name: "Pruitt", style: "Oppo", off: 0, w: 0.06, pow: 0.45),
        Batter(num: 21, name: "Ibarra", style: "Pull", off: 0, w: 0.055, pow: 0.6),
        Batter(num: 1, name: "Lowe", style: "Contact", off: 0, w: 0.085, pow: 0.25)]
    static let wide = Cam(cx: 104, cy: 124, vw: 208)
    static let boards = Cam(cx: 104, cy: 58, vw: 208)
}

struct Cam { var cx: Double; var cy: Double; var vw: Double }

struct PitchType { let name: String; let d: (Double, Double); let mph: (Double, Double); let o: Double }
let pitchTypes = [PitchType(name: "Fastball", d: (0.42, 0.48), mph: (94, 99), o: 0),
                  PitchType(name: "Slider", d: (0.5, 0.55), mph: (84, 89), o: 0.012),
                  PitchType(name: "Changeup", d: (0.57, 0.62), mph: (79, 84), o: 0.02)]

/// Your pitches in Play Ball.
struct MyPitch { let k: String; let n: String; let mph: (Double, Double); let bx: Double; let by: Double; let seq: Double }
let myPitches = [MyPitch(k: "FB", n: "Fastball", mph: (93, 98), bx: 0, by: 0, seq: 0),
                 MyPitch(k: "SL", n: "Slider", mph: (83, 88), bx: 3.2, by: 0.8, seq: 0.06),
                 MyPitch(k: "CH", n: "Changeup", mph: (80, 85), bx: -0.8, by: 2, seq: 0.08),
                 MyPitch(k: "CB", n: "Curveball", mph: (74, 79), bx: -1, by: 4, seq: 0.07)]

struct Pitching { var phase = "aim"; var type = 0; var ax = 0.0, ay = 0.0, mt = 0.0; var prev: Int? = nil }

struct Derby { var outs = 0, hr = 0, best = 0; var over = false, celebrate = false, ready = false, beat = false; var celebT = 0.0, nextFw = 0.0; var bi = 0; var msg = ""; var pitch: UserPitch? = nil }

struct UserPitch { let t0, arrive, dur, span: Double; let type: String; let mph: Int; let sweet, w: Double; let b: Batter; var swung = false }

enum BallKind { case pitch, fly, hr }
struct Ball {
    var kind: BallKind
    var t = 0.0, dur: Double
    var x = 104.0, y = 183.0, h = 0.0, r = 1.6
    var ex = 96.0, ey = 220.0, bx = 0.0, by = 0.0
    var sx = 0.0, sy = 0.0, tx = 0.0, ty = 0.0, peak = 0.0
    var onLand: (() -> Void)? = nil
}

struct Runner { var isBatter = false; var base = 0; var x: Double; var y: Double; var path: [P] = []; var t = 0.0; var moving = false; var out = false; var fade = 1.0; var speed = 1.0; var trot = false }

struct Particle { var x, y, vx, vy: Double; var age = 0.0; var life: Double; var shell = false; var ty = 0.0; var c = 0; var smoke = false }

struct Banner { let text: String; var t = 1.7 }

/// Things the view layer reacts to (sounds, haptics).
enum GameEvent { case whoosh, crack, pop, boom, launch, cheer(Double, Double), haptic(HapticKind), sfx(String) }
enum HapticKind { case hit, homer, bigHomer, slam, win, tap }

final class GameEngine {
    var sky: SkyMode = .realTime
    var now = 0.0
    var g = GameState()
    var runners: [Runner] = []
    var batterBat = 0.0, batterState = "box"
    var ball: Ball? = nil
    var parts: [Particle] = []
    var flash = 0.0, slamT = 0.0, crowdT = 0.0, flashSky = 0.0
    var cam = World.wide, camT = World.wide
    var fp: [String: P] = World.field
    var fpMoving: [String: Bool] = [:]
    var ft: [String: (x: Double, y: Double, spd: Double)] = [:]
    var queue: [(at: Double, fn: () -> Void)] = []
    var wait = 1.2
    var forceHR = false
    var lastHourHR = -1
    var banner: Banner? = nil
    var takeover: (idle: Int, sticky: Bool)? = nil
    var upitch: UserPitch? = nil
    var winShow: (t: Double, next: Double)? = nil
    var events: [GameEvent] = []
    var park: ParkInfo { parkInfo(g.park) }
    var city: String { park.city }
    // Park home-run effects
    var splash: (x: Double, t: Double)? = nil
    var trainX = -999.0, trainNext = 25.0, trainHorn = false
    var fountainT = 0.0
    var oceanBubble = 0.0, angryT = 0.0
    var forceWater = false
    var oceanPlan: (inning: Int, pitch: Int)? = nil
    var halfPitches = 0
    // Easter eggs, weather and holidays (see Eggs.swift)
    var egg: Egg? = nil
    var pendingEgg: String? = nil, forceEgg: String? = nil
    var weather = "clear", rainPlay = false, tarp = 0.0
    var snow: [(x: Double, y: Double, v: Double, ph: Double)] = []
    var rain: [(x: Double, y: Double)] = []
    var barrel: Double? = nil
    var eggTimer = 0.0
    var stretchInning = -1
    var testStorm = 0.0
    var _lastHRWater: Double? = nil
    var testHoliday: String? = nil
    var pst: Pitching? = nil
    var lastLoc: (x: Double, y: Double, t: Double, res: String)? = nil
    var loseShow = false
    /// The hitter you picked for the Derby (index into the lineup).
    var derbyHitter: Int {
        get { min(8, max(0, Shared.defaults.integer(forKey: "derbyHitter"))) }
        set { Shared.defaults.set(newValue, forKey: "derbyHitter") }
    }
    var derby = Derby()
    var playInnings: Int {
        get { let v = Shared.defaults.integer(forKey: "playInnings"); return [3, 5, 9].contains(v) ? v : 3 }
        set { Shared.defaults.set(newValue, forKey: "playInnings") }
    }
    private var lastWall: Date? = nil

    static let shared = GameEngine()
    var pendingSnapshot: GameSnapshot? = nil
    private var lastPublished: GameState? = nil
    private(set) var lastTs = 0.0

    init() {
        newGame()
        if let d = Shared.defaults.data(forKey: "gameSnapshot"), let snap = try? JSONDecoder().decode(GameSnapshot.self, from: d) {
            catchUp(from: snap)
        }
    }

    /// Takes over a game from the other device (or from the last launch).
    func adopt(_ snap: GameSnapshot) {
        g = snap.state; g.b = snap.state.b; lastTs = snap.ts; lastPublished = g
        runners = []; ball = nil; queue = []; winShow = nil; parts = []; flash = 0; slamT = 0; camT = World.wide
        for (i, on) in g.bases.enumerated() where on { let p = World.bases[i + 1]; runners.append(Runner(base: i + 1, x: p.x, y: p.y)) }
        batterBat = 0; batterState = "box"; wait = 1.2
    }

    /// Jumps to where the game would be now if it had kept playing since `snap`
    /// (same answer the complication shows), then plays on live from there.
    func catchUp(from snap: GameSnapshot) {
        let st = GameSim.state(from: snap, at: Date())
        adopt(GameSnapshot(ts: snap.ts, state: st))
        if st != snap.state { lastPublished = nil }
    }

    /// Saves right now (used when the app goes to the background).
    func forcePublish() { lastPublished = nil; publish() }

    /// Saves the game and hands it to the other device whenever it changes.
    func publish() {
        guard g != lastPublished else { return }
        lastPublished = g; lastTs = Date().timeIntervalSince1970
        let snap = GameSnapshot(ts: lastTs, state: g)
        if let d = try? JSONEncoder().encode(snap) { Shared.defaults.set(d, forKey: "gameSnapshot"); onPublish?(d) }
    }
    var onPublish: ((Data) -> Void)? = nil
    var onEggFound: (() -> Void)? = nil

    var curB: Batter { g.mode == "derby" ? World.lineup(g.park)[derby.bi % 9] : g.top ? World.visitors(g.park)[g.vbi % 9] : World.lineup(g.park)[g.bi % 9] }
    var isPitching: Bool { g.mode == "play" && g.top && !g.final && pst != nil }
    var modeTitle: String {
        switch g.mode {
        case "play": return "Play Ball · \(g.N) innings"
        case "derby": return "Home Run Derby"
        case "season": return "Season · Game \(g.seasonGame) · \(g.seasonW)-\(g.seasonL)"
        default: return "Single Game · \(park.city.capitalized)"
        }
    }

    /// Switch modes from the menu. Play Ball takes 3, 5 or 9 innings.
    func start(mode: String, innings: Int? = nil, park: String? = nil) {
        if let innings { playInnings = innings }
        if let park { g.park = park; Shared.defaults.set(park, forKey: Shared.Key.park) }
        g.mode = mode; g.final = false
        newGame(fresh: true)
        forcePublish()
    }
    var isNight: Bool { sky.isNight() }

    func emit(_ e: GameEvent) { events.append(e) }
    func say(_ t: String) { banner = Banner(text: t) }
    func later(_ s: Double, _ fn: @escaping () -> Void) { queue.append((s, fn)) }

    func newGame(fresh: Bool = false) {
        winShow = nil; loseShow = false; upitch = nil; pst = nil; lastLoc = nil
        let old = g
        let doneBefore = old.seasonW + old.seasonL
        g = GameState(); ft = [:]; parts = []; flash = 0; slamT = 0; ball = nil; camT = World.wide
        var base = GameState(mode: old.mode, seasonW: old.seasonW, seasonL: old.seasonL); base.park = old.park
        GameSim.carry(&g, from: fresh ? base : old)
        if old.mode == "season" && old.final && !fresh && g.seasonW + g.seasonL == 0 && doneBefore >= 161 {
            later(2) { [self] in say("Season complete: \(old.seasonW + (old.us > old.them ? 1 : 0))-\(old.seasonL + (old.us > old.them ? 0 : 1))") }
        }
        if g.mode == "play" { g.N = playInnings; g.top = true } else { g.N = 9 }
        takeover = g.mode == "play" ? (0, true) : nil
        if g.mode != "play" { let first = pois(0.5); g.them += first; g.lineThem[0] = first; g.hitsThem += first + pois(0.5) }
        runners = []; batterBat = 0; batterState = "box"; queue = []; wait = 1.2
        if g.mode == "derby" { derbyReset() }
        if g.mode == "play" { later(0.6) { [self] in say("Top 1: you're pitching") } }
        oceanPlan = (g.mode == "play" && g.park == "sf") ? (1 + Int(rnd() * Double(min(3, g.N))) % min(3, g.N), 1 + Int(rnd() * 8)) : nil
        halfPitches = 0
    }

    func addAB(hit: Bool = false, hr: Bool = false) {
        if g.top { if hit { g.hitsThem += 1 }; return }
        g.ab[g.bi] += 1; if hit { g.h[g.bi] += 1; g.hitsUs += 1 }; if hr { g.hr[g.bi] += 1 }
    }

    func pois(_ m: Double) -> Int { let L = exp(-m); var k = 0; var p = 1.0; repeat { k += 1; p *= rnd() } while p > L; return k - 1 }

    // MARK: plays
    func throwPitch(_ dur: Double, ex: Double = 96, ey: Double = 220, bx: Double = 0, by: Double = 0) {
        ball = Ball(kind: .pitch, dur: dur, x: 104, y: 183, r: 1.6, ex: ex, ey: ey, bx: bx, by: by)
        batterBat = 0; batterState = "box"; ft = [:]
        emit(.whoosh)
    }
    func flyTo(_ tx: Double, _ ty: Double, _ dur: Double, _ peak: Double, from: P? = nil, _ onLand: (() -> Void)? = nil) {
        let sx: Double = from?.x ?? ball?.x ?? 96
        let sy: Double = from?.y ?? ball?.y ?? 219
        ball = Ball(kind: .fly, dur: dur, x: sx, y: sy, sx: sx, sy: sy, tx: tx, ty: ty, peak: peak, onLand: onLand)
    }
    func hrBall(_ big: Bool) {
        // In San Francisco most homers to right land in the water.
        let water = g.park == "sf" && !big && (forceWater || rnd() < 0.6); forceWater = false
        let tx = big ? 104 : water ? 160 + rnd() * 36 : 60 + rnd() * 90
        // Boston: anything to left has to clear the tall wall, so it lands up in the seats on top.
        let ty: Double = big ? 60 : water ? 97 : (g.park == "bos" && tx < 106) ? 50 : 72
        ball = Ball(kind: .hr, dur: big ? 2.05 : 1.6, x: 96, y: 219, r: 2.4, sx: 96, sy: 219, tx: tx, ty: ty)
        lastHRWater = water ? tx : nil
    }
    var lastHRWater: Double? {
        get { _lastHRWater }
        set { _lastHRWater = newValue }
    }

    /// The home park's own home-run moment.
    func parkCelebration(_ big: Bool) {
        switch g.park {
        case "sf": if let x = lastHRWater { splash = (x, 0); emit(.sfx("splash")) }
        case "nyb": trainX = 214; trainHorn = true; emit(.sfx("horn"))
        case "den": fountainT = big ? 7 : 4.5
        default: break
        }
    }
    private func near(_ a: P, _ b: P) -> Bool { hypot(a.x - b.x, a.y - b.y) < 1.5 }
    func runTo(_ i: Int, _ toBase: Int) {
        var pts = [P(x: runners[i].x, y: runners[i].y)]
        var k = max(1, Int(ceil(Double(runners[i].base) + 0.001)))
        while k <= toBase { let p = World.bases[k % 4]; if !near(p, pts.last!) { pts.append(p) }; k += 1 }
        runners[i].path = pts; runners[i].t = 0; runners[i].base = toBase; runners[i].moving = pts.count > 1
    }
    func batterRunner() {
        batterState = "run"
        runners.append(Runner(isBatter: true, base: 0, x: 96, y: 230, path: [P(x: 96, y: 230), World.bases[1]], t: 0, moving: true))
    }
    @discardableResult func advance(_ n: Int, walk: Bool = false) -> Int {
        var runs = 0; var nb = [false, false, false]; var moves: [(Int, Int)] = []
        if walk {
            var carry = true
            for i in 0..<3 {
                if g.bases[i] && carry { if i == 2 { runs += 1; moves.append((3, 4)) } else { nb[i + 1] = true; moves.append((i + 1, i + 2)) } }
                else { if g.bases[i] { nb[i] = true }; carry = carry && g.bases[i] }
            }
            nb[0] = true
        } else {
            for i in stride(from: 2, through: 0, by: -1) where g.bases[i] {
                let to = i + 1 + n
                if to >= 4 { runs += 1; moves.append((i + 1, 4)) } else { nb[to - 1] = true; moves.append((i + 1, to)) }
            }
            if n < 4 { nb[n - 1] = true } else { runs += 1 }
        }
        for (f, t) in moves { if let i = runners.firstIndex(where: { !$0.isBatter && !$0.out && $0.base == f }) { runTo(i, t) } }
        var bi = runners.firstIndex(where: { $0.isBatter && !$0.out })
        if bi == nil { runners.append(Runner(base: 0, x: 96, y: 230)); bi = runners.count - 1; if walk { batterState = "walk" } }
        runners[bi!].isBatter = false; runners[bi!].base = 0; runTo(bi!, n >= 4 ? 4 : n)
        g.bases = nb
        if g.top { g.them += runs; g.lineThem[min(8, g.inn - 1)] += runs } else { g.us += runs; g.lineUs[min(8, g.inn - 1)] += runs }
        return runs
    }

    func makePitch(_ b: Batter) -> UserPitch {
        let pt = pitchTypes[rnd() < 0.55 ? 0 : rnd() < 0.5 ? 1 : 2]; let k = rnd(); let dur = lerp(pt.d.0, pt.d.1, k)
        return UserPitch(t0: now, arrive: now + dur, dur: dur, span: dur + 0.3, type: pt.name, mph: Int(lerp(pt.mph.1, pt.mph.0, k).rounded()),
                         sweet: now + dur + b.off + pt.o, w: b.w, b: b)
    }

    func nextPitch() {
        if g.final || g.mode == "derby" { return }
        publish()
        if g.paDone { if g.paTop { g.vbi = (g.vbi + 1) % 9 } else { g.bi = (g.bi + 1) % 9 }; g.paDone = false }
        if g.mode == "play" && g.top { if pst == nil { pst = Pitching() } else { pst!.phase = "aim" }; wait = 99; return }
        if g.mode == "play" && takeover == nil { takeover = (0, true) }
        let big = forceHR; forceHR = false
        if big {
            throwPitch(0.5)
            later(0.5) { [self] in batterBat = 0.22; emit(.crack); emit(.haptic(.hit)); hrBall(true); homeRunShow(true) }
            return
        }
        if takeover != nil {
            let p = makePitch(curB); upitch = p; throwPitch(p.dur)
            later(p.dur + 0.12) { [self] in
                if let u = upitch, !u.swung {
                    upitch = nil; resolve(rnd() < 0.55 ? "ball" : "take")
                    if var t = takeover, !t.sticky { t.idle += 1; takeover = t; if t.idle >= 5 { takeover = nil; later(1) { [self] in say("Back to auto-play") } } }
                }
            }
            return
        }
        let dur = 0.45 + rnd() * 0.12
        throwPitch(dur)
        var egf: String? = nil; if let f = forceEgg { egf = f; forceEgg = nil }
        let r = rnd(); let pHR = 0.0075 * (0.5 + curB.pow) * parkHRBoost(g.park), pIn = 0.17
        var res: String
        if r < pHR { res = "hr" } else if r < pHR + pIn { res = "inplay" } else if r < pHR + pIn + 0.36 { res = "ball" }
        else if r < pHR + pIn + 0.53 { res = "take" } else if r < pHR + pIn + 0.65 { res = "whiff" } else { res = "foul" }
        if egf == "fancatch" { res = "foul" }; if egf == "brokenbat" { res = "inplay" }
        let rr = res; var o = HitOpt(); o.egg = egf
        later(dur) { [self] in resolve(rr, o) }
    }

    func chase(_ f: String, _ x: Double, _ y: Double, _ dur: Double) {
        let p = fp[f]!; ft[f] = (x: x, y: y, spd: hypot(x - p.x, y - p.y) / max(0.35, dur))
    }

    struct HitOpt { var hit: Bool? = nil; var fly: Bool? = nil; var z: Double? = nil; var egg: String? = nil }

    func resolve(_ res: String, _ optIn: HitOpt = HitOpt()) {
        var opt = optIn
        if let f = forceEgg, opt.egg == nil, (f == "fancatch" && res == "foul") || (f == "brokenbat" && res == "inplay") { opt.egg = f; forceEgg = nil }
        if res == "hr" && g.park == "bos" && rnd() < 0.2 {
            // Boston: a ball hit to left has to clear the tall wall. Some don't: off the wall for a double.
            batterBat = 0.22; emit(.crack); emit(.haptic(.hit)); g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top
            let tx = 22 + rnd() * 74
            chase("lf", tx, 128, 1.6)
            flyTo(tx, 122, 1.35, 34, from: P(x: 96, y: 219)) { [self] in
                emit(.pop); emit(.cheer(0.2, 1.6))
                flyTo(tx + 4, 132, 0.5, 3, from: P(x: tx, y: 122)) { [self] in
                    addAB(hit: true); advance(2); say("Off the wall! Double"); checkWalkoff()
                    later(0.5) { [self] in flyTo(104, 176, 0.7, 6, from: P(x: tx + 4, y: 132)) { [self] in ball = nil } }
                }
            }
            batterRunner(); wait = 1.2; return
        }
        if res == "hr" { batterBat = 0.22; emit(.crack); hrBall(false); if g.top { visitorHR() } else { homeRunShow(false) }; return }
        if res == "ball" || res == "take" || res == "whiff" {
            if res == "whiff" { batterBat = 0.22 }
            ball = nil; emit(.pop)
            if res == "ball" { g.b += 1 } else { g.s += 1 }
            if g.b >= 4 { g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top; advance(1, walk: true); say("Walk"); wait = 1.6; checkWalkoff() }
            else if g.s >= 3 { addAB(); g.outs += 1; g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top; say("Strikeout"); emit(.cheer(0.09, 1.2)); wait = 1.8; endPA() }
            else { wait = 1.8 + rnd() }
            return
        }
        if res == "foul" && opt.egg == "fancatch" {
            batterBat = 0.22; emit(.crack); if g.s < 2 { g.s += 1 }
            flyTo(10, 106, 1.7, 36, from: P(x: 96, y: 219)) { [self] in ball = nil; startEgg("fancatch") }
            wait = 7.5; return
        }
        if opt.egg == "brokenbat" { barrel = 0; startEgg("brokenbat"); opt.fly = false; opt.hit = rnd() < 0.45 }
        if res == "foul" {
            batterBat = 0.22; emit(.crack); if g.s < 2 { g.s += 1 }
            flyTo(rnd() < 0.5 ? 14 : 194, 176, 1.0, 25, from: P(x: 96, y: 219)) { [self] in ball = nil }
            wait = 2.2; return
        }
        batterBat = 0.22; emit(.crack); emit(.haptic(.tap)); g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top
        var q = rnd(); var hit: Bool; var n = 1; var tx: Double, ty: Double, peak: Double, dur: Double; let f: String
        if opt.fly == true { q = 0.9 }; if opt.fly == false { q = 0.1 }
        if q < 0.46 {
            f = ["ss", "2b", "3b", "1b"][Int(rnd() * 4)]; hit = opt.hit ?? (rnd() < 0.24)
            let p = World.field[f]!; tx = p.x + (rnd() - 0.5) * 10; ty = p.y + 8; peak = 2; dur = 0.7
            if hit { let dx = tx - 104, dy = ty - 232, L = hypot(dx, dy); tx = clamp(tx + dx / L * 34 + ((f == "ss" || f == "3b") ? -6 : 6), 20, 188); ty = max(132, ty + dy / L * 34); dur = 1.1 }
        } else {
            f = ["lf", "cf", "rf"][Int(rnd() * 3)]; hit = opt.hit ?? (rnd() < 0.32)
            let p = World.field[f]!; tx = p.x + (rnd() - 0.5) * 26; ty = p.y + 8 + (rnd() - 0.5) * 8; peak = 40; dur = 1.6
            if hit { let z = opt.z ?? rnd(); n = z < 0.7 ? 1 : z < 0.95 ? 2 : 3
                if n == 1 { ty += 14 } else { tx += (f == "cf" ? (rnd() < 0.5 ? -24 : 24) : (f == "lf" ? -12 : 12)); ty = max(128, ty - 4) } }
        }
        tx = fair(clamp(tx, 12, 196), ty)
        let home = World.field[f]!
        chase(f, hit ? lerp(home.x, tx, 0.55) : tx, hit ? lerp(home.y, ty - 8, 0.55) : ty - 8, dur)
        let (ftx, fty, fpeak, fn, fhit) = (tx, ty, peak, n, hit)
        flyTo(tx, ty, dur, peak, from: P(x: 96, y: 219)) { [self] in
            if fhit {
                addAB(hit: true)
                advance(fn); say(["Single", "Double", "Triple"][fn - 1]); emit(.cheer(0.16, 1.6)); chase(f, ftx, fty - 8, 0.6)
                later(0.6) { [self] in flyTo(104, 176, 0.7, 6, from: P(x: ftx, y: fty)) { [self] in ball = nil } }
                checkWalkoff()
            } else if fpeak > 10 { ball = nil; emit(.pop); addAB(); retireBatter(); g.outs += 1; say("Fly out"); endPA() }
            else if f == "1b" { ball = nil; emit(.pop); addAB(); retireBatter(); g.outs += 1; say("Ground out"); endPA() }
            else { emit(.pop); flyTo(146, 192, 0.45, 3, from: P(x: ftx, y: fty)) { [self] in ball = nil; emit(.pop); addAB(); retireBatter(); g.outs += 1; say("Ground out"); endPA() } }
        }
        batterRunner(); wait = 1.2
    }

    /// Keeps a ball in play inside the foul lines (they run from home plate
    /// through first and third base).
    func fair(_ x: Double, _ y: Double, margin: Double = 6) -> Double {
        let half = max(margin + 1, (232 - y))   // the painted foul lines run at 45° from the plate
        return clamp(x, 104 - half + margin, 104 + half - margin)
    }

    /// Screen point (in a view of `size`) to world units, matching the painter's camera.
    func world(from p: CGPoint, size: CGSize) -> P {
        let vh = cam.vw * Double(size.height / size.width)
        let x0 = clamp(cam.cx - cam.vw / 2, 0, World.W - cam.vw)
        let lo = min(-World.OY, World.H - vh)
        let y0 = clamp(cam.cy - vh / 2, lo, World.H - vh)
        let k = Double(size.width) / cam.vw
        return P(x: x0 + Double(p.x) / k, y: y0 + Double(p.y) / k)
    }

    func retireBatter() { for i in runners.indices where runners[i].isBatter { runners[i].out = true; runners[i].fade = 1 } }

    func endPA() {
        guard g.outs >= 3 else { return }
        g.outs = 0; g.paDone = true; g.paTop = g.top; g.bases = [false, false, false]
        for i in runners.indices where !runners[i].out { runners[i].out = true; runners[i].fade = 1 }
        if g.mode == "play" {
            pst = nil
            if g.top {
                if g.inn >= g.N && g.us > g.them { endGame(); return }
                g.top = false; halfPitches = 0; let inn = g.inn; later(1.4) { [self] in say("Bottom \(inn): you're batting") }; wait = 3.2; return
            }
            if g.inn >= g.N && g.us != g.them { endGame(); return }
            g.inn += 1; g.top = true; halfPitches = 0; let inn = g.inn; later(1.4) { [self] in say("Top \(inn): you're pitching") }; wait = 3.2; return
        }
        if g.inn >= 9 && g.us != g.them { endGame(); return }
        g.inn += 1; let add = pois(0.5); g.them += add
        if g.inn <= 9 { g.lineThem[g.inn - 1] = add }; g.hitsThem += add + pois(0.5); if rnd() < 0.08 { g.errUs += 1 }
        if add > 0 { later(1.6) { [self] in say("Visitors scored \(add) in the top half") } }
        if g.inn >= 9 && g.us > g.them { endGame(); return }
        wait = 3.2
    }

    func checkWalkoff() {
        if !g.top && g.inn >= g.N && g.us > g.them && !g.walk {
            g.walk = true
            later(1.8) { [self] in say("Walk-off!"); emit(.cheer(0.3, 3)) }
            later(4) { [self] in endGame() }
        }
    }

    func endGame() {
        if g.final { return }
        takeover = nil; upitch = nil; pst = nil; g.final = true; say("Final"); publish()
        let won = g.us > g.them
        if won { later(1.6) { [self] in winShow = (0, 0); camT = World.wide; emit(.cheer(0.4, 8)); emit(.haptic(.win)) } }
        if g.mode == "play" { if !won { later(1.8) { [self] in loseShow = true } } }
        else { later(won ? 14 : 7) { [self] in winShow = nil; newGame() } }
    }

    func homeRunShow(_ big: Bool) {
        let n = 1 + g.bases.filter { $0 }.count, slam = n == 4
        addAB(hit: true, hr: true)
        advance(4); g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top
        let L = big ? 2.05 : 1.6
        later(L) { [self] in
            camT = World.boards; emit(.cheer(slam ? 0.5 : 0.38, slam ? 10 : big ? 7 : 5))
            flash = slam ? 7 : big ? 4.2 : 3; slamT = slam ? 7 : 0; crowdT = slam ? 9 : big ? 6.5 : 5
            emit(.haptic(slam ? .slam : big ? .bigHomer : .homer)); parkCelebration(big || slam)
            say(slam ? "GRAND SLAM!" : n > 1 ? "\(n)-run homer" : "Home run"); checkWalkoff()
        }
        if slam { for i in 0..<46 { later(L - 0.35 + Double(i) * 0.14) { [self] in launch() }; if i % 2 == 0 { later(L - 0.28 + Double(i) * 0.14) { [self] in launch() } } } }
        else { let count = big ? 18 : 10; for i in 0..<count { later(L - 0.35 + Double(i) * (big ? 0.22 : 0.28)) { [self] in launch() } } }
        later(L + (slam ? 7.4 : big ? 4.4 : 3.4)) { [self] in camT = World.wide }
        batterState = "trot"; wait = 1.5
    }

    func visitorHR() {
        let n = 1 + g.bases.filter { $0 }.count
        addAB(hit: true, hr: true); advance(4); g.b = 0; g.s = 0; g.paDone = true; g.paTop = g.top
        // San Francisco: LA hits one into the bay off you. Splash, then a slow trot
        // and a word for your pitcher.
        if g.park == "sf", let x = lastHRWater, let ri = runners.indices.last {
            runners[ri].speed = 0.42; runners[ri].trot = true
            let rival = park.rival
            later(1.6) { [self] in splash = (x, 0); emit(.sfx("splash")); camT = Cam(cx: x, cy: 98, vw: 78) }
            later(3.0) { [self] in oceanBubble = 5 }
            later(8.2) { [self] in
                oceanBubble = 0; camT = World.wide; angryT = 3.5
                for i in runners.indices { runners[i].trot = false; runners[i].speed = 1 }
                say("\(rival) home run · into the bay"); markFound("ocean")
            }
            batterState = "trot"; wait = 1.5; return
        }
        later(1.7) { [self] in say(n > 1 ? "\(park.rival) \(n)-run homer" : "\(park.rival) home run"); camT = World.wide; emit(.cheer(0.07, 1)) }
        batterState = "trot"; wait = 1.5
    }

    // MARK: Play Ball pitching
    func selectPitch(_ i: Int) { if pst?.phase == "aim" { pst!.type = i; emit(.haptic(.tap)) } }
    func aim(from start: (Double, Double), dx: Double, dy: Double) {
        guard pst?.phase == "aim" else { return }
        pst!.ax = clamp(start.0 + dx / 19, -1.7, 1.7); pst!.ay = clamp(start.1 - dy / 19, -1.7, 1.7)
    }
    func pitchTap() {
        guard var p = pst, !g.final else { return }
        if p.phase == "aim" { p.phase = "meter"; p.mt = 0; pst = p } else if p.phase == "meter" { releasePitch() }
    }
    func releasePitch() {
        guard var p = pst, p.phase == "meter" else { return }
        let m = clamp(p.mt), acc = clamp(1 - abs(m - 0.7) / 0.3), T = myPitches[p.type], b = curB
        let e = 0.12 + (1 - acc) * 0.85
        var lx = p.ax + (rnd() - 0.5) * 2 * e, ly = p.ay + (rnd() - 0.5) * 2 * e
        if acc < 0.35 && rnd() < 0.5 { lx *= 0.35; ly *= 0.35 }
        let mph = Int(lerp(T.mph.0, T.mph.1, acc * 0.7 + rnd() * 0.3).rounded()), dur = lerp(0.62, 0.42, (Double(mph) - 74) / 24)
        let inZ = abs(lx) <= 1 && abs(ly) <= 1, edge = max(abs(lx), abs(ly)), cd = hypot(lx, ly)
        let seqB = (p.prev != nil && p.prev != p.type) ? T.seq : 0, two = g.s == 2
        let swP = inZ ? 0.66 + (two ? 0.14 : 0) : max(0.04, 0.34 - (edge - 1) * 0.55 + (two ? 0.12 : 0) + seqB)
        var res: String; var o = HitOpt()
        if rnd() < swP {
            var cP = inZ ? 0.9 - cd * 0.12 : 0.52 - (edge - 1) * 0.7
            if p.type != 0 { cP -= 0.04 }; cP -= seqB; cP -= acc * 0.06
            if rnd() > cP { res = "whiff" }
            else if rnd() < 0.36 + min(0.2, edge * 0.1) { res = "foul" }
            else {
                let q = max(0, 1 - cd / 1.45) * (acc < 0.35 ? 1.25 : 1)
                if rnd() < b.pow * 0.11 * q * q * (p.type != 0 ? 0.7 : 1) { res = "hr" }
                else { res = "inplay"; o = HitOpt(hit: rnd() < 0.2 + 0.28 * q, fly: rnd() < 0.4 + 0.3 * b.pow) }
            }
        } else { res = inZ ? "take" : "ball" }
        // San Francisco, Play Ball: LA gets one into the bay in one of the first
        // 3 innings (random inning, random point in it), so you'll see the ocean moment.
        halfPitches += 1
        if let plan = oceanPlan, g.top, g.park == "sf", g.inn >= plan.inning, halfPitches >= plan.pitch,
           inZ || g.inn > plan.inning || g.inn >= min(3, g.N) && halfPitches >= plan.pitch + 4 {
            res = "hr"; forceWater = true; oceanPlan = nil
        }
        let sum = ["ball": "Ball", "take": "Called strike", "whiff": "Swinging strike", "foul": "Foul ball"][res]
        lastLoc = (lx, ly, 2.2, res); p.prev = p.type; p.phase = "wait"; pst = p
        throwPitch(dur, ex: 100 + clamp(lx, -2, 2) * 4.5, ey: 221 - clamp(ly, -2, 2) * 3, bx: T.bx, by: T.by)
        emit(.haptic(.tap))
        let rr = res, oo = o
        later(dur) { [self] in if let sum { say(sum) }; resolve(rr, oo) }
    }

    // MARK: Home Run Derby (10 outs)
    func derbyReset() {
        derby = Derby(best: Shared.defaults.integer(forKey: "derbyBest"), bi: derbyHitter)
        ball = nil; wait = 0.8; flash = 0; runners = []; batterBat = 0; batterState = "box"; camT = World.wide
    }
    func derbyPitch() {
        let p = makePitch(curB); derby.pitch = p; throwPitch(p.dur)
        later(p.dur + 0.12) { [self] in
            if derby.pitch != nil { emit(.pop); ball = nil; derby.msg = "Taken"; derby.pitch = nil; wait = 0.8 }
        }
    }
    func derbySwing() {
        if derby.celebrate { endCelebrate(); return }
        if derby.over { derbyReset(); return }
        if derby.ready || derby.beat { return }
        guard let p = derby.pitch else { return }
        derby.pitch = nil; batterBat = 0.22; emit(.haptic(.tap))
        let e = now - p.sweet, ae = abs(e), w = p.w, pw = p.b.pow, delay = max(0, p.arrive - now)
        if now < p.arrive - 0.2 {
            derby.outs += 1; derby.msg = "Way early: out"; later(delay) { [self] in emit(.pop); ball = nil }; wait = 1
        } else if (ae <= w * 0.5 && rnd() < 0.55 + 0.45 * pw) || (ae <= w && rnd() < 0.25 * pw) {
            derby.hr += 1; derby.msg = "Home run!"
            later(delay) { [self] in
                emit(.crack); hrBall(false); emit(.cheer(0.3, 2.5)); emit(.haptic(.homer))
                later(1.6) { [self] in camT = World.boards; derby.celebrate = true; derby.celebT = 0; derby.nextFw = 0; emit(.haptic(.hit)); parkCelebration(false) }
            }
            wait = 99; return
        } else if ae <= w * 2.2 {
            derby.outs += 1; derby.msg = ae <= w ? "Line drive: out" : e < 0 ? "Pulled foul: out" : "Weak grounder: out"
            let good = ae <= w
            later(delay) { [self] in
                emit(.crack)
                let keys = good ? ["ss", "2b", "3b", "lf", "cf", "rf"] : ["ss", "2b", "3b"]
                let f = World.field[keys[Int(rnd() * Double(keys.count)) % keys.count]]!
                flyTo(fair(f.x, f.y + 8), f.y + 8, good ? 1.2 : 0.6, good ? 18 : 2, from: P(x: 96, y: 219)) { [self] in ball = nil }
            }
            wait = 1
        } else {
            derby.outs += 1; derby.msg = "Swing and miss: out"; later(delay) { [self] in emit(.pop); ball = nil }; wait = 1
        }
        if derby.outs >= 10 { endDerby() }
    }
    func endCelebrate() {
        derby.celebrate = false; flash = 0; crowdT = 1; camT = World.wide; derby.ready = false; wait = 0.9
        if derby.outs >= 10 { endDerby() }
    }
    func endDerby() {
        derby.over = true
        if derby.hr > derby.best { derby.best = derby.hr; Shared.defaults.set(derby.hr, forKey: "derbyBest") }
    }

    func launch(_ lo: Double = -48, _ hi: Double = 30) {
        parts.append(Particle(x: 18 + rnd() * 172, y: 96, vx: (rnd() - 0.5) * 6, vy: -120, life: 3, shell: true, ty: lo + rnd() * (hi - lo)))
        emit(.launch)
    }
    func burst(_ x: Double, _ y: Double) {
        let night = isNight, pal = night ? 7 : 6
        let c = Int(rnd() * Double(pal)), c2: Int? = rnd() < 0.5 ? Int(rnd() * Double(pal)) : nil
        let n = 46 + Int(rnd() * 14), sp = 20 + rnd() * 12
        for i in 0..<n { let a = Double(i) / Double(n) * 6.283 + rnd() * 0.05, v = sp * (0.85 + rnd() * 0.3)
            parts.append(Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, life: 2.1, c: c, smoke: !night)) }
        if let c2 { for i in 0..<22 { let a = Double(i) / 22 * 6.283, v = sp * 0.45; parts.append(Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, life: 1.7, c: c2)) } }
        if night { flashSky = 0.18 }
        emit(.boom)
    }

    // MARK: input
    func userSwing() {
        guard var p = upitch, !p.swung else { return }
        if takeover != nil { takeover!.idle = 0 }
        p.swung = true; upitch = nil; batterBat = 0.22
        let e = now - p.sweet, ae = abs(e), w = p.w, pw = p.b.pow
        var r: String; var o = HitOpt()
        if now < p.arrive - 0.2 || ae > w * 2.2 { r = "whiff" }
        else if ae <= w * 0.5 { r = rnd() < 0.3 + 0.55 * pw ? "hr" : "inplay"; o = HitOpt(hit: true, fly: true, z: 0.72 + rnd() * 0.28) }
        else if ae <= w { r = "inplay"; o = HitOpt(hit: rnd() < 0.55, fly: rnd() < 0.45 + 0.3 * pw) }
        else { r = rnd() < 0.6 ? "foul" : "inplay"; o = HitOpt(hit: rnd() < 0.1, fly: e < 0 ? false : rnd() < 0.5) }
        emit(.haptic(.tap))
        let rr = r, oo = o
        later(max(0, p.arrive - now)) { [self] in resolve(rr, oo) }
    }

    /// A tap on the field. Returns true when the menu should open.
    @discardableResult func tap() -> Bool {
        if g.mode == "derby" { derbySwing(); return false }
        if egg?.type == "raindelay" { playThroughRain(); return false }
        if egg?.blocks == true { return false }
        if let w = winShow { if g.mode == "play" { return w.t >= 1.2 }; winShow = nil; newGame(); return false }
        if loseShow { return true }
        if flash > 0 && !(ball?.kind == .hr) { flash = 0; slamT = 0; camT = World.wide; crowdT = min(crowdT, 1); return false }
        if g.final || g.top { return false }
        if takeover == nil { takeover = (0, false); say("You're up: tap to swing"); return false }
        userSwing()
        return false
    }

    // MARK: frame
    func step(to date: Date) {
        let gap = lastWall.map { date.timeIntervalSince($0) } ?? 0
        let rdt = min(0.05, max(0, gap))
        lastWall = date
        // Screen was off or the app was away: the game kept going without us.
        if gap > 2.5 && lastTs > 0 { catchUp(from: GameSnapshot(ts: lastTs, state: lastPublished ?? g)) }
        let dt = max(0, rdt); now += dt

        let cal = Calendar.current
        let minute = cal.component(.minute, from: date), second = cal.component(.second, from: date), hour = cal.component(.hour, from: date)
        if minute == 0 && second < 5 && lastHourHR != hour && g.mode != "derby" { lastHourHR = hour; if g.final { winShow = nil; newGame() }; forceHR = true; wait = min(wait, 0.3) }

        if winShow != nil { winShow!.t += dt; crowdT = max(crowdT, 1.2); if winShow!.t >= winShow!.next { launch(6, 62); winShow!.next += 0.33 } }

        for i in queue.indices { queue[i].at -= dt }
        let due = queue.filter { $0.at <= 0 }; queue.removeAll { $0.at <= 0 }
        for q in due { q.fn() }

        if let p = pendingSnapshot, ball == nil, queue.isEmpty, winShow == nil, flash <= 0 {
            pendingSnapshot = nil
            if p.ts > lastTs + 0.5 { catchUp(from: p); say("Picked up the game: \(g.inn.ordinal) inning") }
        }
        if winShow == nil && !loseShow && ball == nil && queue.isEmpty {
            wait -= dt
            if g.mode == "derby" {
                if wait <= 0 {
                    if !derby.over && !derby.celebrate {
                        if !derby.ready && !derby.beat { derby.ready = true; derby.msg = ""; wait = 1.0 }
                        else if derby.ready { derby.ready = false; derby.beat = true; wait = 0.6 }
                        else { derby.beat = false; derbyPitch(); wait = 99 }
                    }
                    else { wait = 99 }
                }
            }
            // Never pitch while a pop-up is on screen: it would hide the timing.
            else if wait <= 0 && !g.final && banner == nil && egg?.blocks != true { nextPitch(); wait = 99 }
        }
        eggUpdate(dt, date: date)
        if derby.celebrate && g.mode == "derby" {
            derby.celebT += dt; flash = max(flash, 0.5); crowdT = max(crowdT, 1.2)
            if derby.celebT >= derby.nextFw { launch(); derby.nextFw += 0.3 }
        }
        if let sp = splash { splash = sp.t + dt > 3.5 ? nil : (sp.x, sp.t + dt) }
        if fountainT > 0 { fountainT -= dt }
        if angryT > 0 { angryT -= dt }
        if oceanBubble > 0 {
            oceanBubble -= dt
            if let r = runners.first(where: { $0.trot }) { camT = Cam(cx: r.x, cy: r.y - 14, vw: 78) }
        }
        if g.park == "nyb" {
            if trainX > -70 { trainX -= 46 * dt } else { trainNext -= dt; if trainNext <= 0 { trainNext = 60 + rnd() * 60; trainX = 214; trainHorn = false } }
        }
        if pst?.phase == "meter" { pst!.mt += dt / 1.05; if pst!.mt >= 1.08 { releasePitch() } }
        if let l = lastLoc { lastLoc = l.t - dt > 0 ? (l.x, l.y, l.t - dt, l.res) : nil }

        if var b = ball {
            b.t += dt; let k = clamp(b.t / b.dur)
            switch b.kind {
            case .pitch:
                let k3 = k * k * k; b.x = lerp(104, b.ex - b.bx, k) + b.bx * k3; b.y = lerp(183, b.ey - b.by, k) + b.by * k3
                ball = k >= 1 ? nil : b
            case .fly:
                b.x = lerp(b.sx, b.tx, k); b.y = lerp(b.sy, b.ty, k); b.h = sin(k * .pi) * b.peak; b.r = 1.6 + b.h * 0.02
                if k >= 1 { ball = nil; b.onLand?() } else { ball = b }
            case .hr:
                let e = 1 - pow(1 - k, 1.6); b.x = lerp(b.sx, b.tx, k); b.y = lerp(b.sy, b.ty, e); b.h = 0; b.r = lerp(2.4, 0.6, k)
                ball = k >= 1 ? nil : b
                if k < 1 { camT = Cam(cx: lerp(104, b.x, 0.85), cy: min(124, b.y + 22), vw: lerp(208, 132, ease(min(1, k * 1.4)))) }
            }
        }
        if batterBat > 0 { batterBat = min(1, batterBat + dt * 2.9) }

        for i in runners.indices {
            if runners[i].out { runners[i].fade -= dt / 1.2 }
            guard runners[i].moving else { continue }
            runners[i].t += dt / 1.1 * runners[i].speed
            let seg = runners[i].path.count - 1
            if seg <= 0 { runners[i].moving = false; continue }
            let p = min(Double(seg), runners[i].t), k = min(seg - 1, Int(p)), f = p - Double(k)
            let a = runners[i].path[k], c = runners[i].path[k + 1]
            runners[i].x = lerp(a.x, c.x, f); runners[i].y = lerp(a.y, c.y, f)
            if runners[i].t >= Double(seg) { runners[i].moving = false; runners[i].x = c.x; runners[i].y = c.y }
        }
        runners.removeAll { !(($0.moving || $0.base < 4) && !($0.out && $0.fade <= 0)) }

        for k in World.fielderKeys {
            let home = World.field[k]!
            let tg: (x: Double, y: Double, spd: Double) = ft[k] ?? (x: home.x, y: home.y, spd: 16.0)
            let cur = fp[k]!; let dx = tg.x - cur.x, dy = tg.y - cur.y, D = hypot(dx, dy), st = min(D, tg.spd * dt)
            fpMoving[k] = D > 0.3
            if D > 0.01 { fp[k] = P(x: cur.x + dx / D * st, y: cur.y + dy / D * st) }
        }
        if ball == nil && queue.isEmpty { ft = [:] }
        if batterState != "box" && !runners.contains(where: { $0.moving && !$0.out }) && ball == nil && queue.isEmpty { batterState = "box"; batterBat = 0 }

        var bursts: [(Double, Double)] = []
        for i in parts.indices {
            parts[i].age += dt
            if parts[i].shell {
                parts[i].x += parts[i].vx * dt; parts[i].y += parts[i].vy * dt; parts[i].vy += 40 * dt
                if parts[i].y <= parts[i].ty || parts[i].vy >= 0 { parts[i].age = 99; bursts.append((parts[i].x, parts[i].y)) }
                continue
            }
            parts[i].vx *= 0.965; parts[i].vy = parts[i].vy * 0.965 + 7 * dt; parts[i].x += parts[i].vx * dt; parts[i].y += parts[i].vy * dt
        }
        parts.removeAll { $0.age >= $0.life }
        for (x, y) in bursts { burst(x, y) }

        if slamT > 0 { slamT -= dt }
        if crowdT > 0 { crowdT -= dt }
        if flashSky > 0 { flashSky -= rdt }
        if flash > 0 { flash -= dt }
        if var b = banner { b.t -= rdt; banner = b.t > 0 ? b : nil }

        let rate = 1 - exp(-rdt * (ball?.kind == .hr ? 5 : 2.6))
        cam.cx += (camT.cx - cam.cx) * rate; cam.cy += (camT.cy - cam.cy) * rate; cam.vw += (camT.vw - cam.vw) * rate
    }
}


extension Int {
    var ordinal: String {
        let suf = (11...13).contains(self % 100) ? "th" : ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][self % 10]
        return "\(self)\(suf)"
    }
}
