//
//  MoonGardenWidget.swift
//  NoFeedWidget
//
//  The Moon Garden on the Home Screen. Reads the garden the app writes after
//  every session (`GardenStore`). The timeline has an entry at every midnight
//  left in the week, so the small widget's plant goes back to a seed each
//  day, and one at the start of next week, so the plot is fresh on Monday
//  (or the region's first day) even if NoFeed has not been opened. Tapping
//  it opens Insights.
//

import SwiftUI
import WidgetKit

struct MoonGardenEntry: TimelineEntry {
    let date: Date
    let garden: MoonGarden
    let moonHex: String
}

struct MoonGardenProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoonGardenEntry {
        MoonGardenEntry(date: .now, garden: Self.sample, moonHex: "7C93E8")
    }

    func getSnapshot(in context: Context, completion: @escaping (MoonGardenEntry) -> Void) {
        let garden = GardenStore.current()
        // The widget gallery shows a garden with something in it.
        completion(MoonGardenEntry(date: .now, garden: context.isPreview && garden.isEmpty ? Self.sample : garden,
                                   moonHex: moonHex))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MoonGardenEntry>) -> Void) {
        let now = Date()
        let garden = GardenStore.current(now: now)
        let dates = GardenStore.timelineDates(after: now)
        let nextWeek = dates[dates.count - 1]
        let entries = dates.map { date in
            MoonGardenEntry(date: date, garden: date == nextWeek ? .empty(weekStart: nextWeek) : garden,
                            moonHex: moonHex)
        }
        completion(Timeline(entries: entries, policy: .after(nextWeek.addingTimeInterval(60))))
    }

    private var moonHex: String { ProfileDirectory.active()?.accentHex ?? "7C93E8" }

    /// A fair week, for the gallery preview: every day grown, one skipped,
    /// two in flower.
    static let sample: MoonGarden = {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let tones = ["7C93E8", "D6A85C", "7C93E8", "7FBE9A", "7C93E8", "D6A85C"]
        let sessions = [3, 5, 2, 0, 4, 6, 1]
        var plants: [GardenPlant] = []
        for (index, count) in sessions.enumerated() where count > 0 {
            let day = calendar.date(byAdding: .day, value: index, to: start) ?? start
            plants.append(GardenPlant(seed: UInt64(1000 + index * 7919), accentHex: tones[index % tones.count],
                                      day: day, dayIndex: index, sessions: count, minutes: count * 25))
        }
        return MoonGarden(weekStart: start, plants: plants, fireflies: 5)
    }()
}

struct MoonGardenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoonGardenEntry

    private let ink = Color(hex: "E7E8EC")

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                HStack(spacing: 0) {
                    MoonGardenView(garden: entry.garden, moonHex: entry.moonHex, today: entry.date)
                    caption
                        .frame(width: 118, alignment: .leading)
                        .padding(.leading, 12)
                        .padding(.trailing, 14)
                }
            case .systemLarge:
                VStack(spacing: 0) {
                    MoonGardenView(garden: entry.garden, moonHex: entry.moonHex, today: entry.date)
                    caption
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            default:
                // Today's plant alone: the week's seven are too many to read
                // at this size.
                MoonGardenView(garden: entry.garden, moonHex: entry.moonHex, style: .single, today: entry.date)
            }
        }
        .containerBackground(for: .widget) { Color(hex: "07080A") }
        .widgetURL(URL(string: "nofeed://insights"))
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Moon garden")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink.opacity(0.5))
            if entry.garden.isEmpty {
                Text("Finish a session to plant something.")
                    .font(.system(size: 13))
                    .foregroundStyle(ink.opacity(0.75))
            } else {
                Text("\(entry.garden.sessionCount) sessions")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink)
                if entry.garden.flowerCount > 0 {
                    Text("\(entry.garden.flowerCount) in flower")
                        .font(.system(size: 12))
                        .foregroundStyle(ink.opacity(0.6))
                }
                if entry.garden.fireflies > 0 {
                    Text("\(entry.garden.fireflies) fireflies")
                        .font(.system(size: 12))
                        .foregroundStyle(ink.opacity(0.6))
                }
            }
        }
    }
}

struct MoonGardenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MoonGardenWidget", provider: MoonGardenProvider()) { entry in
            MoonGardenWidgetView(entry: entry)
        }
        .configurationDisplayName("Moon garden")
        .description("Grows with every focus session you finish. A new plot each week.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
