import SwiftUI

@main
struct PlayBallApp: App {
    @Environment(\.scenePhase) private var phase
    init() { SettingsSync.shared.start() }
    var body: some Scene {
        WindowGroup { HomeView().preferredColorScheme(.dark) }
            .onChange(of: phase) { _, p in if p != .active { SettingsSync.shared.appWillLeave() } }
    }
}

private let gold = Color(red: 0.95, green: 0.76, blue: 0.19)
private let panel = Color(red: 0.043, green: 0.078, blue: 0.149)
private let muted = Color(red: 0.56, green: 0.63, blue: 0.75)

struct HomeView: View {
    @AppStorage(Shared.Key.sky, store: Shared.defaults) private var sky: SkyMode = .realTime
    @State private var showSettings = false
    @State private var showMenu = false

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack {
                Color(red: 0.02, green: 0.027, blue: 0.05).ignoresSafeArea()
                if landscape {
                    HStack(spacing: 12) {
                        field
                        VStack(spacing: 10) {
                            topBar
                            BoxScoreView()
                            BatterCardView()
                            hint
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: 520)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                } else {
                    VStack(spacing: 10) {
                        topBar
                        BoxScoreView()
                        BatterCardView()
                        // The field fills all the space left; extra height becomes sky.
                        GameView(sky: sky)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showMenu) { ModesSheet().presentationDetents([.medium]) }
    }

    private var field: some View {
        GameView(sky: sky)
            .aspectRatio(208.0 / 256.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var hint: some View {
        Text("Tap the field to swing · iPhone ⇄ Watch hand-off")
            .font(.footnote).foregroundStyle(muted)
    }

    private var topBar: some View {
        HStack {
            circleButton("line.3.horizontal") { showMenu = true }
            Spacer()
            Text("Single Game · Los Angeles").font(.headline)
            Spacer()
            circleButton("gearshape.fill") { showSettings = true }
        }
        .padding(.top, 4)
    }

    private func circleButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(Circle().fill(.white.opacity(0.1)))
        }
        .foregroundStyle(.white)
    }
}

struct BoxScoreView: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let g = GameEngine.shared.g
            Grid(horizontalSpacing: 0, verticalSpacing: 8) {
                GridRow {
                    Text("").frame(width: 38)
                    ForEach(1...9, id: \.self) { i in cell("\(i)", color: muted) }
                    cell("R", color: muted); cell("H", color: muted); cell("E", color: muted)
                }
                GridRow {
                    team("SF", .white)
                    ForEach(0..<9, id: \.self) { i in cell(i < g.inn ? "\(g.lineThem[i])" : "") }
                    cell("\(g.them)", bold: true); cell("\(g.hitsThem)", bold: true); cell("\(g.errThem)", bold: true)
                }
                GridRow {
                    team("LA", gold)
                    ForEach(0..<9, id: \.self) { i in
                        cell(i < g.inn - 1 || (i == g.inn - 1 && (g.final || g.lineUs[i] > 0)) ? "\(g.lineUs[i])" : i == g.inn - 1 ? "–" : "", color: gold)
                    }
                    cell("\(g.us)", color: gold, bold: true); cell("\(g.hitsUs)", color: gold, bold: true); cell("\(g.errUs)", color: gold, bold: true)
                }
            }
            .font(.system(size: 15).monospacedDigit())
            .padding(.vertical, 12).padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(panel))
        }
    }
    private func team(_ t: String, _ c: Color) -> some View {
        Text(t).font(.system(size: 15, weight: .bold)).foregroundStyle(c).frame(width: 38, alignment: .leading).padding(.leading, 6)
    }
    private func cell(_ t: String, color: Color = .white, bold: Bool = false) -> some View {
        Text(t).fontWeight(bold ? .heavy : .regular).foregroundStyle(color).frame(maxWidth: .infinity)
    }
}

struct BatterCardView: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let e = GameEngine.shared, g = e.g, i = g.bi % 9, b = World.lineup[i], info = lineupInfo[i]
            HStack(spacing: 12) {
                Text("\(b.num)").font(.system(size: 20, weight: .heavy))
                    .frame(width: 46, height: 46)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color(red: 0.086, green: 0.26, blue: 0.494)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(b.name) · \(info.pos)").font(.system(size: 17, weight: .bold))
                    Text("\(g.h[i]) for \(g.ab[i]) today · .\(info.avg) AVG · \(info.hr + g.hr[i]) HR").font(.footnote).foregroundStyle(muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(g.final ? "Final" : "\(g.b)-\(g.s)").font(.system(size: 18, weight: .bold)).foregroundStyle(gold)
                    Text(g.final ? "" : "\(g.outs) out").font(.footnote).foregroundStyle(muted)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(panel))
        }
    }
}

struct ModesSheet: View {
    var body: some View {
        NavigationStack {
            List {
                Label("Single Game", systemImage: "baseball.fill").badge("Playing")
                Label("Play Ball (you bat and pitch)", systemImage: "figure.baseball").foregroundStyle(.secondary).badge("Next build")
                Label("Home Run Derby", systemImage: "flame.fill").foregroundStyle(.secondary).badge("Next build")
                Label("Full Season", systemImage: "calendar").foregroundStyle(.secondary).badge("Next build")
            }
            .navigationTitle("Modes")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SettingsView: View {
    @AppStorage(Shared.Key.sky, store: Shared.defaults) private var sky: SkyMode = .realTime
    @AppStorage(Shared.Key.sound, store: Shared.defaults) private var sound = true
    @AppStorage(Shared.Key.haptics, store: Shared.defaults) private var haptics = true
    @AppStorage(Shared.Key.birthdayOn, store: Shared.defaults) private var birthdayOn = false
    @AppStorage(Shared.Key.birthdayMonth, store: Shared.defaults) private var month = 1
    @AppStorage(Shared.Key.birthdayDay, store: Shared.defaults) private var day = 1
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sky") {
                    Picker("Game time", selection: $sky) {
                        ForEach(SkyMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("Sound and feel") {
                    Toggle("Sounds", isOn: $sound)
                    Toggle("Haptics", isOn: $haptics)
                }
                Section {
                    Toggle("Birthday surprise", isOn: $birthdayOn)
                    if birthdayOn {
                        Picker("Month", selection: $month) {
                            ForEach(1...12, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) }
                        }
                        Picker("Day", selection: $day) {
                            ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                } header: {
                    Text("Birthday")
                } footer: {
                    Text("Only the month and day are saved, on your devices.")
                }
                Section("About") {
                    Link("Support: theuncubicle@gmail.com", destination: URL(string: "mailto:theuncubicle@gmail.com")!)
                    Text("Play Ball is not affiliated with, endorsed by, or sponsored by Major League Baseball or any team. All parks, teams, players and sponsors are fictional.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: sky) { _, _ in SettingsSync.shared.push() }
        .onChange(of: sound) { _, _ in SettingsSync.shared.push() }
        .onChange(of: haptics) { _, _ in SettingsSync.shared.push() }
        .onChange(of: birthdayOn) { _, _ in SettingsSync.shared.push() }
        .onChange(of: month) { _, _ in SettingsSync.shared.push() }
        .onChange(of: day) { _, _ in SettingsSync.shared.push() }
    }
}
