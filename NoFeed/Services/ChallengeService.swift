//
//  ChallengeService.swift
//  NoFeed
//
//  The week's challenge (see `WeeklyChallenge`) and how far along it is.
//
//  The challenge is set the first time it is asked for in a week, from the
//  sessions before that week, and stored in the App Group so it stays the
//  same however often the app opens. Progress is never stored: it is read
//  from session history every time, so it cannot drift from what Insights
//  shows.
//
//  Completing it fires one notification and adds the week to a short history,
//  once per week, however many times `refresh()` runs after.
//
//  This replaced a daily challenge whose screen was removed in the 2.3 review.
//  Its App Group keys ("dailyChallenge…") are left as they were and unused.
//

import Foundation
import Observation

/// A week whose challenge was done.
struct CompletedChallenge: Codable, Equatable {
    let weekStart: Date
    let doneLine: String
    let completedAt: Date
}

@Observable
@MainActor
final class ChallengeService {
    private(set) var challenge: WeeklyChallenge
    private(set) var progress: Int = 0
    /// Weeks whose challenge was done, newest first.
    private(set) var completed: [CompletedChallenge] = []

    private let history: SessionHistory
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let notify: Bool

    private static let challengeKey = "weeklyChallenge"
    private static let completedKey = "weeklyChallengeCompleted"

    init(history: SessionHistory? = nil,
         defaults: UserDefaults = AppGroup.defaults,
         calendar: Calendar = .current,
         notify: Bool = true,
         now: Date = Date()) {
        self.history = history ?? SessionHistory()
        self.defaults = defaults
        self.calendar = calendar
        self.notify = notify
        self.challenge = WeeklyChallenge(weekStart: now, kind: .sessions, target: 1, longMinutes: 0)
        self.completed = Self.loadCompleted(defaults)
        refresh(now: now)
    }

    var isComplete: Bool { progress >= challenge.target }

    var fraction: Double {
        challenge.target == 0 ? 0 : min(1, Double(progress) / Double(challenge.target))
    }

    /// Whether this week's is done. Kept apart from `isComplete` so a caller
    /// can tell "done" from "done and already celebrated".
    var isThisWeekRecorded: Bool {
        completed.contains { calendar.isDate($0.weekStart, equalTo: challenge.weekStart, toGranularity: .weekOfYear) }
    }

    /// Recompute the week's challenge and progress. Call after a session ends
    /// and whenever Insights appears.
    func refresh(now: Date = Date()) {
        let sessions = Self.sessions(from: history)
        challenge = loadOrMake(now: now, sessions: sessions)
        progress = challenge.progress(in: sessions, calendar: calendar)
        print("[NoFeed] ChallengeService.refresh: \(challenge.kind.rawValue) \(progress)/\(challenge.target)")

        guard isComplete, !isThisWeekRecorded else { return }
        let entry = CompletedChallenge(weekStart: challenge.weekStart,
                                       doneLine: challenge.doneLine,
                                       completedAt: now)
        completed = Array(([entry] + completed).prefix(52))
        if let data = try? JSONEncoder().encode(completed) {
            defaults.set(data, forKey: Self.completedKey)
        }
        if notify {
            NotificationService.shared.notifyChallengeComplete(title: challenge.doneLine)
        }
    }

    // MARK: - Private

    private func loadOrMake(now: Date, sessions: [ChallengeSession]) -> WeeklyChallenge {
        if let data = defaults.data(forKey: Self.challengeKey),
           let stored = try? JSONDecoder().decode(WeeklyChallenge.self, from: data),
           calendar.isDate(stored.weekStart, equalTo: now, toGranularity: .weekOfYear) {
            return stored
        }
        let made = WeeklyChallenge.make(for: now, history: sessions, calendar: calendar)
        if let data = try? JSONEncoder().encode(made) {
            defaults.set(data, forKey: Self.challengeKey)
        }
        return made
    }

    private static func sessions(from history: SessionHistory) -> [ChallengeSession] {
        history.completedFocusSessions().compactMap { session in
            guard let start = session.startedAt else { return nil }
            return ChallengeSession(startedAt: start, minutes: Int(session.completedMinutes))
        }
    }

    private static func loadCompleted(_ defaults: UserDefaults) -> [CompletedChallenge] {
        guard let data = defaults.data(forKey: completedKey),
              let list = try? JSONDecoder().decode([CompletedChallenge].self, from: data) else { return [] }
        return list
    }
}
