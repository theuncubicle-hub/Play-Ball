import Foundation

/// App Store screenshot staging. Only active when the app is launched with
/// `-shot <scene>` (the simulator run in CI does this); it never runs for players.
///   -shot hr|game|menu   -shotPark la|sf|nyb|bos|chi|atl|den   -shotSky day|night
enum ShotMode {
    static var scene: String? { UserDefaults.standard.string(forKey: "shot") }

    /// `-shotClock 22:00` freezes the scoreboard clock at that time today (screenshots/video only).
    static let clock: Date? = {
        guard scene != nil, let s = UserDefaults.standard.string(forKey: "shotClock") else { return nil }
        let p = s.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date())
    }()

    /// Settings, before any view reads them.
    static func prepare() {
        guard scene != nil else { return }
        let d = UserDefaults.standard
        Shared.defaults.set(false, forKey: Shared.Key.sound)
        Shared.defaults.set(false, forKey: Shared.Key.realWeather)
        Shared.defaults.set(false, forKey: Shared.Key.eggsOften)
        let night = d.string(forKey: "shotSky") == "night"
        Shared.defaults.set((night ? SkyMode.alwaysNight : SkyMode.alwaysDay).rawValue, forKey: Shared.Key.sky)
        if let p = d.string(forKey: "shotPark") { Shared.defaults.set(p, forKey: Shared.Key.park) }
    }

    /// A believable mid-game moment, then (for "hr") a home run on the next pitch.
    static func stage() {
        guard let scene else { return }
        let park = UserDefaults.standard.string(forKey: "shotPark") ?? "la"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let e = GameEngine.shared
            e.sky = UserDefaults.standard.string(forKey: "shotSky") == "night" ? .alwaysNight : .alwaysDay
            e.weather = "clear"
            e.start(mode: "season", park: park)
            var g = e.g
            g.inn = 6; g.top = false; g.outs = 1; g.b = 1; g.s = 1
            g.lineThem = [0, 1, 0, 0, 2, 0, 0, 0, 0]; g.lineUs = [1, 0, 0, 2, 0, 0, 0, 0, 0]
            g.them = 3; g.us = 3; g.hitsThem = 7; g.hitsUs = 8
            g.bi = 3; g.ab = [3, 2, 2, 2, 2, 2, 2, 2, 2]; g.h = [1, 1, 1, 2, 1, 0, 1, 1, 0]; g.hr = [0, 0, 1, 1, 0, 0, 0, 0, 0]
            g.seasonW = 88; g.seasonL = 61
            e.g = g
            e.wait = scene == "hr" ? 99 : 2.0
            // The home run comes at a fixed moment (6 s after launch) so the capture can catch it.
            if scene == "hr" { DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { e.forceHR = true; e.wait = 0.1 } }
        }
    }
}
