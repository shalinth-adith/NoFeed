//
//  WeeklyChallengeTests.swift
//  NoFeedTests
//
//  The weekly challenge: sized from the weeks before it, measured from the
//  week's completed sessions, fixed once set, and celebrated once.
//

import Testing
import CoreData
import Foundation
@testable import NoFeed

@MainActor
struct WeeklyChallengeTests {

    /// Monday-first, UTC, so week boundaries never depend on the machine.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// Monday 7 December 2026, 09:00 UTC.
    private var monday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
    }

    private func day(_ offset: Int, from date: Date? = nil) -> Date {
        (date ?? monday).addingTimeInterval(Double(offset) * 86_400)
    }

    private func session(_ dayOffset: Int, _ minutes: Int) -> ChallengeSession {
        ChallengeSession(startedAt: day(dayOffset), minutes: minutes)
    }

    // MARK: - Sizing

    @Test func aFirstWeekGetsModestTargets() {
        let make = { (kind: WeeklyChallenge.Kind) in
            WeeklyChallenge.make(for: monday, history: [], calendar: calendar, kind: kind)
        }
        #expect(make(.minutes).target == 150)          // 2h × 1.15, up to the half hour
        #expect(make(.days).target == 3)
        #expect(make(.sessions).target == 5)
        #expect(make(.longSessions).target == 2)
        #expect(make(.longSessions).longMinutes == 30)
    }

    @Test func targetsComeFromTheWeeksBefore() {
        // Two earlier weeks of 300 minutes over 4 days and 6 sessions each,
        // one of them 45 minutes long.
        var history: [ChallengeSession] = []
        for week in [-7, -14] {
            history += [session(week, 45), session(week, 60), session(week + 1, 50),
                        session(week + 2, 50), session(week + 3, 50), session(week + 3, 45)]
        }
        let make = { (kind: WeeklyChallenge.Kind) in
            WeeklyChallenge.make(for: monday, history: history, calendar: calendar, kind: kind)
        }
        #expect(make(.minutes).target == 360)          // 300 × 1.15 = 345 → 360
        #expect(make(.days).target == 5)               // 4 + 1
        #expect(make(.sessions).target == 8)           // 6 + 2
        #expect(make(.longSessions).longMinutes == 45)
        #expect(make(.longSessions).target == 3)
    }

    /// A week off should not halve the next challenge.
    @Test func emptyWeeksAreLeftOut() {
        let history = [session(-7, 200), session(-28, 200)]   // two quiet weeks between
        let challenge = WeeklyChallenge.make(for: monday, history: history,
                                             calendar: calendar, kind: .minutes)
        #expect(challenge.target == 240)               // 200 × 1.15 = 230 → 240
    }

    @Test func targetsStayInBounds() {
        let heavy = (1...4).flatMap { week in (0..<7).map { session(-7 * week + $0, 300) } }
        let make = { (kind: WeeklyChallenge.Kind) in
            WeeklyChallenge.make(for: monday, history: heavy, calendar: calendar, kind: kind)
        }
        #expect(make(.minutes).target == 1200)
        #expect(make(.days).target == 6)
    }

    @Test func consecutiveWeeksAskForDifferentThings() {
        let kinds = (0..<4).map { WeeklyChallenge.kind(forWeekStarting: day(7 * $0), calendar: calendar) }
        #expect(Set(kinds).count == 4)
    }

    // MARK: - Progress

    @Test func progressCountsOnlyThisWeek() {
        let sessions = [session(-1, 60), session(0, 30), session(2, 40), session(2, 20), session(7, 90)]
        let week = { (kind: WeeklyChallenge.Kind, target: Int, long: Int) in
            WeeklyChallenge(weekStart: monday, kind: kind, target: target, longMinutes: long)
        }
        #expect(week(.minutes, 100, 0).progress(in: sessions, calendar: calendar) == 90)
        #expect(week(.days, 3, 0).progress(in: sessions, calendar: calendar) == 2)
        #expect(week(.sessions, 5, 0).progress(in: sessions, calendar: calendar) == 3)
        #expect(week(.longSessions, 2, 30).progress(in: sessions, calendar: calendar) == 2)
    }

    @Test func progressTextStopsAtTheTarget() {
        let challenge = WeeklyChallenge(weekStart: monday, kind: .minutes, target: 150, longMinutes: 0)
        #expect(challenge.progressText(90) == "\(FocusTime.text(90)) / \(FocusTime.text(150))")
        #expect(challenge.progressText(400) == "\(FocusTime.text(150)) / \(FocusTime.text(150))")
    }

    // MARK: - The service

    private func freshDefaults() -> UserDefaults {
        let name = "WeeklyChallengeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func record(_ history: SessionHistory, at date: Date, minutes: Int) {
        history.record(profileName: "Work", plannedMinutes: minutes, completedMinutes: minutes,
                       kind: "focus", wasCompleted: true, endedEarly: false,
                       startedAt: date, endedAt: date.addingTimeInterval(Double(minutes) * 60))
    }

    @Test func theChallengeIsFixedForTheWeekAndCelebratedOnce() {
        let history = SessionHistory(context: PersistenceController(inMemory: true).container.viewContext)
        let defaults = freshDefaults()
        let service = ChallengeService(history: history, defaults: defaults,
                                       calendar: calendar, notify: false, now: monday)
        let set = service.challenge
        #expect(!service.isComplete)

        // Do far more than any target, in every kind's terms.
        for offset in 0..<6 {
            record(history, at: day(offset).addingTimeInterval(3600), minutes: 240)
        }
        service.refresh(now: day(5))
        #expect(service.challenge == set)               // the target did not move
        #expect(service.isComplete)
        #expect(service.completed.count == 1)

        service.refresh(now: day(6))
        #expect(service.completed.count == 1)           // once, not per refresh

        // Next week: a new challenge, not yet done.
        service.refresh(now: day(7))
        #expect(service.challenge != set)
        #expect(!service.isComplete)
    }
}
