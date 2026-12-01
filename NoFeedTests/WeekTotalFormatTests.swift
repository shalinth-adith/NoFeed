//
//  WeekTotalFormatTests.swift
//  NoFeedTests
//
//  Insights says time the way people say it ("6 min", "1 hr 25 min"),
//  never as a decimal of an hour ("0.1 hours").
//

import Testing
import Foundation
@testable import NoFeed

@MainActor
struct WeekTotalFormatTests {

    @Test func underAnHourIsMinutes() {
        let text = FocusTime.text(6)
        #expect(text.contains("6"))
        #expect(text.contains("min"))
        #expect(!text.contains("."))
    }

    @Test func overAnHourIsHoursAndMinutes() {
        let text = FocusTime.text(85)
        #expect(text.contains("1"))
        #expect(text.contains("25"))
        #expect(!text.contains("."))
        #expect(!text.contains(","))
    }

    @Test func wholeHoursDropTheMinutes() {
        #expect(!FocusTime.text(420).contains("min"))
    }

    @Test func nothingYetIsZeroMinutes() {
        let text = FocusTime.text(0)
        #expect(text.contains("0"))
        #expect(text.contains("min"))
    }
}
