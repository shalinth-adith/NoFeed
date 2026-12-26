//
//  YearWrapTests.swift
//  NoFeedTests
//
//  The Year End Wrap's numbers: when it is offered, what NoFeed's year adds up
//  to, and how far a few weeks of Screen Time can honestly be stretched.
//

import Foundation
import Testing
@testable import NoFeed

struct YearWrapTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    // MARK: Season

    @Test func theWrapIsAboutTheYearEndingInDecemberAndTheYearGoneInJanuary() {
        #expect(WrapSeason.year(for: date(2026, 12, 26), calendar: calendar) == 2026)
        #expect(WrapSeason.year(for: date(2027, 1, 10), calendar: calendar) == 2026)
    }

    @Test func homeShowsItFromTwentiethDecemberToFifteenthJanuary() {
        #expect(!WrapSeason.showsOnHome(date(2026, 12, 19), calendar: calendar))
        #expect(WrapSeason.showsOnHome(date(2026, 12, 20), calendar: calendar))
        #expect(WrapSeason.showsOnHome(date(2027, 1, 30), calendar: calendar))
        #expect(!WrapSeason.showsOnHome(date(2027, 1, 31), calendar: calendar))
        #expect(!WrapSeason.showsOnHome(date(2026, 7, 1), calendar: calendar))
    }

    @Test func insightsKeepsItUntilTheEndOfFebruary() {
        #expect(WrapSeason.showsOnInsights(date(2027, 2, 28), calendar: calendar))
        #expect(!WrapSeason.showsOnInsights(date(2027, 3, 1), calendar: calendar))
        #expect(!WrapSeason.showsOnInsights(date(2026, 12, 19), calendar: calendar))
    }

    @Test func theIntervalStopsAtNowAndAtTheEndOfTheYear() {
        let now = date(2026, 12, 26)
        #expect(WrapSeason.interval(for: 2026, now: now, calendar: calendar).end == now)
        let later = WrapSeason.interval(for: 2026, now: date(2027, 1, 5), calendar: calendar)
        #expect(later.end == date(2027, 1, 1, 0))
        #expect(WrapSeason.daysIn(2028, calendar: calendar) == 366)
    }

    // MARK: NoFeed's year

    @Test func theYearCountsOnlyItsOwnSessionsDaysAndBlockedOpens() {
        let sessions: [(start: Date, minutes: Int, profile: String?)] = [
            (date(2026, 3, 1), 25, "Work"), (date(2026, 3, 1, 18), 50, "Study"),
            (date(2026, 3, 2), 25, "Work"), (date(2026, 3, 3), 25, "Work"),
            (date(2026, 6, 9), 90, "Study"),
            (date(2025, 12, 31), 600, "Work"),   // last year: left out
        ]
        let blocked = ["2026-03-01": 4, "2026-11-30": 6, "2025-12-31": 50]
        let year = WrapFocusYear.build(year: 2026, sessions: sessions, blockedOpensByDay: blocked,
                                       accentHex: "7C93E8", calendar: calendar)
        #expect(year.daysShowedUp == 4)
        #expect(year.sessionsFinished == 5)
        #expect(year.focusMinutes == 215)
        #expect(year.blockedOpens == 10)
        #expect(year.longestSessionMinutes == 90)
        #expect(year.bestStreak == 3)
        #expect(year.topProfile == "Study")   // 140 min against Work's 75
        #expect(!year.isEmpty)
    }

    @Test func aYearWithNothingInItIsEmpty() {
        let year = WrapFocusYear.build(year: 2026, sessions: [], blockedOpensByDay: [:], accentHex: "7C93E8")
        #expect(year.isEmpty)
        #expect(year.bestStreak == 0)
        #expect(year.topProfile == nil)
    }

    @Test func theHandoffRoundTripsThroughTheAppGroup() {
        let defaults = UserDefaults(suiteName: "YearWrapTests.\(UUID())")!
        let year = WrapFocusYear(year: 2026, daysShowedUp: 3, focusMinutes: 90, sessionsFinished: 4,
                                 blockedOpens: 7, longestSessionMinutes: 50, bestStreak: 2,
                                 topProfile: "Work", accentHex: "7C93E8")
        WrapHandoff.save(year, defaults: defaults)
        #expect(WrapHandoff.load(year: 2026, defaults: defaults) == year)
        #expect(WrapHandoff.load(year: 2025, defaults: defaults) == nil)
    }

    @Test func cardOneMeetsPeopleByTheDaysTheyShowedUp() {
        #expect(WrapFocusTier(daysShowedUp: 0) == .freshStart)
        #expect(WrapFocusTier(daysShowedUp: 1) == .firstSteps)
        #expect(WrapFocusTier(daysShowedUp: 6) == .firstSteps)
        #expect(WrapFocusTier(daysShowedUp: 7) == .building)
        #expect(WrapFocusTier(daysShowedUp: 29) == .building)
        #expect(WrapFocusTier(daysShowedUp: 30) == .steady)
        #expect(WrapFocusTier(daysShowedUp: 99) == .steady)
        #expect(WrapFocusTier(daysShowedUp: 100) == .allIn)
        #expect(WrapFocusTier(daysShowedUp: 365) == .allIn)
    }

    @Test func theTierNotesOnlyClaimWhatTheNumbersSay() {
        func year(_ days: Int) -> WrapFocusYear {
            WrapFocusYear(year: 2026, daysShowedUp: days, focusMinutes: days * 30, sessionsFinished: days,
                          blockedOpens: 0, longestSessionMinutes: 30, bestStreak: 1, topProfile: nil, accentHex: "7C93E8")
        }
        // "More than one day in every week" needs at least 52 focus days.
        #expect(year(30).oneDayInEvery == 12)
        #expect(year(52).oneDayInEvery == 7)
        #expect(year(142).percentOfDays == 39)
        #expect(year(0).oneDayInEvery == 0)
    }

    // MARK: Screen Time

    private func screenTime(days: Int, minutesPerDay: [Double]) -> WrapScreenTime {
        WrapScreenTime(year: 2026,
                       topApps: minutesPerDay.enumerated().map {
                           WrapApp(id: "\($0.offset)", name: "App \($0.offset)", measuredMinutes: $0.element * Double(days))
                       },
                       measuredDays: days, daysInYear: 365)
    }

    @Test func aYearIsTheAverageRecordedDayTimesTheDaysInTheYear() {
        let data = screenTime(days: 24, minutesPerDay: [60, 30])
        #expect(data.minutesPerDay(data.topApps[0]) == 60)
        #expect(data.yearHours(data.topApps[0]) == 365)
        #expect(data.yearHours(data.topApps[1]) == 183)   // 182.5 rounds up
        #expect(data.totalYearHours == 548)
        #expect(data.totalYearDays == 22)                 // rounded down, never overstated
    }

    @Test func theRoadmapsStopsAreOneNumberConverted() {
        let data = screenTime(days: 24, minutesPerDay: [60, 30])
        #expect(data.yearMinutes(data.topApps[0]) == 21_900)
        #expect(data.totalYearMinutes == 32_850)
        #expect(data.totalYearHours == Int((Double(data.totalYearMinutes) / 60).rounded()))
        #expect(data.totalYearDays == data.totalYearHours / 24)
        #expect(data.percentOfYear == 6)                  // 32,850 of 525,600 minutes
    }

    @Test func aThirdHandsBackTwoThirds() {
        let data = screenTime(days: 10, minutesPerDay: [72, 18])   // 90 min a day
        #expect(data.minutesBackPerDayAtAThird == 60)
        #expect(data.hoursBackAtAThird == Int((Double(data.totalYearHours) * 2 / 3).rounded()))
        #expect(data.daysBackAtAThird == data.hoursBackAtAThird / 24)
    }

    @Test func pickupsAreTheAverageRecordedDayOverTheYear() {
        var data = screenTime(days: 10, minutesPerDay: [60, 30])
        data.topApps[0].measuredPickups = 200   // 20 a day
        data.topApps[1].measuredPickups = 50    // 5 a day
        #expect(data.pickupsPerDay == 25)
        #expect(data.totalYearPickups == 25 * 365)
        #expect(data.yearPickups(data.topApps[1]) == 5 * 365)
        #expect(WrapScreenTime(year: 2026, topApps: [], measuredDays: 0, daysInYear: 365).totalYearPickups == 0)
    }

    @Test func hoursAreWrittenAsHrNeverH() {
        #expect(FocusHours.hrs(1) == "1 hr")
        #expect(FocusHours.hrs(316) == "316 hrs")
        #expect(FocusHours.hrs(1003) == "\(1003.formatted()) hrs")
        #expect(FocusHours.text(45) == "45 min")
        #expect(FocusHours.text(60) == "1 hr")
    }

    @Test func tooFewDaysIsNotEnoughToEstimateAYear() {
        #expect(!screenTime(days: 2, minutesPerDay: [60]).hasEnough)
        #expect(screenTime(days: 3, minutesPerDay: [60]).hasEnough)
        #expect(!screenTime(days: 30, minutesPerDay: []).hasEnough)
        #expect(screenTime(days: 0, minutesPerDay: [60]).minutesPerDay(WrapApp(id: "a", name: "a", measuredMinutes: 60)) == 0)
    }
}

@Suite("Wrap stepped numbers")
struct WrapStepRollingTests {
    @Test("no two steps in a row end in the same digit, and the total is untouched")
    func distinctLastDigits() {
        let cases: [([Int], Int)] = [
            ([7665, 10585, 15695, 25185, 28470], 0),
            ([4680, 9410, 14190, 18980], 0),
            ([21640, 7776, 2794, 1004], 60224),
            ([10, 20, 30, 40, 50, 60], 0),
            ([5, 5], 5),
        ]
        for (values, shown) in cases {
            let rolled = WrapStep.rolling(values, after: shown)
            #expect(rolled.last == values.last)
            var previous = shown
            for (index, value) in rolled.enumerated() {
                if index < rolled.count - 1 { #expect(value % 10 != previous % 10) }
                #expect(abs(value - values[index]) <= 3)
                previous = value
            }
            if rolled.count >= 2 { #expect(rolled[rolled.count - 2] % 10 != rolled[rolled.count - 1] % 10) }
        }
    }
}
