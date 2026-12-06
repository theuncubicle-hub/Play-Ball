import Foundation

// Easter eggs, holidays, birthday and real weather. Ported from the demo.
// Random eggs are rare: about one every 15–45 minutes the game is on screen,
// at most 6 a day. "Show Easter eggs often" in Settings makes them frequent
// for testing.

let eggNames: [(key: String, name: String)] = [
    ("runner", "Fan on the field"), ("beach", "Beach ball in the stands"), ("wave", "The wave"),
    ("stretch", "Seventh-inning stretch"), ("fancatch", "Fan catch"), ("brokenbat", "Broken bat"),
    ("proposal", "Proposal"), ("birthday", "Happy birthday"), ("opening", "Opening Day"),
    ("july4", "Fourth of July"), ("xmas", "Christmas"), ("newyear", "New Year’s"),
    ("raindelay", "Rain delay"), ("capshuffle", "Cap shuffle"), ("noise", "Make some noise"),
    ("blimp", "Blimp flyover")]

struct Egg {
    var type: String
    var t = 0.0, dur = 8.0
    var blocks = false
    // fan on the field
    var fan = P(x: 12, y: 150)
    var guards = [P(x: 204, y: 150), P(x: 196, y: 172), P(x: 8, y: 172)]
    var guardMv = [false, false, false]
    var tackled = false
    // beach ball
    var bx = 4.0, by = 100.0, guardX = 74.0, guardOn = false, grab = false
    // proposal / make some noise
    var yes = false, swelled = false
    // cap shuffle
    var ballCap = 0
    var swaps: [(Int, Int)] = []
    var pick: Int? = nil
    var res: String? = nil
    var resT = 0.0
    // blimp
    var msg = ""
}

enum Holiday {
    /// Which holiday (if any) the park dresses up for on `d`.
    static func today(_ d: Date = Date()) -> String? {
        let c = Calendar.current, m = c.component(.month, from: d), day = c.component(.day, from: d)
        if m == 1 && day == 1 { return "newyear" }
        if m == 12 && (day == 24 || day == 25) { return "xmas" }
        if m == 7 && day == 4 { return "july4" }
        if m == 3 || m == 4 {
            // Opening Day: the last Thursday of March.
            var comps = DateComponents(); comps.year = c.component(.year, from: d); comps.month = 3; comps.day = 31
            if let end = c.date(from: comps) {
                let back = (c.component(.weekday, from: end) - 5 + 7) % 7
                if let od = c.date(byAdding: .day, value: -back, to: end), c.isDate(od, inSameDayAs: d) { return "opening" }
            }
        }
        return nil
    }
}

extension GameEngine {
    var holiday: String? { testHoliday ?? Holiday.today() }
    var effWeather: String { testStorm > 0 ? "storm" : weather }

    static var foundEggs: Set<String> { Set(Shared.defaults.stringArray(forKey: Shared.Key.eggsFound) ?? []) }

    func markFound(_ k: String) {
        var f = GameEngine.foundEggs
        guard !f.contains(k) else { return }
        f.insert(k); Shared.defaults.set(Array(f).sorted(), forKey: Shared.Key.eggsFound)
        onEggFound?()
    }

    var eggsOften: Bool { Shared.defaults.bool(forKey: Shared.Key.eggsOften) }
    private var soundOn: Bool { Shared.defaults.object(forKey: Shared.Key.sound) as? Bool ?? true }

    var quietNow: Bool {
        ball == nil && queue.isEmpty && !runners.contains { $0.moving } && flash <= 0 && winShow == nil && !loseShow
            && egg?.blocks != true && upitch == nil && pst?.phase != "meter" && g.mode != "derby" && !g.final
    }

    func startEgg(_ k: String) {
        var E = Egg(type: k)
        switch k {
        case "runner": E.dur = 15; E.blocks = true; say("Fan on the field!"); emit(.cheer(0.3, 6))
        case "beach": E.dur = 13
        case "wave": E.dur = 9; emit(.cheer(0.2, 8))
        case "stretch":
            guard soundOn else { return }
            E.dur = 13; E.blocks = true; emit(.sfx("organ")); say("Seventh-inning stretch")
        case "fancatch": E.dur = 6.5; emit(.cheer(0.28, 3)); say("What a grab!")
        case "brokenbat": E.dur = 3; say("Broken bat!"); emit(.sfx("thud"))
        case "proposal": E.dur = 11.5; E.blocks = true
        case "birthday": E.dur = 9; for i in 0..<9 { later(0.3 + Double(i) * 0.5) { [self] in launch() } }; emit(.cheer(0.3, 4)); say("Happy birthday!")
        case "july4": E.dur = 7; for i in 0..<12 { later(0.2 + Double(i) * 0.35) { [self] in launch() } }; emit(.cheer(0.3, 4)); say("Happy Fourth of July!")
        case "xmas": E.dur = 7; say("Merry Christmas!")
        case "newyear":
            E.dur = 10
            later(3.2) { [self] in for i in 0..<20 { later(Double(i) * 0.2) { [self] in launch() } }; emit(.cheer(0.4, 5)) }
        case "opening": E.dur = 6; say("Opening Day"); emit(.cheer(0.25, 3))
        case "raindelay": E.dur = 9999; E.blocks = true; say("Rain delay")
        case "capshuffle":
            E.dur = 16; E.blocks = true; E.ballCap = Int(rnd() * 3) % 3
            E.swaps = (0..<6).map { _ in let a = Int(rnd() * 3) % 3; return (a, (a + 1 + Int(rnd() * 2)) % 3) }
            say("Cap shuffle: follow the ball")
        case "noise": E.dur = 7.5; emit(.cheer(0.12, 1))
        case "blimp":
            E.dur = 20
            E.msg = holiday == "july4" ? "HAPPY 4TH OF JULY!" : holiday == "xmas" ? "MERRY CHRISTMAS!" : holiday == "newyear" ? "HAPPY NEW YEAR!" : "HAVE A GREAT DAY!"
        default: break
        }
        egg = E; markFound(k)
    }

    func endEgg() { if egg?.type == "raindelay" { tarp = min(tarp, 1) }; if testHoliday == egg?.type { testHoliday = nil }; egg = nil }

    /// Tap during a rain delay: the crew pulls the tarp and you play on in the rain.
    func playThroughRain() {
        rainPlay = true; egg = nil; say("Playing through the rain"); emit(.cheer(0.25, 2))
    }

    /// Positions of the 3 caps on the left board right now.
    func capPositions(_ E: Egg) -> (p: [Int], anim: (sw: (Int, Int), f: Double)?) {
        var p = [0, 1, 2]; let sw = E.t - 1.8
        var anim: (sw: (Int, Int), f: Double)? = nil
        if sw > 0 {
            let n = min(E.swaps.count, Int(sw / 0.55))
            for i in 0..<n { let (a, b) = E.swaps[i]; let ia = p.firstIndex(of: a)!, ib = p.firstIndex(of: b)!; p[ia] = b; p[ib] = a }
            if n < E.swaps.count { anim = (E.swaps[n], (sw - Double(n) * 0.55) / 0.55) }
        }
        return (p, anim)
    }

    /// Tap on the caps (world coordinates). Returns true if the tap was used.
    @discardableResult func capTap(_ w: P) -> Bool {
        guard var E = egg, E.type == "capshuffle", E.res == nil else { return false }
        if w.y < 60 || w.y > 94 || w.x < 14 || w.x > 98 { return true }
        if E.t < 1.8 + Double(E.swaps.count) * 0.55 { return true }
        let slot = w.x < 47 ? 0 : w.x < 65 ? 1 : 2
        let pick = capPositions(E).p[slot]
        E.pick = pick; E.res = pick == E.ballCap ? "win" : "lose"; E.resT = E.t; egg = E
        if E.res == "win" { emit(.cheer(0.3, 2)); launch(); emit(.haptic(.homer)) } else { emit(.sfx("boo")) }
        return true
    }

    private func dayKey(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
    }

    func eggUpdate(_ dt: Double, date: Date) {
        let today = dayKey(date)
        // Holiday and birthday: once a day, at the first quiet moment.
        if egg == nil && pendingEgg == nil && quietNow {
            if let h = holiday, Shared.defaults.string(forKey: "holidayShown") != today + h {
                Shared.defaults.set(today + h, forKey: "holidayShown"); pendingEgg = h
            } else if Shared.defaults.bool(forKey: Shared.Key.birthdayOn) {
                let c = Calendar.current
                if c.component(.month, from: date) == Shared.defaults.integer(forKey: Shared.Key.birthdayMonth),
                   c.component(.day, from: date) == Shared.defaults.integer(forKey: Shared.Key.birthdayDay),
                   Shared.defaults.string(forKey: "birthdayShown") != today {
                    Shared.defaults.set(today, forKey: "birthdayShown"); pendingEgg = "birthday"
                }
            }
        }
        // Seventh-inning stretch: start of the 7th, auto-play only, sound on.
        if g.auto && g.inn == 7 && stretchInning != g.inn && takeover == nil && soundOn && egg == nil && pendingEgg == nil && quietNow {
            stretchInning = 7; pendingEgg = "stretch"
        }
        if g.inn < 7 { stretchInning = -1 }
        if let k = pendingEgg, egg == nil, quietNow { pendingEgg = nil; startEgg(k) }

        // Random eggs. Testing mode: every 20–30 s, any of the 16, unfound ones first.
        if egg == nil && pendingEgg == nil && forceEgg == nil && g.mode != "derby" && !g.final {
            if eggTimer <= 0 { eggTimer = eggsOften ? 20 + rnd() * 10 : 900 + rnd() * 1800 }
            eggTimer -= dt
            if eggTimer <= 0 {
                let countKey = "eggsToday", used = Shared.defaults.string(forKey: "eggsDay") == today ? Shared.defaults.integer(forKey: countKey) : 0
                if eggsOften {
                    var pool = eggNames.map { $0.key }
                    if !(soundOn && g.auto && takeover == nil) { pool.removeAll { $0 == "stretch" } }
                    if g.mode == "play" && g.top { pool.removeAll { $0 == "fancatch" || $0 == "brokenbat" } }
                    let unfound = pool.filter { !GameEngine.foundEggs.contains($0) }
                    let pickFrom = unfound.isEmpty ? pool : unfound
                    let k = pickFrom[Int(rnd() * Double(pickFrom.count)) % pickFrom.count]
                    switch k {
                    case "fancatch", "brokenbat": forceEgg = k
                    case "raindelay": testStorm = 60
                    case "opening", "july4", "xmas", "newyear": testHoliday = k; pendingEgg = k
                    default: pendingEgg = k
                    }
                } else if used < 6 {
                    Shared.defaults.set(today, forKey: "eggsDay"); Shared.defaults.set(used + 1, forKey: countKey)
                    let pool = ["runner", "beach", "wave", "proposal", "capshuffle", "noise", "blimp", "fancatch", "brokenbat"]
                    let k = pool[Int(rnd() * Double(pool.count)) % pool.count]
                    if k == "fancatch" || k == "brokenbat" { if g.mode != "play" || !g.top { forceEgg = k } } else { pendingEgg = k }
                }
            }
        }
        if testStorm > 0 { testStorm -= dt }

        // Weather: heavy rain brings out the tarp unless you've chosen to play through.
        if effWeather != "storm" { rainPlay = false }
        if effWeather == "storm" && !rainPlay {
            if egg == nil && tarp < 1 && quietNow { startEgg("raindelay") }
            if egg?.type == "raindelay" { tarp = min(1, tarp + dt / 4.5) }
        } else {
            if egg?.type == "raindelay" { egg = nil; say("Play resumes") }
            if tarp > 0 { tarp = max(0, tarp - dt / 3) }
        }
        if let b = barrel { barrel = b + dt > 6 ? nil : b + dt }
        if holiday == "xmas" || effWeather == "snow" {
            while snow.count < 140 { snow.append((rnd() * 208, -60 + rnd() * 300, 6 + rnd() * 6, rnd() * 6)) }
            for i in snow.indices {
                snow[i].y += snow[i].v * dt; snow[i].x += sin(now * 1.5 + snow[i].ph) * dt * 2
                if snow[i].y > 248 { snow[i].y = -60; snow[i].x = rnd() * 208 }
            }
        } else { snow = [] }
        if effWeather == "rain" || effWeather == "storm" {
            let want = effWeather == "storm" ? 220 : 110
            while rain.count < want { rain.append((rnd() * 230, -60 + rnd() * 308)) }
            for i in rain.indices { rain[i].y += 160 * dt; rain[i].x -= 30 * dt; if rain[i].y > 248 { rain[i].y = -60; rain[i].x = rnd() * 230 } }
        } else { rain = [] }

        guard var E = egg else { return }
        E.t += dt
        switch E.type {
        case "runner":
            let W: [P] = [P(x: 12, y: 150), P(x: 46, y: 138), P(x: 78, y: 154), P(x: 104, y: 140), P(x: 130, y: 152), P(x: 110, y: 162)]
            let T = 6.4
            if E.t < T {
                let p = E.t / T * Double(W.count - 1), i = min(W.count - 2, Int(p)), f = p - Double(i)
                E.fan = P(x: lerp(W[i].x, W[i + 1].x, f), y: lerp(W[i].y, W[i + 1].y, f)); crowdT = max(crowdT, 1.2)
            }
            for i in 0..<3 {
                var tx: Double, ty: Double, sp: Double
                if E.t < 1.4 { tx = E.guards[i].x; ty = E.guards[i].y; sp = 0 }
                else if E.t < T + 0.3 { tx = E.fan.x + [-2, 2, 0][i]; ty = E.fan.y + [0, 1, -1.5][i]; sp = E.t < T - 1 ? 19 : 30 }
                else if E.t < T + 2 { tx = E.fan.x + [-2.5, 2.5, 0][i]; ty = E.fan.y + [0, 0, -1.5][i]; sp = 30 }
                else { tx = i < 2 ? 230 : E.fan.x - 30; ty = i < 2 ? E.fan.y + (i == 1 ? 1.5 : -1.5) : 175; sp = 14 }
                let dx = tx - E.guards[i].x, dy = ty - E.guards[i].y, D = hypot(dx, dy)
                E.guardMv[i] = D > 0.4
                if D > 0.01 { let st = min(D, sp * dt); E.guards[i] = P(x: E.guards[i].x + dx / D * st, y: E.guards[i].y + dy / D * st) }
            }
            if E.t >= T && !E.tackled { E.tackled = true; emit(.sfx("thud")); emit(.cheer(0.35, 3)); emit(.haptic(.hit)) }
            if E.t > T + 2 { E.fan = P(x: (E.guards[0].x + E.guards[1].x) / 2, y: (E.guards[0].y + E.guards[1].y) / 2) }
        case "beach":
            if !E.grab {
                E.bx = min(58, 4 + E.t * 6.5); E.by = 100.5 - abs(sin(E.t * 3.2)) * 6
                if E.t > 6 { E.guardOn = true }
                if E.guardOn { E.guardX = max(60, E.guardX - dt * 6) }
                if E.t > 9.2 { E.grab = true; emit(.sfx("boo")); say("Security took the beach ball") }
            } else { E.guardX += dt * 7; E.bx = E.guardX; E.by = 101 }
        case "proposal":
            if E.t >= 6.8 && !E.yes { E.yes = true; emit(.cheer(0.42, 4)); emit(.haptic(.homer)); for i in 0..<5 { later(Double(i) * 0.35) { [self] in launch() } }; say("She said yes!") }
        case "noise":
            let lv = E.t < 2.4 ? 0 : clamp((E.t - 2.4) / 4)
            crowdT = max(crowdT, 0.4 + lv)
            if E.t > 2.4 && !E.swelled { E.swelled = true; emit(.cheer(0.45, 5.5)) }
        case "capshuffle":
            if E.res != nil && E.t - E.resT > 2.6 { egg = nil; return }
            if E.res == nil && E.t > 14 { E.res = "lose"; E.resT = E.t }
        default: break
        }
        egg = E
        if E.t >= E.dur { endEgg() }
    }
}
