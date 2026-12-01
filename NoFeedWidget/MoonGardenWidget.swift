//
//  MoonGardenWidget.swift
//  NoFeedWidget
//
//  The Moon Garden on the Home Screen. Reads the garden the app writes after
//  every session (`GardenStore`); the timeline's second entry is the start of
//  next week, so the plot is fresh on Monday (or the region's first day)
//  even if NoFeed has not been opened. Tapping it opens Insights.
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
        let nextWeek = GardenStore.nextWeekStart(after: now)
        let entries = [
            MoonGardenEntry(date: now, garden: GardenStore.current(now: now), moonHex: moonHex),
            MoonGardenEntry(date: nextWeek, garden: .empty(weekStart: nextWeek), moonHex: moonHex),
        ]
        completion(Timeline(entries: entries, policy: .after(nextWeek.addingTimeInterval(60))))
    }

    private var moonHex: String { ProfileDirectory.active()?.accentHex ?? "7C93E8" }

    /// A fair week, for the gallery preview.
    static let sample: MoonGarden = {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let tones = ["7C93E8", "D6A85C", "7C93E8", "7FBE9A", "7C93E8", "D6A85C", "9B8AD6"]
        let minutes = [25, 50, 30, 60, 15, 45, 55]
        let plants = zip(tones, minutes).enumerated().map { index, pair in
            GardenPlant(seed: UInt64(1000 + index * 7919), accentHex: pair.0, minutes: pair.1)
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
                    // One plant per day: every session is too many here.
                    MoonGardenView(garden: entry.garden, moonHex: entry.moonHex, style: .daily)
                    caption
                        .frame(width: 118, alignment: .leading)
                        .padding(.leading, 12)
                        .padding(.trailing, 14)
                }
            case .systemLarge:
                VStack(spacing: 0) {
                    MoonGardenView(garden: entry.garden, moonHex: entry.moonHex)
                    caption
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            default:
                // One plant the week grows: a row of plants is too crowded to
                // read at this size.
                MoonGardenView(garden: entry.garden, moonHex: entry.moonHex, style: .single)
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
                Text("\(entry.garden.plants.count) planted")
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
