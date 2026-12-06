import SwiftUI
import WidgetKit

struct HourEntry: TimelineEntry {
    let date: Date
    let nextHomer: Date
    let game: GameState?
}

/// Reads the last saved game and plays it forward minute by minute with the
/// same simulator the app uses, so the complication shows the live game even
/// when the app is closed.
struct HourProvider: TimelineProvider {
    func placeholder(in context: Context) -> HourEntry { HourEntry(date: Date(), nextHomer: StadiumText.nextTopOfHour(), game: GameState()) }
    func getSnapshot(in context: Context, completion: @escaping (HourEntry) -> Void) { completion(entry(Date(), saved())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HourEntry>) -> Void) {
        let now = Date(), snap = saved()
        let start = Calendar.current.dateInterval(of: .minute, for: now)?.start ?? now
        let entries = (0..<60).map { entry(start.addingTimeInterval(Double($0) * 60), snap) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
    private func saved() -> GameSnapshot? {
        Shared.defaults.data(forKey: "gameSnapshot").flatMap { try? JSONDecoder().decode(GameSnapshot.self, from: $0) }
    }
    private func entry(_ d: Date, _ snap: GameSnapshot?) -> HourEntry {
        HourEntry(date: d, nextHomer: StadiumText.nextTopOfHour(after: d), game: snap.map { GameSim.state(from: $0, at: max(d, Date(timeIntervalSince1970: $0.ts))) })
    }
}

struct PlayBallComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HourEntry

    var body: some View {
        let g = entry.game
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let g {
                    VStack(spacing: -1) {
                        Text("\(g.us)-\(g.them)").font(.system(size: 17, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6)
                        Text(g.final ? "FINAL" : "B\(g.inn)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "baseball.fill").font(.title3)
                }
            }
        case .accessoryCorner:
            Image(systemName: "baseball.fill")
                .font(.title2)
                .widgetLabel { if let g { Text("\(parkInfo(g.park).abbr) \(g.us) \(parkInfo(g.park).rival) \(g.them)") } else { Text(entry.nextHomer, style: .timer) } }
        case .accessoryInline:
            if let g { Label("\(parkInfo(g.park).abbr) \(g.us), \(parkInfo(g.park).rival) \(g.them) · \(g.final ? "Final" : "Bot \(g.inn)")", systemImage: "baseball.fill") }
            else { Label { Text("Homer in ") + Text(entry.nextHomer, style: .timer) } icon: { Image(systemName: "baseball.fill") } }
        default:
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Label("PLAY BALL", systemImage: "baseball.fill").font(.system(size: 12, weight: .heavy, design: .rounded)).widgetAccentable()
                    Spacer()
                    if let g { Text(g.final ? "FINAL" : "BOT \(g.inn)").font(.system(size: 12, weight: .bold, design: .rounded)) }
                }
                if let g {
                    Text("\(parkInfo(g.park).abbr) \(g.us)   \(parkInfo(g.park).rival) \(g.them)").font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text(g.final ? "Next game starting" : "\(g.outs) out · \(g.b)-\(g.s) · \(bases(g))").font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    Text("Next homer at \(entry.nextHomer, style: .time)").font(.system(size: 13))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bases(_ g: GameState) -> String {
        let on = g.bases.enumerated().filter { $0.element }.map { ["1st", "2nd", "3rd"][$0.offset] }
        return on.isEmpty ? "bases empty" : on.count == 3 ? "bases loaded" : "on " + on.joined(separator: ", ")
    }
}

@main
struct PlayBallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlayBallHour", provider: HourProvider()) { entry in
            PlayBallComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Play Ball")
        .description("The live game on your watch face, even when the app is closed.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}
