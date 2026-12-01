//
//  LockedSessionTests.swift
//  NoFeedTests
//
//  Locked sessions: no early end, one emergency exit per calendar week, and a
//  lock that can never outlive its session. `ManagedSettingsStore` does
//  nothing outside an authorised device, so what is checked here is the state
//  that decides when the deny goes on and comes off.
//

import Testing
import CoreData
import Foundation
import ManagedSettings
@testable import NoFeed

@MainActor
@Suite(.serialized)
struct LockedSessionTests {

    private let store = ManagedSettingsStore(named: .init("test.zenly.lock"))

    /// A fixed Monday-first week in UTC, so "this week" never depends on the
    /// machine the tests run on.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// Wednesday 2 December 2026, noon UTC.
    private var wednesday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12))!
    }

    /// The session tests drive a real controller, which saves its snapshot to
    /// the App Group the app itself restores from. Left behind, it comes back
    /// as a running locked session in whatever launches next on this
    /// Simulator (it did: a UI test found no hold-to-end).
    private func cleanUp() {
        LockedSession.release(store: store)
        LockedSession.release()
        LockedSession.resetForTests()
        FocusSessionStore.clear()
        ActiveSessionInfo.clear()
    }

    // MARK: - The setting

    @Test func theSettingIsPerProfile() {
        let name = "Locked test \(UUID().uuidString)"
        defer { LockedSession.set(false, forProfile: name) }
        #expect(!LockedSession.isOn(forProfile: name))
        LockedSession.set(true, forProfile: name)
        #expect(LockedSession.isOn(forProfile: name))
        #expect(!LockedSession.isOn(forProfile: "Some other profile"))
        #expect(!LockedSession.isOn(forProfile: nil))
    }

    // MARK: - The lock

    @Test func aLockRunsUntilItsEndAndNoLonger() {
        defer { cleanUp() }
        let now = Date()
        LockedSession.engage(until: now.addingTimeInterval(600), store: store)
        #expect(LockedSession.isLocked(now: now))

        // Not yet over: left alone.
        LockedSession.releaseIfExpired(now: now.addingTimeInterval(599), store: store)
        #expect(LockedSession.endsAt != nil)

        // Over: released.
        LockedSession.releaseIfExpired(now: now.addingTimeInterval(600), store: store)
        #expect(LockedSession.endsAt == nil)
        #expect(!LockedSession.isLocked(now: now))
    }

    /// The system's guard interval must outlast the session and meet Apple's
    /// fifteen-minute floor, or a five-minute lock would have no system-side
    /// release at all.
    @Test func theGuardIntervalOutlastsTheSessionAndMeetsTheFloor() {
        let now = Date()
        let short = LockedSession.guardInterval(until: now.addingTimeInterval(5 * 60), now: now)
        #expect(short.end.timeIntervalSince(now) == 15 * 60)

        let long = LockedSession.guardInterval(until: now.addingTimeInterval(60 * 60), now: now)
        #expect(long.end.timeIntervalSince(now) == 60 * 60 + 60)
    }

    // MARK: - The emergency exit

    @Test func theExitIsThereUntilUsed() {
        defer { cleanUp() }
        LockedSession.resetForTests()
        #expect(LockedSession.exitAvailable(now: wednesday, calendar: calendar))
    }

    @Test func oneExitPerCalendarWeek() {
        defer { cleanUp() }
        LockedSession.recordExit(now: wednesday)
        // Same week, Sunday evening: still used.
        let sunday = wednesday.addingTimeInterval(4 * 86_400 + 10 * 3600)
        #expect(!LockedSession.exitAvailable(now: sunday, calendar: calendar))
        // Next Monday: back.
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7))!
        #expect(LockedSession.exitAvailable(now: monday, calendar: calendar))
        #expect(LockedSession.nextExit(now: wednesday, calendar: calendar) == monday)
    }

    // MARK: - The session

    private func startLockedSession(_ controller: FocusSessionController) {
        controller.startFocus(profileName: "Locked test", accentHex: "7C93E8",
                              focusMinutes: 30, breakMinutes: 0,
                              isStrict: false, isLocked: true,
                              blockAll: true,
                              block: .init(), allow: .init())
    }

    @Test func aLockedSessionCannotBeEndedEarly() {
        defer { cleanUp() }
        LockedSession.resetForTests()
        let controller = FocusSessionController(
            history: SessionHistory(context: PersistenceController(inMemory: true).container.viewContext))
        startLockedSession(controller)
        defer { controller.emergencyExit() }

        #expect(controller.lockActive)
        #expect(controller.strictLockActive)   // a lock is always strict
        #expect(LockedSession.isLocked())

        controller.endEarly()
        #expect(controller.phase == .focus)
        controller.pause()
        #expect(!controller.isPaused)
    }

    @Test func theEmergencyExitEndsItOnceAWeek() {
        defer { cleanUp() }
        LockedSession.resetForTests()
        let controller = FocusSessionController(
            history: SessionHistory(context: PersistenceController(inMemory: true).container.viewContext))

        startLockedSession(controller)
        controller.emergencyExit()
        #expect(controller.phase == .summary)
        #expect(controller.summary?.endedEarly == true)
        #expect(!LockedSession.isLocked())
        #expect(!controller.emergencyExitAvailable)

        // A second locked session this week has no exit left.
        controller.dismissSummary()
        startLockedSession(controller)
        controller.emergencyExit()
        #expect(controller.phase == .focus)

        // Clean up the running session for the tests after this one.
        LockedSession.resetForTests()
        controller.emergencyExit()
        #expect(controller.phase == .summary)
    }
}
