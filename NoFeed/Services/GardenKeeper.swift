//
//  GardenKeeper.swift
//  NoFeed
//
//  Builds the Moon Garden from session history (see `MoonGarden`), hands the
//  widget its copy, and rebuilds past weeks for the album.
//
//  Sessions remember their profile by name; the garden wants a tone. The
//  name is matched against today's profiles, so a renamed profile's history
//  still finds its colour (renames carry history over), and a deleted one's
//  falls back to the Work periwinkle.
//

import Foundation
import WidgetKit

@MainActor
enum GardenKeeper {
    /// Must match the `kind` in `MoonGardenWidget`.
    static let widgetKind = "MoonGardenWidget"

    static func current(history: SessionHistory, now: Date = Date(),
                        calendar: Calendar = .current) -> MoonGarden {
        garden(for: now, history: history, now: now, calendar: calendar)
    }

    /// Finished weeks that grew something, newest first.
    static func album(history: SessionHistory, weeks: Int = 12, now: Date = Date(),
                      calendar: Calendar = .current) -> [MoonGarden] {
        let sessions = gardenSessions(history: history)
        return (1...weeks).compactMap { back in
            guard let date = calendar.date(byAdding: .weekOfYear, value: -back, to: now) else { return nil }
            let garden = garden(for: date, sessions: sessions, calendar: calendar)
            return garden.isEmpty ? nil : garden
        }
    }

    /// Write this week's garden for the widget and ask it to redraw.
    static func refresh(history: SessionHistory) {
        let garden = current(history: history)
        GardenStore.save(garden)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        // The watch face shows today's plant too.
        WatchLink.shared.push()
        print("[NoFeed] GardenKeeper.refresh: \(garden.plants.count) plants, \(garden.fireflies) fireflies")
    }

    // MARK: - Private

    private static func garden(for date: Date, history: SessionHistory, now: Date,
                               calendar: Calendar) -> MoonGarden {
        garden(for: date, sessions: gardenSessions(history: history), calendar: calendar, now: now)
    }

    private static func garden(for date: Date, sessions: [MoonGarden.Session],
                               calendar: Calendar, now: Date = Date()) -> MoonGarden {
        let week = calendar.dateInterval(of: .weekOfYear, for: date)
        let start = week?.start ?? date
        let end = min(week?.end ?? date, now)
        return MoonGarden.make(for: date, sessions: sessions,
                               attempts: DistractionLog.count(from: start, to: end),
                               calendar: calendar)
    }

    private static func gardenSessions(history: SessionHistory) -> [MoonGarden.Session] {
        let tones = Dictionary(ProfileDirectory.load().map { ($0.name, $0.accentHex) },
                               uniquingKeysWith: { first, _ in first })
        return history.completedFocusSessions().compactMap { session in
            guard let start = session.startedAt else { return nil }
            return MoonGarden.Session(startedAt: start,
                                      minutes: Int(session.completedMinutes),
                                      accentHex: tones[session.profileName ?? ""] ?? "7C93E8")
        }
    }
}
