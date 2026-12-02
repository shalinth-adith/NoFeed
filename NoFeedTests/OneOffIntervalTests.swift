//
//  OneOffIntervalTests.swift
//  NoFeedTests
//
//  The interval a one-off session is handed to DeviceActivity with. It must
//  end exactly when the session does, so the system lifts the shields on
//  time even when NoFeed is suspended, and it must meet the 15-minute
//  minimum, which a five-minute session can only do by starting in the past.
//

import Testing
import Foundation
@testable import NoFeed

struct OneOffIntervalTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func at(_ hour: Int, _ minute: Int, _ second: Int = 0, day: Int = 2) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
                                           hour: hour, minute: minute, second: second))!
    }

    private func seconds(_ c: DateComponents) -> Int {
        (c.hour ?? 0) * 3600 + (c.minute ?? 0) * 60 + (c.second ?? 0)
    }

    /// The bug: a five-minute session used to register nothing at all.
    @Test func aShortSessionEndsWhenTheSessionDoes() {
        let now = at(14, 0), end = at(14, 5)
        let interval = ScheduleCenter.oneOffInterval(now: now, end: end, calendar: calendar)
        #expect(interval.end.hour == 14 && interval.end.minute == 5 && interval.end.second == 0)
        // Starts 16 minutes before the end: in the past, and over the floor.
        #expect(interval.start.hour == 13 && interval.start.minute == 49)
        #expect(seconds(interval.end) - seconds(interval.start) >= 15 * 60)
        #expect(interval.start.day == nil, "same-day intervals stay times of day")
    }

    /// A long session is registered exactly as before: from now to its end.
    @Test func aLongSessionStartsNow() {
        let now = at(9, 30, 12), end = at(9, 55, 12)
        let interval = ScheduleCenter.oneOffInterval(now: now, end: end, calendar: calendar)
        #expect(interval.start.hour == 9 && interval.start.minute == 30 && interval.start.second == 12)
        #expect(interval.end.hour == 9 && interval.end.minute == 55)
        #expect(interval.start.day == nil)
    }

    /// No session length can produce an interval under the minimum.
    @Test(arguments: [1, 5, 10, 14, 15, 16, 25, 120])
    func everyIntervalMeetsTheFloor(minutes: Int) {
        let now = at(12, 0)
        let end = now.addingTimeInterval(TimeInterval(minutes * 60))
        let interval = ScheduleCenter.oneOffInterval(now: now, end: end, calendar: calendar)
        #expect(seconds(interval.end) - seconds(interval.start) >= 15 * 60)
    }

    /// Back-dating across midnight would read as "starts tonight", so those
    /// intervals carry their dates.
    @Test func aShortSessionJustAfterMidnightCarriesItsDates() {
        let now = at(0, 2, day: 3), end = at(0, 7, day: 3)
        let interval = ScheduleCenter.oneOffInterval(now: now, end: end, calendar: calendar)
        #expect(interval.start.day == 2 && interval.start.hour == 23 && interval.start.minute == 51)
        #expect(interval.end.day == 3 && interval.end.hour == 0 && interval.end.minute == 7)
    }

    /// A long session crossing midnight starts now, so it keeps the times of
    /// day that have always worked for it.
    @Test func aLongSessionAcrossMidnightIsUnchanged() {
        let now = at(23, 50), end = at(0, 15, day: 3)
        let interval = ScheduleCenter.oneOffInterval(now: now, end: end, calendar: calendar)
        #expect(interval.start.day == nil && interval.start.hour == 23 && interval.start.minute == 50)
        #expect(interval.end.day == nil && interval.end.hour == 0 && interval.end.minute == 15)
    }
}
