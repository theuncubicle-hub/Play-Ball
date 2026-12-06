import Foundation
#if canImport(WatchConnectivity)
import WatchConnectivity
import WidgetKit

/// Keeps settings the same on iPhone and Apple Watch.
final class SettingsSync: NSObject, WCSessionDelegate {
    static let shared = SettingsSync()

    private var gameData: Data? = Shared.defaults.data(forKey: "gameSnapshot")

    func start() {
        GameEngine.shared.onPublish = { [weak self] d in self?.pushGame(d) }
        GameEngine.shared.onEggFound = { [weak self] in DispatchQueue.main.async { self?.push() } }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        var ctx: [String: Any] = [:]
        for k in Shared.syncedKeys { if let v = Shared.defaults.object(forKey: k) { ctx[k] = v } }
        if let gameData { ctx["game"] = gameData }
        try? WCSession.default.updateApplicationContext(ctx)
    }

    /// The app is leaving the screen: save, hand off and refresh complications.
    func appWillLeave() {
        GameEngine.shared.forcePublish()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Hand-off: the latest game goes to the other device right away when it's
    /// open, and is waiting for it otherwise.
    func pushGame(_ d: Data) {
        gameData = d
        push()
        if WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable {
            WCSession.default.sendMessage(["game": d], replyHandler: nil, errorHandler: nil)
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { apply(message) }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        apply(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    private func apply(_ ctx: [String: Any]) {
        guard !ctx.isEmpty else { return }
        DispatchQueue.main.async {
            for (k, v) in ctx where Shared.syncedKeys.contains(k) {
                if k == Shared.Key.eggsFound, let theirs = v as? [String] {
                    // Eggs found on either device count on both.
                    let mine = Shared.defaults.stringArray(forKey: k) ?? []
                    Shared.defaults.set(Array(Set(mine).union(theirs)).sorted(), forKey: k)
                } else { Shared.defaults.set(v, forKey: k) }
            }
            if let d = ctx["game"] as? Data, let snap = try? JSONDecoder().decode(GameSnapshot.self, from: d), snap.ts > GameEngine.shared.lastTs + 0.5 {
                GameEngine.shared.pendingSnapshot = snap
                // Keep it on disk too, so the complication and the next launch
                // pick up the game even if the app never comes on screen.
                let stored = Shared.defaults.data(forKey: "gameSnapshot").flatMap { try? JSONDecoder().decode(GameSnapshot.self, from: $0) }
                if (stored?.ts ?? 0) < snap.ts { Shared.defaults.set(d, forKey: "gameSnapshot") }
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    #endif
}
#endif
