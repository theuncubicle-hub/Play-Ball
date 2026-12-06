import Foundation

// Game state shared by the app and the complications, plus a deterministic
// simulator: given a saved game and its time, anyone (watch app, iPhone app,
// complication) works out the same score for any later moment. That keeps the
// game "playing" in real time even when no screen is showing it.

struct GameState: Codable, Equatable {
    var inn = 1, outs = 0, b = 0, s = 0, us = 0, them = 0
    var bases = [false, false, false]
    var final = false, walk = false
    var bi = 0, paDone = false
    // Box score
    var lineThem = [Int](repeating: 0, count: 9), lineUs = [Int](repeating: 0, count: 9)
    var hitsThem = 0, hitsUs = 0, errThem = 0, errUs = 0
    var ab = [Int](repeating: 0, count: 9), h = [Int](repeating: 0, count: 9), hr = [Int](repeating: 0, count: 9)
    // Modes: "single", "play" (you bat and pitch), "derby", "season"
    var mode = "single", N = 9
    var top = false, vbi = 0, paTop = false
    var seasonW = 0, seasonL = 0
    var park = "la"
    var auto: Bool { mode == "single" || mode == "season" }
    var seasonGame: Int { seasonW + seasonL + 1 }
}

struct GameSnapshot: Codable { var ts: Double; var state: GameState }

/// Fictional season numbers shown on the iPhone batter card.
/// Season numbers by slot; each team's own numbers vary a little from these.
let lineupInfo: [(pos: String, avg: Int, hr: Int)] = [("2B", 302, 9), ("RF", 291, 18), ("3B", 268, 27), ("1B", 254, 38), ("LF", 277, 21), ("SS", 281, 16), ("C", 296, 7), ("DH", 247, 31), ("CF", 309, 4)]


/// The 7 parks: your team is the home team in that city, against its rival.
struct ParkInfo { let id, city, abbr, rival, rivalCity: String }
let allParks: [ParkInfo] = [
    ParkInfo(id: "la", city: "LOS ANGELES", abbr: "LA", rival: "SF", rivalCity: "San Francisco"),
    ParkInfo(id: "sf", city: "SAN FRANCISCO", abbr: "SF", rival: "LA", rivalCity: "Los Angeles"),
    ParkInfo(id: "nyb", city: "NEW YORK", abbr: "NY", rival: "BOS", rivalCity: "Boston"),
    ParkInfo(id: "bos", city: "BOSTON", abbr: "BOS", rival: "NY", rivalCity: "New York"),
    ParkInfo(id: "chi", city: "CHICAGO", abbr: "CHI", rival: "STL", rivalCity: "St. Louis"),
    ParkInfo(id: "atl", city: "ATLANTA", abbr: "ATL", rival: "PHI", rivalCity: "Philadelphia"),
    ParkInfo(id: "den", city: "DENVER", abbr: "DEN", rival: "ARI", rivalCity: "Arizona")]
func parkInfo(_ id: String) -> ParkInfo { allParks.first { $0.id == id } ?? allParks[0] }
/// Thin air: home runs fly a little more often at a mile high.
func parkHRBoost(_ id: String) -> Double { id == "den" ? 1.3 : 1 }

/// Batting power for the 9 hitters (same order as the lineup).
let lineupPower: [Double] = [0.35, 0.5, 0.8, 1, 0.65, 0.55, 0.3, 0.9, 0.25]  // cleanup (4th) is the power bat in every park

struct SplitMix { var s: UInt64
    mutating func next() -> Double { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; z ^= z >> 31; return Double(z >> 11) / 9007199254740992.0 }
}

enum GameSim {
    /// Average real seconds per pitch in auto-play, and the pause between games.
    static let pitchSeconds = 3.2
    static let betweenGames = 12.0

    /// The state `seconds` after `snap` was saved. Same inputs, same answer.
    static func state(from snap: GameSnapshot, at date: Date) -> GameState {
        var g = snap.state
        // Play Ball and the Derby wait for you; only auto-play keeps going.
        guard g.auto else { return g }
        var rng = SplitMix(s: UInt64(max(0, snap.ts * 1000)))
        let end = date.timeIntervalSince1970
        var tp = snap.ts
        var nextHour = StadiumText.nextTopOfHour(after: Date(timeIntervalSince1970: snap.ts)).timeIntervalSince1970
        var guardCount = 0
        while tp + pitchSeconds <= end && guardCount < 20000 {
            guardCount += 1
            if tp >= nextHour {
                // Top of the hour: the home team goes deep, every time.
                nextHour += 3600
                if g.final { g = newGame(&rng, after: g) }
                if g.paDone { g.bi = (g.bi + 1) % 9; g.paDone = false }
                g.ab[g.bi] += 1; g.h[g.bi] += 1; g.hr[g.bi] += 1; g.hitsUs += 1; advance(&g, 4); g.b = 0; g.s = 0; g.paDone = true; walkoff(&g)
                tp += pitchSeconds * 3; continue
            }
            if g.final { tp += betweenGames; g = newGame(&rng, after: g); continue }
            pitch(&g, &rng); tp += pitchSeconds
        }
        return g
    }

    static func pois(_ m: Double, _ r: inout SplitMix) -> Int { let L = exp(-m); var k = 0; var p = 1.0; repeat { k += 1; p *= r.next() } while p > L; return k - 1 }

    /// A fresh game in the same mode, carrying the season record forward.
    static func newGame(_ r: inout SplitMix, after old: GameState) -> GameState {
        var g = GameState(); let first = pois(0.5, &r); g.them = first; g.lineThem[0] = first; g.hitsThem = first + pois(0.5, &r)
        carry(&g, from: old); return g
    }

    static func carry(_ g: inout GameState, from old: GameState) {
        g.mode = old.mode; g.N = old.N; g.seasonW = old.seasonW; g.seasonL = old.seasonL; g.park = old.park
        if old.final && old.mode == "season" {
            if old.us > old.them { g.seasonW += 1 } else { g.seasonL += 1 }
            if g.seasonW + g.seasonL >= 162 { g.seasonW = 0; g.seasonL = 0 }
        }
    }

    static func pitch(_ g: inout GameState, _ r: inout SplitMix) {
        if g.paDone { g.bi = (g.bi + 1) % 9; g.paDone = false }
        let pHR = 0.0075 * (0.5 + lineupPower[g.bi]) * parkHRBoost(g.park), x = r.next()
        if x < pHR {
            if g.park == "bos" && r.next() < 0.2 {   // off the tall wall: double
                g.ab[g.bi] += 1; g.h[g.bi] += 1; g.hitsUs += 1; advance(&g, 2); g.b = 0; g.s = 0; g.paDone = true; walkoff(&g); return
            }
            g.ab[g.bi] += 1; g.h[g.bi] += 1; g.hr[g.bi] += 1; g.hitsUs += 1; advance(&g, 4); g.b = 0; g.s = 0; g.paDone = true; walkoff(&g); return
        }
        if x < pHR + 0.17 {
            g.b = 0; g.s = 0; g.paDone = true; g.ab[g.bi] += 1
            let q = r.next()
            if q < 0.46 { if r.next() < 0.24 { g.h[g.bi] += 1; g.hitsUs += 1; advance(&g, 1); walkoff(&g) } else { out(&g) } }
            else if r.next() < 0.32 { let z = r.next(); g.h[g.bi] += 1; g.hitsUs += 1; advance(&g, z < 0.7 ? 1 : z < 0.95 ? 2 : 3); walkoff(&g) }
            else { out(&g) }
            return
        }
        let y = x - pHR - 0.17
        if y < 0.36 { g.b += 1 } else if y < 0.65 { g.s += 1 } else if g.s < 2 { g.s += 1 }
        if g.b >= 4 { g.b = 0; g.s = 0; g.paDone = true; walk(&g); walkoff(&g) }
        else if g.s >= 3 { g.ab[g.bi] += 1; g.b = 0; g.s = 0; g.paDone = true; out(&g) }
    }

    static func advance(_ g: inout GameState, _ n: Int) {
        var runs = 0; var nb = [false, false, false]
        for i in stride(from: 2, through: 0, by: -1) where g.bases[i] { let to = i + 1 + n; if to >= 4 { runs += 1 } else { nb[to - 1] = true } }
        if n < 4 { nb[n - 1] = true } else { runs += 1 }
        g.bases = nb; g.us += runs; g.lineUs[min(8, g.inn - 1)] += runs
    }

    static func walk(_ g: inout GameState) {
        var runs = 0
        if g.bases[0] { if g.bases[1] { if g.bases[2] { runs = 1 }; g.bases[2] = true }; g.bases[1] = true }
        g.bases[0] = true; g.us += runs; g.lineUs[min(8, g.inn - 1)] += runs
    }

    static func walkoff(_ g: inout GameState) { if g.inn >= 9 && g.us > g.them { g.walk = true; g.final = true } }

    static func out(_ g: inout GameState) {
        g.outs += 1
        guard g.outs >= 3 else { return }
        g.outs = 0; g.paDone = true; g.bases = [false, false, false]
        if g.inn >= 9 && g.us != g.them { g.final = true; return }
        // The visitors' half is simulated in one step, like the live game.
        var r = SplitMix(s: UInt64(g.inn * 7919 + g.us * 31 + g.them * 17 + g.hitsUs * 3))
        g.inn += 1; let add = pois(0.5, &r); g.them += add
        if g.inn <= 9 { g.lineThem[g.inn - 1] = add }; g.hitsThem += add + pois(0.5, &r)
        if g.inn >= 9 && g.us > g.them { g.final = true }
    }
}

func teamStats(_ team: String, _ i: Int) -> (pos: String, avg: Int, hr: Int) {
    let h = team.unicodeScalars.reduce(0) { $0 + Int($1.value) }, b = lineupInfo[i]
    return (b.pos, b.avg + ((h + i * 7) % 21) - 10, max(2, b.hr + ((h + i * 3) % 9) - 4))
}
