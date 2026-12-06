import SwiftUI

/// Mode picker for the watch and the iPhone.
struct ModeMenu: View {
    var engine: GameEngine = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var innings = GameEngine.shared.playInnings

    var body: some View {
        NavigationStack {
            List {
                Section("Ballpark") {
                    ForEach(allParks, id: \.id) { p in
                        Button {
                            engine.start(mode: engine.g.mode, park: p.id)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.city.capitalized).font(.headline)
                                    Text("vs \(p.rivalCity)").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                if engine.g.park == p.id { Image(systemName: "checkmark").foregroundStyle(.yellow) }
                            }
                        }
                    }
                }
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
                Section {
                    NavigationLink {
                        HitterPicker { i in
                            engine.derbyHitter = i
                            engine.start(mode: "derby")
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "flame.fill").frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Home Run Derby").font(.headline)
                                Text("Pick your hitter · 10 outs · Best: \(Shared.defaults.integer(forKey: "derbyBest"))").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                            if engine.g.mode == "derby" { Image(systemName: "checkmark").foregroundStyle(.yellow) }
                        }
                    }
                }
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
            engine.start(mode: mode, innings: mode == "play" ? innings : nil, park: engine.g.park)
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


/// Choose who hits in the Derby. Power hitters homer more; contact hitters
/// have a bigger sweet spot.
struct HitterPicker: View {
    var pick: (Int) -> Void
    var body: some View {
        List(0..<9, id: \.self) { i in
            let b = World.lineup(GameEngine.shared.g.park)[i]
            Button { pick(i) } label: {
                HStack(spacing: 10) {
                    Text("\(b.num)").font(.system(.body, design: .rounded).weight(.heavy)).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.name).font(.headline)
                        Text("\(b.style) · Power \(Int((b.pow * 10).rounded()))/10 · Timing \(timing(b))").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if GameEngine.shared.derbyHitter == i { Image(systemName: "checkmark").foregroundStyle(.yellow) }
                }
            }
        }
        .navigationTitle("Pick a hitter")
    }
    private func timing(_ b: Batter) -> String { b.w >= 0.07 ? "easy" : b.w >= 0.05 ? "medium" : "hard" }
}
