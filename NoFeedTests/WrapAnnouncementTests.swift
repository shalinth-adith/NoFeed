//
//  WrapAnnouncementTests.swift
//  NoFeedTests
//
//  When the Wrap reminders go out: 1 pm and 7 pm, never in the next half
//  hour, a week at a time, and only until 30 January.
//

import Foundation
import Testing
@testable import NoFeed

struct WrapAnnouncementTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func dates(from now: Date, limit: Int = WrapAnnouncement.scheduledAhead) -> [Date] {
        WrapAnnouncement.fireDates(now: now, calendar: calendar, limit: limit)
    }

    @Test func twiceADayAtOneAndSeven() {
        #expect(dates(from: date(2026, 12, 27, 9), limit: 4) == [
            date(2026, 12, 27, 13), date(2026, 12, 27, 19), date(2026, 12, 28, 13), date(2026, 12, 28, 19)
        ])
    }

    @Test func neverInTheNextHalfHour() {
        #expect(dates(from: date(2026, 12, 27, 18, 45), limit: 1) == [date(2026, 12, 28, 13)])
        #expect(dates(from: date(2026, 12, 27, 12, 20), limit: 1) == [date(2026, 12, 27, 13)])
    }

    @Test func aWeekIsKeptScheduled() {
        let week = dates(from: date(2026, 12, 27, 9))
        #expect(week.count == 14)
        #expect(week.last == date(2027, 1, 2, 19))
    }

    @Test func stopsAfterTheThirtiethOfJanuary() {
        #expect(dates(from: date(2027, 1, 29, 9)) == [
            date(2027, 1, 29, 13), date(2027, 1, 29, 19), date(2027, 1, 30, 13), date(2027, 1, 30, 19)
        ])
        #expect(dates(from: date(2027, 1, 30, 20)).isEmpty)
        #expect(dates(from: date(2027, 2, 1, 9)).isEmpty)
        #expect(dates(from: date(2026, 12, 10, 9)).isEmpty)
    }

    @Test func eachSlotHasItsOwnID() {
        let ids = dates(from: date(2026, 12, 27, 9)).map { WrapAnnouncement.requestID(for: $0, calendar: calendar) }
        #expect(Set(ids).count == ids.count)
    }

    @Test func theWordsRotate() {
        let titles = (0..<3).map { WrapAnnouncement.content(year: 2026, ordinal: $0).title }
        #expect(Set(titles).count == 3)
        #expect(titles[0] == "Your 2026 Wrapped is here")
        #expect(WrapAnnouncement.content(year: 2026, ordinal: 3).title == titles[0])
    }
}
