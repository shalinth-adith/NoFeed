//
//  YearWrap.swift
//  NoFeed (shared: app + NoFeedReport + tests)
//
//  The numbers behind the Year End Wrap, kept as plain values so every sentence
//  the Wrap says can be tested without Screen Time, a device or a store.
//
//  The Wrap is told in two voices. Card 1 is NoFeed's own year (`WrapFocusYear`),
//  built by the app from Core Data. Cards 2–9 are Screen Time (`WrapScreenTime`),
//  which only the NoFeedReport extension can read: iOS hands per-app minutes to
//  that extension and never to the app. So the app passes its half across through
//  the App Group, and the extension never passes anything back.
//
//  Screen Time keeps only a few weeks of history, not a year. Every yearly figure
//  is therefore an estimate — the average day iOS still has, times the days in
//  the year — and the cards say "about" and name how many days it came from.
//

import Foundation

// MARK: - When the Wrap is offered

enum WrapSeason {
    /// The year a Wrap opened on `date` is about. From 20 December it is the
    /// year that is ending; in January it is still the year just gone.
    static func year(for date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 2026
        return parts.month == 12 ? year : year - 1
    }

    /// Whether `date` falls in `[20 Dec, end month/day)` around a new year.
    private static func inWindow(_ date: Date, endMonth: Int, endDay: Int, calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        if month == 12 { return day >= 20 }
        return month < endMonth || (month == endMonth && day < endDay)
    }

    /// The card on Home: 20 December to 30 January, the season people look back.
    /// The Wrap reminders run to the same day, so one never points at a card
    /// that has already left Home.
    static func showsOnHome(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        inWindow(date, endMonth: 1, endDay: 31, calendar: calendar)
    }

    /// The row on Insights stays longer, until the end of February. After that
    /// Screen Time has aged the year out and the Wrap would have nothing to say.
    static func showsOnInsights(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        inWindow(date, endMonth: 3, endDay: 1, calendar: calendar)
    }

    /// 1 January of `year` up to now, or to the end of the year once it is over.
    static func interval(for year: Int, now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let next = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? now
        return DateInterval(start: start, end: max(start, min(now, next)))
    }

    static func daysIn(_ year: Int, calendar: Calendar = .current) -> Int {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let range = calendar.range(of: .day, in: .year, for: start) else { return 365 }
        return range.count
    }
}

// MARK: - Card 1: NoFeed's own year

struct WrapFocusYear: Codable, Equatable {
    var year: Int
    /// Days with at least one finished focus session.
    var daysShowedUp: Int
    var focusMinutes: Int
    var sessionsFinished: Int
    /// Times a blocked app was reached for and NoFeed's screen came up instead.
    var blockedOpens: Int
    var longestSessionMinutes: Int
    var bestStreak: Int
    /// The profile with the most focus minutes, if any.
    var topProfile: String?
    var accentHex: String

    var isEmpty: Bool { sessionsFinished == 0 && blockedOpens == 0 }

    var tier: WrapFocusTier { WrapFocusTier(daysShowedUp: daysShowedUp) }

    /// Share of the year's days that had a finished session, rounded.
    var percentOfDays: Int {
        Int((Double(daysShowedUp) / Double(WrapSeason.daysIn(year)) * 100).rounded())
    }

    /// "One day in every 12": how often a focus day came round.
    var oneDayInEvery: Int {
        daysShowedUp > 0 ? Int((Double(WrapSeason.daysIn(year)) / Double(daysShowedUp)).rounded()) : 0
    }

    /// Builds the year from the sessions that started in it.
    ///
    /// Only finished sessions count, the same rule as streaks and today's
    /// minutes everywhere else: a session walked out of is not a day shown up.
    static func build(year: Int,
                      sessions: [(start: Date, minutes: Int, profile: String?)],
                      blockedOpensByDay: [String: Int],
                      accentHex: String,
                      calendar: Calendar = .current) -> WrapFocusYear {
        let inYear = sessions.filter { calendar.component(.year, from: $0.start) == year }
        let days = Set(inYear.map { calendar.startOfDay(for: $0.start) })

        var best = 0, run = 0
        var previous: Date?
        for day in days.sorted() {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }

        var byProfile: [String: Int] = [:]
        for session in inYear {
            if let name = session.profile, !name.isEmpty { byProfile[name, default: 0] += session.minutes }
        }
        let top = byProfile.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }

        let prefix = String(format: "%04d-", year)
        let blocked = blockedOpensByDay.reduce(0) { $1.key.hasPrefix(prefix) ? $0 + $1.value : $0 }

        return WrapFocusYear(
            year: year,
            daysShowedUp: days.count,
            focusMinutes: inYear.reduce(0) { $0 + $1.minutes },
            sessionsFinished: inYear.count,
            blockedOpens: blocked,
            longestSessionMinutes: inYear.map(\.minutes).max() ?? 0,
            bestStreak: best,
            topProfile: top?.key,
            accentHex: accentHex)
    }
}

/// Where card 1 meets someone, by the days they finished a session.
///
/// Days rather than hours: showing up is the habit NoFeed is for, and it treats
/// a fifteen-minute person and a two-hour person alike. Every sentence a tier
/// says is built from the person's own numbers; none of it is a statistic
/// about other people.
enum WrapFocusTier: Int, CaseIterable {
    /// 0 days: no numbers at all, only a reason to start.
    case freshStart
    /// 1–6 days.
    case firstSteps
    /// 7–29 days.
    case building
    /// 30–99 days.
    case steady
    /// 100 days and up.
    case allIn

    init(daysShowedUp days: Int) {
        switch days {
        case ..<1: self = .freshStart
        case 1...6: self = .firstSteps
        case 7...29: self = .building
        case 30...99: self = .steady
        default: self = .allIn
        }
    }
}

// MARK: - Cards 2–9: Screen Time

struct WrapApp: Identifiable, Equatable {
    var id: String
    var name: String
    /// The app's Screen Time token, encoded, so the extension can draw its real
    /// icon. Nil in previews and tests, where an initial stands in.
    var tokenData: Data?
    /// Minutes iOS recorded across the days it still has.
    var measuredMinutes: Double
    /// Times the iPhone was picked up and this was the first app opened, across
    /// the same days. Screen Time's own definition of a pickup, not every open.
    var measuredPickups: Int = 0
}

struct WrapScreenTime: Equatable {
    var year: Int
    /// The five apps with the most recorded time, most first.
    var topApps: [WrapApp]
    /// Days Screen Time still had any use recorded for.
    var measuredDays: Int
    var daysInYear: Int

    /// Fewer days than this and a yearly estimate is a guess, so the Wrap says
    /// there is not enough to go on rather than multiplying one afternoon by 365.
    static let minimumDays = 3

    var hasEnough: Bool { measuredDays >= Self.minimumDays && !topApps.isEmpty }

    func minutesPerDay(_ app: WrapApp) -> Double {
        measuredDays > 0 ? app.measuredMinutes / Double(measuredDays) : 0
    }

    /// "About 18,980 minutes in 2026": the average recorded day, over the whole year.
    /// Hours and days are derived from this one number, so the roadmap card's
    /// minutes → hours → days always agree with each other.
    func yearMinutes(_ app: WrapApp) -> Int {
        Int((minutesPerDay(app) * Double(daysInYear)).rounded())
    }

    func yearHours(_ app: WrapApp) -> Int { Int((Double(yearMinutes(app)) / 60).rounded()) }

    var totalYearMinutes: Int { topApps.reduce(0) { $0 + yearMinutes($1) } }
    var totalYearHours: Int { Int((Double(totalYearMinutes) / 60).rounded()) }

    /// The share of the whole year, waking and sleeping, the five took.
    var percentOfYear: Int {
        Int((Double(totalYearMinutes) / Double(daysInYear * 24 * 60) * 100).rounded())
    }

    /// Whole days of the year the five apps took, rounded down so it never overstates.
    var totalYearDays: Int { totalYearHours / 24 }

    /// "About 12,400 times": the average recorded day's pickups, over the year.
    var totalYearPickups: Int {
        guard measuredDays > 0 else { return 0 }
        let perDay = Double(topApps.reduce(0) { $0 + $1.measuredPickups }) / Double(measuredDays)
        return Int((perDay * Double(daysInYear)).rounded())
    }

    var pickupsPerDay: Int {
        measuredDays > 0 ? Int((Double(topApps.reduce(0) { $0 + $1.measuredPickups }) / Double(measuredDays)).rounded()) : 0
    }

    func yearPickups(_ app: WrapApp) -> Int {
        measuredDays > 0 ? Int((Double(app.measuredPickups) / Double(measuredDays) * Double(daysInYear)).rounded()) : 0
    }

    /// Hours handed back if the five apps fell to a third.
    var hoursBackAtAThird: Int { Int((Double(totalYearHours) * 2 / 3).rounded()) }
    var daysBackAtAThird: Int { hoursBackAtAThird / 24 }
    /// The same saving, a day at a time.
    var minutesBackPerDayAtAThird: Int {
        Int((topApps.reduce(0) { $0 + minutesPerDay($1) } * 2 / 3).rounded())
    }
}

// MARK: - The App Group hand-off

/// What the app leaves for the report extension. The extension only reads;
/// iOS does not let it write anything back.
enum WrapHandoff {
    private static func key(_ year: Int) -> String { "yearWrap.focus.\(year)" }

    static func save(_ focus: WrapFocusYear, defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(focus) { defaults.set(data, forKey: key(focus.year)) }
    }

    static func load(year: Int, defaults: UserDefaults) -> WrapFocusYear? {
        defaults.data(forKey: key(year)).flatMap { try? JSONDecoder().decode(WrapFocusYear.self, from: $0) }
    }
}
