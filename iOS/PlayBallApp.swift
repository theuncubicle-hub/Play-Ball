import SwiftUI

@main
struct PlayBallApp: App {
    init() { SettingsSync.shared.start() }
    var body: some Scene {
        WindowGroup { HomeView() }
    }
}

struct HomeView: View {
    @AppStorage(Shared.Key.sky, store: Shared.defaults) private var sky: SkyMode = .realTime
    @AppStorage(Shared.Key.sound, store: Shared.defaults) private var sound = true
    @AppStorage(Shared.Key.haptics, store: Shared.defaults) private var haptics = true
    @AppStorage(Shared.Key.birthdayOn, store: Shared.defaults) private var birthdayOn = false
    @AppStorage(Shared.Key.birthdayMonth, store: Shared.defaults) private var month = 1
    @AppStorage(Shared.Key.birthdayDay, store: Shared.defaults) private var day = 1

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
            // The game sits outside the settings list so taps register instantly.
            GameView(sky: sky)
                .aspectRatio(208.0 / 256.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 16)
                .padding(.top, 4)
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
            }
            .navigationTitle("Play Ball")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: sky) { _, _ in SettingsSync.shared.push() }
        .onChange(of: sound) { _, _ in SettingsSync.shared.push() }
        .onChange(of: haptics) { _, _ in SettingsSync.shared.push() }
        .onChange(of: birthdayOn) { _, _ in SettingsSync.shared.push() }
        .onChange(of: month) { _, _ in SettingsSync.shared.push() }
        .onChange(of: day) { _, _ in SettingsSync.shared.push() }
    }
}
