import SwiftUI

@main
struct PlayBallWatchApp: App {
    @Environment(\.scenePhase) private var phase
    init() { SettingsSync.shared.start() }
    var body: some Scene {
        WindowGroup { WatchRootView() }
            .onChange(of: phase) { _, p in if p != .active { SettingsSync.shared.appWillLeave() } }
            // Lets the iPhone hand the game over even while the watch app is closed.
            .backgroundTask(.watchConnectivity) { }
    }
}

struct WatchRootView: View {
    @AppStorage(Shared.Key.sky, store: Shared.defaults) private var sky: SkyMode = .realTime
    var body: some View {
        GameView(sky: sky)
            .ignoresSafeArea()
            .background(Color.black)
            .toolbar(.hidden, for: .navigationBar)
    }
}
