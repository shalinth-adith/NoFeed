//
//  WrapAnnouncementTests.swift
//  NoFeedTests
//
//  When "Your Wrapped is here" goes out: 7 pm, never in the next half hour,
//  and only while the Wrap is on Home.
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

    @Test func goesOutAtSevenThatEvening() {
        #expect(WrapAnnouncement.fireDate(now: date(2026, 12, 27, 9), calendar: calendar) == date(2026, 12, 27, 19))
    }

    @Test func neverInTheNextHalfHour() {
        #expect(WrapAnnouncement.fireDate(now: date(2026, 12, 27, 18, 45), calendar: calendar) == date(2026, 12, 28, 19))
        #expect(WrapAnnouncement.fireDate(now: date(2026, 12, 27, 18, 20), calendar: calendar) == date(2026, 12, 27, 19))
    }

    @Test func afterSevenItWaitsForTomorrow() {
        #expect(WrapAnnouncement.fireDate(now: date(2026, 12, 27, 21), calendar: calendar) == date(2026, 12, 28, 19))
    }

    @Test func onlyWhileTheWrapIsOnHome() {
        #expect(WrapAnnouncement.fireDate(now: date(2026, 12, 10, 9), calendar: calendar) == nil)
        #expect(WrapAnnouncement.fireDate(now: date(2027, 1, 15, 9), calendar: calendar) == date(2027, 1, 15, 19))
        // Late on the last day: tomorrow's 7 pm is past the season, so nothing.
        #expect(WrapAnnouncement.fireDate(now: date(2027, 1, 15, 22), calendar: calendar) == nil)
        #expect(WrapAnnouncement.fireDate(now: date(2027, 2, 1, 9), calendar: calendar) == nil)
    }

    @Test func eachYearHasItsOwnNotification() {
        #expect(WrapAnnouncement.requestID(2026) != WrapAnnouncement.requestID(2027))
    }
}
