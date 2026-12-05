import SwiftUI

@main
struct PlayBallWatchApp: App {
    init() { SettingsSync.shared.start() }
    var body: some Scene {
        WindowGroup { WatchRootView() }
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
