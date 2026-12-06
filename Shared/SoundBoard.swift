import AVFoundation
import Foundation
#if os(watchOS)
import WatchKit
#else
import UIKit
#endif

/// Plays the game's sounds and haptics. Sounds are short WAVs rendered from
/// the demo's synth; the crowd is a looping bed whose volume swells on cheers.
final class SoundBoard {
    static let shared = SoundBoard()
    private var pools: [String: [AVAudioPlayer]] = [:]
    private var crowd: AVAudioPlayer?
    private var cheer: (start: Double, amt: Double, dur: Double, from: Double)? = nil
    private var level = 0.05
    private var ready = false

    private var soundOn: Bool { Shared.defaults.object(forKey: Shared.Key.sound) as? Bool ?? true }
    private var hapticsOn: Bool { Shared.defaults.object(forKey: Shared.Key.haptics) as? Bool ?? true }

    private let gains: [String: Float] = ["whoosh": 0.55, "crack": 1.0, "pop": 0.5, "boom": 0.8, "launch": 0.18, "organ": 0.7, "boo": 0.6, "thud": 0.8, "horn": 0.7, "splash": 0.8]

    func wake() { setUp() }

    private func setUp() {
        guard !ready else { return }
        ready = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        for (name, _) in gains {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { continue }
            pools[name] = (0..<(name == "boom" || name == "launch" ? 4 : name == "organ" ? 1 : 2)).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url); p?.prepareToPlay(); return p
            }
        }
        if let url = Bundle.main.url(forResource: "crowd", withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) {
            p.numberOfLoops = -1; p.volume = 0; p.prepareToPlay(); p.play(); crowd = p
        }
    }

    private func play(_ name: String) {
        guard soundOn, let pool = pools[name], let p = pool.first(where: { !$0.isPlaying }) ?? pool.first else { return }
        p.currentTime = 0; p.volume = gains[name] ?? 1; p.play()
    }

    func handle(_ events: inout [GameEvent], now: Double) {
        setUp()
        for e in events {
            switch e {
            case .whoosh: play("whoosh")
            case .crack: play("crack")
            case .pop: play("pop")
            case .boom: play("boom")
            case .launch: play("launch")
            case .sfx(let name): play(name)
            case .cheer(let amt, let dur): cheer = (now, amt, dur, level)
            case .haptic(let k): haptic(k)
            }
        }
        events.removeAll()
        // Crowd bed
        if let c = cheer {
            let t = now - c.start
            if t < 0.4 { level = c.from + (c.amt - c.from) * t / 0.4 }
            else if t < c.dur { level = c.amt + (0.05 - c.amt) * (t - 0.4) / max(0.01, c.dur - 0.4) }
            else { level = 0.05; cheer = nil }
        }
        crowd?.volume = soundOn ? Float(min(1, level * 2.2)) : 0
    }

    private func haptic(_ k: HapticKind) {
        guard hapticsOn else { return }
        let seq: [(Double, Int)]
        switch k {
        case .tap: seq = [(0, 0)]
        case .hit: seq = [(0, 1)]
        case .homer: seq = [(0, 2), (0.25, 0)]
        case .bigHomer: seq = [(0, 2), (0.25, 1), (0.5, 2)]
        case .slam: seq = [(0, 2), (0.2, 1), (0.4, 2), (0.6, 1), (0.8, 2), (1.1, 3)]
        case .win: seq = [(0, 3), (0.3, 2), (0.6, 3)]
        }
        for (d, kind) in seq { DispatchQueue.main.asyncAfter(deadline: .now() + d) { Self.buzz(kind) } }
    }

    private static func buzz(_ kind: Int) {
        #if os(watchOS)
        let types: [WKHapticType] = [.click, .directionUp, .success, .notification]
        WKInterfaceDevice.current().play(types[kind])
        #else
        switch kind {
        case 0: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case 1: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case 2: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        default: UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }
}
