import SwiftUI

@main
struct PlayBallWatchApp: App {
    @Environment(\.scenePhase) private var phase
    init() { ShotMode.prepare(); SettingsSync.shared.start() }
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
            GameView(sky: sky, onMenu: { showMenu = true }, menuCorner: true)
                .ignoresSafeArea()
            // Menu icon in the sky, top-left. The whole corner is the tap target
            // (handled by the game view, so the field's touch handling can't eat it).
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(.black.opacity(0.4)))
                .padding(.leading, 12).padding(.top, 24)
                .allowsHitTesting(false)
                .ignoresSafeArea()
        }
        .background(Color.black)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showMenu) { ModeMenu() }
        .onAppear {
            ShotMode.stage()
            if ShotMode.scene == "menu" { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { showMenu = true } }
        }
    }
}
