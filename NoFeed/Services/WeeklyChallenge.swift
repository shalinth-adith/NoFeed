//
//  WeeklyChallenge.swift
//  NoFeed
//
//  One challenge a calendar week, measured from session history alone.
//
//  ## Sized from this person's own weeks
//
//  A fixed "focus ten hours" is out of reach for someone at two and a shrug for
//  someone at twenty. So a challenge is set when its week begins, from the
//  weeks before it: a little past what this person usually does, never a
//  multiple of it. Someone with no history gets a modest first one.
//
//  Fixed once set: a target that moved with the week's sessions would be a
//  goal you could never be sure of.
//
//  ## Four kinds, in turn
//
//  Time, days, sessions finished, and long sessions. They rotate by week of
//  the year, so no two weeks in a row ask for the same thing, and each kind
//  pushes on a different habit: total quiet, showing up, finishing, and depth.
//
//  Only completed focus sessions count. A session ended early is not progress
//  toward a challenge about focus.
//

import Foundation

/// The two facts about a session a challenge looks at.
struct ChallengeSession: Equatable {
    let startedAt: Date
    let minutes: Int
}

struct WeeklyChallenge: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case minutes
        case days
        case sessions
        case longSessions
    }

    let weekStart: Date
    let kind: Kind
    let target: Int
    /// For `.longSessions`: how long a session must be to count.
    let longMinutes: Int

    // MARK: - Words

    /// What to do, as Insights shows it before it is done.
    var title: String {
        switch kind {
        case .minutes:
            return String(localized: "Focus for \(Self.hours(target)) this week")
        case .days:
            return String(localized: "Focus on \(target) different days this week")
        case .sessions:
            return String(localized: "Finish \(target) focus sessions this week")
        case .longSessions:
            return String(localized: "Finish \(target) sessions of \(longMinutes) minutes or more")
        }
    }

    /// What was done, for the share card and the notification.
    var doneLine: String {
        switch kind {
        case .minutes:
            return String(localized: "\(Self.hours(target)) of focus in one week")
        case .days:
            return String(localized: "Focused on \(target) days in one week")
        case .sessions:
            return String(localized: "\(target) focus sessions finished in one week")
        case .longSessions:
            return String(localized: "\(target) sessions of \(longMinutes)+ minutes in one week")
        }
    }

    /// "3 of 5 days", for the progress row.
    func progressText(_ progress: Int) -> String {
        let shown = min(progress, target)
        switch kind {
        case .minutes:
            return "\(Self.hours(shown)) / \(Self.hours(target))"
        case .days, .sessions, .longSessions:
            return "\(shown) / \(target)"
        }
    }

    /// "2h 30m", "45m", "3h".
    static func hours(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return String(localized: "\(m)m") }
        if m == 0 { return String(localized: "\(h)h") }
        return String(localized: "\(h)h \(m)m")
    }

    // MARK: - Progress

    /// Progress from the week's completed sessions. Sessions outside the week
    /// are ignored, so the whole history can be passed in.
    func progress(in sessions: [ChallengeSession], calendar: Calendar = .current) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: weekStart) else { return 0 }
        let inWeek = sessions.filter { week.contains($0.startedAt) }
        switch kind {
        case .minutes:
            return inWeek.reduce(0) { $0 + $1.minutes }
        case .days:
            return Set(inWeek.map { calendar.startOfDay(for: $0.startedAt) }).count
        case .sessions:
            return inWeek.count
        case .longSessions:
            return inWeek.filter { $0.minutes >= longMinutes }.count
        }
    }

    func isComplete(in sessions: [ChallengeSession], calendar: Calendar = .current) -> Bool {
        progress(in: sessions, calendar: calendar) >= target
    }

    // MARK: - Making one

    /// Whose turn it is: the kinds in order, by week of the year.
    static func kind(forWeekStarting weekStart: Date, calendar: Calendar = .current) -> Kind {
        let weekOfYear = calendar.component(.weekOfYear, from: weekStart)
        return Kind.allCases[weekOfYear % Kind.allCases.count]
    }

    /// The challenge for the week containing `date`, sized from the four
    /// weeks before it.
    ///
    /// - Parameter kind: tests only; the app always takes the week's turn.
    static func make(for date: Date,
                     history: [ChallengeSession],
                     calendar: Calendar = .current,
                     kind forcedKind: Kind? = nil) -> WeeklyChallenge {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let kind = forcedKind ?? kind(forWeekStarting: weekStart, calendar: calendar)

        // The weeks before this one that had any focus in them. Empty weeks
        // are left out: a holiday should not halve the next challenge.
        let past: [[ChallengeSession]] = (1...4).compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: weekStart),
                  let week = calendar.dateInterval(of: .weekOfYear, for: start) else { return nil }
            let sessions = history.filter { week.contains($0.startedAt) }
            return sessions.isEmpty ? nil : sessions
        }

        func average(_ value: ([ChallengeSession]) -> Int) -> Double? {
            guard !past.isEmpty else { return nil }
            return Double(past.map(value).reduce(0, +)) / Double(past.count)
        }

        switch kind {
        case .minutes:
            // A little past the usual week, on a half-hour, between 2h and 20h.
            let usual = average { $0.reduce(0) { $0 + $1.minutes } } ?? 120
            let target = Int(ceil(usual * 1.15 / 30)) * 30
            return WeeklyChallenge(weekStart: weekStart, kind: kind,
                                   target: min(1200, max(120, target)), longMinutes: 0)
        case .days:
            let usual = average { Set($0.map { calendar.startOfDay(for: $0.startedAt) }).count } ?? 2
            return WeeklyChallenge(weekStart: weekStart, kind: kind,
                                   target: min(6, max(3, Int(usual.rounded()) + 1)), longMinutes: 0)
        case .sessions:
            let usual = average { $0.count } ?? 3
            return WeeklyChallenge(weekStart: weekStart, kind: kind,
                                   target: min(20, max(4, Int(usual.rounded()) + 2)), longMinutes: 0)
        case .longSessions:
            // 45 minutes for someone who has done one that long; 30 for a
            // first push past the 25-minute default.
            let hasLong = history.contains { $0.minutes >= 45 }
            return WeeklyChallenge(weekStart: weekStart, kind: kind,
                                   target: hasLong ? 3 : 2, longMinutes: hasLong ? 45 : 30)
        }
    }
}
