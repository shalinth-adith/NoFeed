//
//  LockedSessionTests.swift
//  NoFeedTests
//
//  Locked sessions: strict, plus no app can be deleted, and a lock that can
//  never outlive its session. `ManagedSettingsStore` does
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

    // MARK: - The session

    private func startLockedSession(_ controller: FocusSessionController) {
        controller.startFocus(profileName: "Locked test", accentHex: "7C93E8",
                              focusMinutes: 30, breakMinutes: 0,
                              isStrict: false, isLocked: true,
                              blockAll: true,
                              block: .init(), allow: .init())
    }

    /// A lock is strict: no pause, the minute-long hold. Ending early is still
    /// there, and it lets go of the lock.
    @Test func aLockedSessionIsStrictAndCanStillBeEnded() {
        defer { cleanUp() }
        let controller = FocusSessionController(
            history: SessionHistory(context: PersistenceController(inMemory: true).container.viewContext))
        startLockedSession(controller)

        #expect(controller.lockActive)
        #expect(controller.strictLockActive)
        #expect(LockedSession.isLocked())

        controller.pause()
        #expect(!controller.isPaused)

        controller.endEarly()
        #expect(controller.phase == .summary)
        #expect(controller.summary?.endedEarly == true)
        #expect(!LockedSession.isLocked())
        #expect(!controller.lockActive)
    }
}
