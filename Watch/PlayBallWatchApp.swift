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
    @State private var showMenu = false
    var body: some View {
        ZStack(alignment: .topLeading) {
            GameView(sky: sky, onMenu: { showMenu = true })
                .ignoresSafeArea()
            // Small menu button in the sky, top-left.
            Button { showMenu = true } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.black.opacity(0.35)))
            }
            .buttonStyle(.plain)
            .padding(.leading, 6)
        }
        .background(Color.black)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showMenu) { ModeMenu() }
    }
}
