//
//  LaunchFixTests.swift
//  NoFeedTests
//
//  The smaller fixes from the 2.3 launch review: notifications that fit
//  under iOS's 64-request cap, an auto-start log that no longer grows by a
//  key a day, and the one monitoring failure the user is told about.
//

import Testing
import Foundation
import DeviceActivity
@testable import NoFeed

struct NotificationSlotTests {
    /// An every-day schedule takes one daily trigger, not seven weekly ones.
    @Test func everyDayIsOneDailySlot() {
        #expect(NotificationService.slots(for: Set(1...7)) == [nil])
    }

    /// Selected weekdays keep a trigger each, in order.
    @Test func selectedWeekdaysKeepTheirOwn() {
        #expect(NotificationService.slots(for: [6, 2, 4]) == [2, 4, 6])
        #expect(NotificationService.slots(for: [1]) == [1])
        #expect(NotificationService.slots(for: []).isEmpty)
    }
}

@Suite(.serialized)
struct AutoStartLogTests {
    private func freshDefaults() -> UserDefaults {
        let name = "AutoStartLogTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func day(_ d: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: d, hour: 9))!
    }

    @Test func startedTodayIsRememberedForToday() {
        let defaults = freshDefaults(), id = UUID()
        #expect(!ScheduleAutoStartLog.didStart(id, on: day(2), defaults: defaults))
        ScheduleAutoStartLog.markStarted(id, on: day(2), defaults: defaults)
        #expect(ScheduleAutoStartLog.didStart(id, on: day(2), defaults: defaults))
        #expect(!ScheduleAutoStartLog.didStart(id, on: day(3), defaults: defaults))
    }

    /// Days of starts leave one key per schedule, and the old per-day keys go.
    @Test func theLogDoesNotGrow() {
        let defaults = freshDefaults(), id = UUID()
        defaults.set(true, forKey: "autostart.\(id.uuidString).2026-11-30")
        defaults.set(true, forKey: "autostart.\(id.uuidString).2026-12-01")
        defaults.set("keep me", forKey: "unrelated")
        for d in 2...9 { ScheduleAutoStartLog.markStarted(id, on: day(d), defaults: defaults) }
        let keys = defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("autostart.") }
        #expect(keys == ["autostart.\(id.uuidString)"])
        #expect(defaults.string(forKey: "unrelated") == "keep me")
        #expect(ScheduleAutoStartLog.didStart(id, on: day(9), defaults: defaults))
    }
}

struct MonitoringCapacityTests {
    /// Only running out of room is reported; other failures surface elsewhere.
    @Test func onlyTheCapIsTheUsersToFix() {
        #expect(MonitoringCapacity.isCapacityError(DeviceActivityCenter.MonitoringError.excessiveActivities))
        #expect(!MonitoringCapacity.isCapacityError(DeviceActivityCenter.MonitoringError.unauthorized))
        #expect(!MonitoringCapacity.isCapacityError(CocoaError(.fileNoSuchFile)))
    }
}
