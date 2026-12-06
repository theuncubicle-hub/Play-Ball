import SwiftUI

/// Mode picker for the watch and the iPhone.
struct ModeMenu: View {
    var engine: GameEngine = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var innings = GameEngine.shared.playInnings

    var body: some View {
        NavigationStack {
            List {
                row("Single Game", "baseball.fill", "Auto-play all hour. Tap to bat.", mode: "single")
                Section {
                    row("Play Ball", "figure.baseball", "You pitch the top, you bat the bottom.", mode: "play")
                    Picker("Innings", selection: $innings) {
                        Text("3").tag(3); Text("5").tag(5); Text("9").tag(9)
                    }
                    #if os(iOS)
                    .pickerStyle(.segmented)
                    #endif
                }
                row("Home Run Derby", "flame.fill", "10 outs. Best round: \(Shared.defaults.integer(forKey: "derbyBest"))", mode: "derby")
                row("Full Season", "calendar", "162 games · Game \(engine.g.seasonGame) · \(engine.g.seasonW)-\(engine.g.seasonL)", mode: "season")
            }
            .navigationTitle("Modes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private func row(_ title: String, _ icon: String, _ sub: String, mode: String) -> some View {
        Button {
            engine.start(mode: mode, innings: mode == "play" ? innings : nil)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if engine.g.mode == mode { Image(systemName: "checkmark").foregroundStyle(.yellow) }
            }
        }
    }
}
