//
//  MoonGarden.swift
//  NoFeed (shared: app + NoFeedWidget)
//
//  The Moon Garden: a small night garden that grows with the week's finished
//  focus sessions, and starts over each week.
//
//  ## What grows
//
//  Each day grows one plant. Every finished focus session that day grows it
//  one step, however long the session was (five minutes counts as much as
//  fifty: the habit is the point, not the endurance):
//
//      1 session     sprout
//      2             leaves
//      3–4           a bud
//      5 and over    in flower: the bloom opens into the eclipse
//
//  The plant takes the tone of the profile the day was mostly spent in. A
//  blocked app reached for and left alone adds a firefly.
//
//  ## What does not
//
//  A day without a session leaves its patch of ground bare, and a session
//  ended early grows nothing; but nothing ever wilts or dies. NoFeed's whole
//  tone is "nothing about today is broken"; a garden that punished a hard
//  day would teach people to stop opening it.
//
//  ## The week
//
//  A garden belongs to a calendar week (the phone's region decides when it
//  starts, as Insights does): seven patches, one per day, left to right. On
//  the first day of a new week the widget shows a fresh plot even if NoFeed
//  has not been opened, and the finished week moves to the album, which is
//  rebuilt from session history rather than stored, so it can never
//  disagree with Insights.
//

import Foundation

/// One day's plant.
struct GardenPlant: Codable, Equatable, Hashable {
    enum Stage: Int, Codable, Comparable {
        case sprout, leaf, bud, flower
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    /// Stable per day, so the plant keeps its shape as it grows.
    let seed: UInt64
    let accentHex: String
    /// The day it grows on (its start).
    let day: Date
    /// Which of the week's seven patches it stands in, 0 to 6.
    let dayIndex: Int
    /// Finished focus sessions that day: what grows it.
    let sessions: Int
    /// Their minutes together, for the record; growth ignores them.
    let minutes: Int

    var stage: Stage { Self.stage(forSessions: sessions) }

    /// Sessions in a day to open a flower.
    static let sessionsToFlower = 5

    static func stage(forSessions sessions: Int) -> Stage {
        switch sessions {
        case ..<2: return .sprout
        case 2: return .leaf
        case ..<sessionsToFlower: return .bud
        default: return .flower
        }
    }
}

struct MoonGarden: Codable, Equatable {
    let weekStart: Date
    /// At most seven, one per day that had a session, in day order.
    let plants: [GardenPlant]
    let fireflies: Int

    static let maxFireflies = 12

    var flowerCount: Int { plants.filter { $0.stage == .flower }.count }
    var sessionCount: Int { plants.reduce(0) { $0 + $1.sessions } }
    var isEmpty: Bool { plants.isEmpty }

    /// The plant growing on the day containing `date`, if a session has been
    /// finished that day. The small widget shows this one.
    func plant(on date: Date, calendar: Calendar = .current) -> GardenPlant? {
        plants.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    static func empty(weekStart: Date) -> MoonGarden {
        MoonGarden(weekStart: weekStart, plants: [], fireflies: 0)
    }

    /// One finished session, as the garden sees it.
    struct Session {
        let startedAt: Date
        let minutes: Int
        let accentHex: String
    }

    /// The garden for the week containing `date`. Sessions outside that week
    /// are ignored, so the whole history can be passed in.
    static func make(for date: Date, sessions: [Session], attempts: Int,
                     calendar: Calendar = .current) -> MoonGarden {
        let week = calendar.dateInterval(of: .weekOfYear, for: date)
        let weekStart = week?.start ?? date
        let inWeek = sessions.filter { week?.contains($0.startedAt) ?? false && $0.minutes > 0 }
        let byDay = Dictionary(grouping: inWeek) { calendar.startOfDay(for: $0.startedAt) }

        let plants = byDay.keys.sorted().compactMap { day -> GardenPlant? in
            guard let daySessions = byDay[day], !daySessions.isEmpty else { return nil }
            let index = calendar.dateComponents([.day], from: calendar.startOfDay(for: weekStart), to: day).day ?? 0
            return GardenPlant(seed: UInt64(bitPattern: Int64(day.timeIntervalSinceReferenceDate)) &* 2654435761,
                               accentHex: mainTone(of: daySessions),
                               day: day,
                               dayIndex: min(max(index, 0), 6),
                               sessions: daySessions.count,
                               minutes: daySessions.reduce(0) { $0 + $1.minutes })
        }
        return MoonGarden(weekStart: weekStart, plants: plants,
                          fireflies: min(max(0, attempts), maxFireflies))
    }

    /// The tone most of the day's sessions were in; a tie goes to the one
    /// with more minutes (and then by name, so it never flickers).
    private static func mainTone(of sessions: [Session]) -> String {
        let groups = Dictionary(grouping: sessions, by: \.accentHex)
            .map { (hex: $0.key, count: $0.value.count, minutes: $0.value.reduce(0) { $0 + $1.minutes }) }
        return groups.max { a, b in
            if a.count != b.count { return a.count < b.count }
            if a.minutes != b.minutes { return a.minutes < b.minutes }
            return a.hex > b.hex
        }?.hex ?? "7C93E8"
    }
}

/// The current week's garden, for the widget, which cannot read session
/// history itself. Written by the app whenever a session is recorded.
enum GardenStore {
    /// A new key for the day-by-day garden: the per-session one saved by
    /// earlier builds is a different shape, and is simply left unread.
    private static let key = "moonGardenDays"

    static func save(_ garden: MoonGarden, defaults: UserDefaults = AppGroup.defaults) {
        guard let data = try? JSONEncoder().encode(garden) else { return }
        defaults.set(data, forKey: key)
    }

    /// This week's garden. A stored garden from an earlier week reads as a
    /// fresh plot: the week has turned whether or not NoFeed has run since.
    static func current(now: Date = Date(), calendar: Calendar = .current,
                        defaults: UserDefaults = AppGroup.defaults) -> MoonGarden {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        guard let data = defaults.data(forKey: key),
              let stored = try? JSONDecoder().decode(MoonGarden.self, from: data),
              calendar.isDate(stored.weekStart, equalTo: now, toGranularity: .weekOfYear) else {
            return .empty(weekStart: weekStart)
        }
        return stored
    }

    /// The start of the day after `now`: when the small widget's plant goes
    /// back to a seed.
    static func nextDayStart(after now: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86_400)
    }

    /// When the widget redraws: now, every midnight left in the week (so the
    /// small widget's plant goes back to a seed each day), and the start of
    /// next week (a fresh plot). The last date is next week's.
    static func timelineDates(after now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let nextWeek = nextWeekStart(after: now, calendar: calendar)
        var dates = [now]
        var midnight = nextDayStart(after: now, calendar: calendar)
        while midnight < nextWeek {
            dates.append(midnight)
            midnight = nextDayStart(after: midnight, calendar: calendar)
        }
        dates.append(nextWeek)
        return dates
    }

    /// When this week's garden ends: the widget's next refresh at the latest.
    static func nextWeekStart(after now: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: now)?.end ?? now.addingTimeInterval(7 * 86_400)
    }
}
