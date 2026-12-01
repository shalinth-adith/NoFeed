//
//  MoonGarden.swift
//  NoFeed (shared: app + NoFeedWidget)
//
//  The Moon Garden: a small night garden that grows with the week's finished
//  focus sessions, and starts over each week.
//
//  ## What grows
//
//  Every finished focus session plants one thing, in its profile's tone. How
//  far it grows depends on how long the session was:
//
//      under 15 min  sprout
//      15–29         leaf
//      30–49         bud
//      50 and over   flower, faintly lit
//
//  A blocked app reached for and left alone adds a firefly.
//
//  ## What does not
//
//  A session ended early plants nothing, and nothing ever wilts or dies.
//  NoFeed's whole tone is "nothing about today is broken"; a garden that
//  punished a hard day would teach people to stop opening it.
//
//  ## The week
//
//  A garden belongs to a calendar week (the phone's region decides when it
//  starts, as Insights does). On the first day of a new week the widget
//  shows a fresh plot even if NoFeed has not been opened, and the finished
//  week moves to the album, which is rebuilt from session history rather
//  than stored, so it can never disagree with Insights.
//

import Foundation

struct GardenPlant: Codable, Equatable, Hashable {
    enum Stage: Int, Codable, Comparable {
        case sprout, leaf, bud, flower
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    /// Stable per session, so the plant keeps its place in the garden.
    let seed: UInt64
    let accentHex: String
    let minutes: Int
    /// When its session started. Optional so a garden saved before this
    /// existed still decodes (a missing key reads as nil).
    var plantedAt: Date? = nil

    var stage: Stage { Self.stage(forMinutes: minutes) }

    static func stage(forMinutes minutes: Int) -> Stage {
        switch minutes {
        case ..<15: return .sprout
        case ..<30: return .leaf
        case ..<50: return .bud
        default: return .flower
        }
    }
}

struct MoonGarden: Codable, Equatable {
    let weekStart: Date
    let plants: [GardenPlant]
    let fireflies: Int

    /// Room for three plants a day before the plot is full. Past that the
    /// garden keeps the longest sessions: the fullest week still reads as a
    /// garden, not a hedge.
    static let maxPlants = 21
    static let maxFireflies = 12

    var flowerCount: Int { plants.filter { $0.stage == .flower }.count }
    var isEmpty: Bool { plants.isEmpty }

    /// The small widget's single plant: how far the whole week has grown it.
    /// Nil is a seed (nothing finished yet); then sprout at one session, leaves
    /// at three, a bud at five, and a flower from seven, about one a day.
    var weekStage: GardenPlant.Stage? {
        switch plants.count {
        case 0: return nil
        case 1...2: return .sprout
        case 3...4: return .leaf
        case 5...6: return .bud
        default: return .flower
        }
    }

    /// One plant per day, the day's longest session, in day order: at most
    /// seven, for the medium widget, where every session is too many to read.
    /// Plants without a date (saved before dates were kept) fall back to the
    /// seven longest.
    func onePerDay(calendar: Calendar = .current) -> [GardenPlant] {
        let dated = plants.filter { $0.plantedAt != nil }
        guard dated.count == plants.count else {
            let longest = Set(plants.sorted { $0.minutes > $1.minutes }.prefix(7))
            return plants.filter { longest.contains($0) }
        }
        let days = Dictionary(grouping: dated) { calendar.startOfDay(for: $0.plantedAt!) }
        return days.keys.sorted().compactMap { day in
            days[day]?.max { a, b in a.minutes == b.minutes ? a.seed > b.seed : a.minutes < b.minutes }
        }
    }

    /// The tone the week was mostly spent in, for the single plant.
    var dominantHex: String? {
        let counts = Dictionary(grouping: plants, by: \.accentHex).mapValues(\.count)
        return counts.max { a, b in a.value == b.value ? a.key > b.key : a.value < b.value }?.key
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

        // Longest first when the plot is full; then back into the order they
        // were planted, so the garden fills from left to right across the week.
        let kept = inWeek
            .sorted { $0.minutes > $1.minutes }
            .prefix(maxPlants)
            .sorted { $0.startedAt < $1.startedAt }

        let plants = kept.map { session in
            GardenPlant(seed: UInt64(bitPattern: Int64(session.startedAt.timeIntervalSinceReferenceDate * 1000)),
                        accentHex: session.accentHex,
                        minutes: session.minutes,
                        plantedAt: session.startedAt)
        }
        return MoonGarden(weekStart: weekStart, plants: plants,
                          fireflies: min(max(0, attempts), maxFireflies))
    }
}

/// The current week's garden, for the widget, which cannot read session
/// history itself. Written by the app whenever a session is recorded.
enum GardenStore {
    private static let key = "moonGardenCurrent"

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

    /// When this week's garden ends: the widget's next refresh at the latest.
    static func nextWeekStart(after now: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: now)?.end ?? now.addingTimeInterval(7 * 86_400)
    }
}
