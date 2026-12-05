import Foundation
#if canImport(WatchConnectivity)
import WatchConnectivity

/// Keeps settings the same on iPhone and Apple Watch.
final class SettingsSync: NSObject, WCSessionDelegate {
    static let shared = SettingsSync()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        var ctx: [String: Any] = [:]
        for k in Shared.syncedKeys { if let v = Shared.defaults.object(forKey: k) { ctx[k] = v } }
        try? WCSession.default.updateApplicationContext(ctx)
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        apply(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    private func apply(_ ctx: [String: Any]) {
        guard !ctx.isEmpty else { return }
        DispatchQueue.main.async {
            for (k, v) in ctx where Shared.syncedKeys.contains(k) { Shared.defaults.set(v, forKey: k) }
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    #endif
}
#endif
