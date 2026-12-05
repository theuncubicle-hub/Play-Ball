import SwiftUI
import WidgetKit

struct HourEntry: TimelineEntry {
    let date: Date
    let nextHomer: Date
}

struct HourProvider: TimelineProvider {
    func placeholder(in context: Context) -> HourEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (HourEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HourEntry>) -> Void) {
        let now = Date()
        let next = StadiumText.nextTopOfHour(after: now)
        completion(Timeline(entries: [entry(now)], policy: .after(next)))
    }
    private func entry(_ d: Date) -> HourEntry { HourEntry(date: d, nextHomer: StadiumText.nextTopOfHour(after: d)) }
}

struct PlayBallComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HourEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "baseball.fill").font(.title3)
                    Text("HR").font(.system(size: 10, weight: .heavy, design: .rounded))
                }
            }
        case .accessoryCorner:
            Image(systemName: "baseball.fill")
                .font(.title2)
                .widgetLabel { Text(entry.nextHomer, style: .timer) }
        case .accessoryInline:
            Label { Text("Homer in ") + Text(entry.nextHomer, style: .timer) } icon: { Image(systemName: "baseball.fill") }
        default:
            VStack(alignment: .leading, spacing: 1) {
                Label("PLAY BALL", systemImage: "baseball.fill")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .widgetAccentable()
                Text("Next homer at \(entry.nextHomer, style: .time)").font(.system(size: 13))
                Text(entry.nextHomer, style: .timer).font(.system(size: 13, design: .rounded)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
        .description("Countdown to the top-of-the-hour home run.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}
