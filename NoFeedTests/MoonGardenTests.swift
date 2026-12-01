//
//  MoonGardenTests.swift
//  NoFeedTests
//
//  The Moon Garden's rules: one plant per day, grown by how many sessions
//  were finished that day (not how long they were), in the day's main tone;
//  only this week; fireflies capped; and the widget's copy turns over with
//  the week.
//

import Testing
import Foundation
@testable import NoFeed

struct MoonGardenTests {

    /// Monday-first, UTC, so weeks never depend on the machine.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// Monday 7 December 2026, 09:00 UTC.
    private var monday: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))! }

    private func session(_ day: Int, _ minutes: Int, _ hex: String = "7C93E8", hour: Int = 0) -> MoonGarden.Session {
        MoonGarden.Session(startedAt: monday.addingTimeInterval(Double(day) * 86_400 + Double(hour) * 3600),
                           minutes: minutes, accentHex: hex)
    }

    /// The number of sessions grows the plant; five in a day is a flower.
    @Test func moreSessionsInADayGrowFurther() {
        #expect(GardenPlant.stage(forSessions: 1) == .sprout)
        #expect(GardenPlant.stage(forSessions: 2) == .leaf)
        #expect(GardenPlant.stage(forSessions: 3) == .bud)
        #expect(GardenPlant.stage(forSessions: 4) == .bud)
        #expect(GardenPlant.stage(forSessions: 5) == .flower)
        #expect(GardenPlant.stage(forSessions: 12) == .flower)
    }

    /// Five five-minute sessions flower as well as five long ones.
    @Test func lengthDoesNotMatter() {
        let short = MoonGarden.make(for: monday, sessions: (0..<5).map { session(1, 5, hour: $0) },
                                    attempts: 0, calendar: calendar)
        let long = MoonGarden.make(for: monday, sessions: (0..<5).map { session(1, 90, hour: $0 * 2) },
                                   attempts: 0, calendar: calendar)
        #expect(short.plants.first?.stage == .flower)
        #expect(long.plants.first?.stage == .flower)
        #expect(MoonGarden.make(for: monday, sessions: [session(1, 240)], attempts: 0,
                                calendar: calendar).plants.first?.stage == .sprout)
    }

    /// One plant per day that had a session, in its own patch; a day with
    /// none leaves its patch bare; last week and next week are left out.
    @Test func eachDayGrowsOnePlant() {
        let garden = MoonGarden.make(for: monday,
                                     sessions: [session(-1, 60), session(0, 25, hour: 1), session(0, 10, hour: 3),
                                                session(3, 55), session(7, 40)],
                                     attempts: 3, calendar: calendar)
        #expect(garden.plants.count == 2)
        #expect(garden.plants.map(\.dayIndex) == [0, 3])
        #expect(garden.plants.map(\.sessions) == [2, 1])
        #expect(garden.plants.map(\.minutes) == [35, 55])
        #expect(garden.sessionCount == 3)
        #expect(garden.fireflies == 3)
    }

    /// The day's plant is in the tone most of its sessions were in.
    @Test func aDayTakesItsMainTone() {
        let garden = MoonGarden.make(for: monday,
                                     sessions: [session(2, 25, "D6A85C", hour: 1), session(2, 50, "7C93E8", hour: 2),
                                                session(2, 15, "D6A85C", hour: 3)],
                                     attempts: 0, calendar: calendar)
        #expect(garden.plants.first?.accentHex == "D6A85C")
    }

    @Test func firefliesAreCapped() {
        let garden = MoonGarden.make(for: monday, sessions: [], attempts: 500, calendar: calendar)
        #expect(garden.fireflies == MoonGarden.maxFireflies)
        #expect(garden.isEmpty)
    }

    /// A plant keeps its shape as its day grows: the same day gives the same seed.
    @Test func plantsAreStable() {
        let a = MoonGarden.make(for: monday, sessions: [session(1, 30)], attempts: 0, calendar: calendar)
        let b = MoonGarden.make(for: monday, sessions: [session(1, 30), session(1, 20, hour: 2)],
                                attempts: 0, calendar: calendar)
        #expect(a.plants.first?.seed == b.plants.first?.seed)
        #expect(b.plants.first?.stage == .leaf)
    }

    /// The small widget shows today's plant, and nothing on a day without one.
    @Test func todaysPlant() {
        let garden = MoonGarden.make(for: monday, sessions: [session(0, 30), session(2, 20)],
                                     attempts: 0, calendar: calendar)
        #expect(garden.plant(on: monday.addingTimeInterval(2 * 86_400 + 3600), calendar: calendar)?.dayIndex == 2)
        #expect(garden.plant(on: monday.addingTimeInterval(86_400), calendar: calendar) == nil)
    }

    // MARK: - The widget's timeline

    /// The widget redraws at every midnight left in the week and at the start
    /// of next week: a minute before midnight, the next redraw is midnight.
    @Test func theWidgetRedrawsEachMidnight() {
        let thursday2359 = monday.addingTimeInterval(3 * 86_400 + 15 * 3600 - 60)   // 23:59 Thursday
        let dates = GardenStore.timelineDates(after: thursday2359, calendar: calendar)
        let friday = calendar.date(byAdding: .day, value: 4, to: calendar.startOfDay(for: monday))!
        #expect(dates.first == thursday2359)
        #expect(dates[1] == friday)                         // one minute later, not next week
        #expect(dates.count == 5)                           // now, Fri, Sat, Sun midnights, next Monday
        #expect(dates.last == calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: monday)))
        #expect(zip(dates, dates.dropFirst()).allSatisfy { $0 < $1 })
    }

    /// What the small widget shows across that midnight: today's flower until
    /// 23:59, a seed from 00:00 (no plant on the new day yet).
    @Test func theSmallWidgetIsASeedAfterMidnight() {
        let garden = MoonGarden.make(for: monday, sessions: (0..<5).map { session(3, 10, hour: $0) },
                                     attempts: 0, calendar: calendar)
        let dates = GardenStore.timelineDates(after: monday.addingTimeInterval(3 * 86_400 + 15 * 3600 - 60),
                                              calendar: calendar)
        #expect(garden.plant(on: dates[0], calendar: calendar)?.stage == .flower)
        #expect(garden.plant(on: dates[1], calendar: calendar) == nil)
    }

    // MARK: - The widget's copy

    private func freshDefaults() -> UserDefaults {
        let name = "MoonGardenTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func theWidgetSeesThisWeeksGarden() {
        let defaults = freshDefaults()
        let garden = MoonGarden.make(for: monday, sessions: [session(0, 30)], attempts: 1, calendar: calendar)
        GardenStore.save(garden, defaults: defaults)
        #expect(GardenStore.current(now: monday.addingTimeInterval(3 * 86_400), calendar: calendar,
                                    defaults: defaults) == garden)
    }

    /// Monday comes whether or not NoFeed has been opened: last week's garden
    /// reads as a fresh plot.
    @Test func aNewWeekStartsAFreshPlot() {
        let defaults = freshDefaults()
        let garden = MoonGarden.make(for: monday, sessions: [session(0, 30)], attempts: 1, calendar: calendar)
        GardenStore.save(garden, defaults: defaults)
        let nextWeek = monday.addingTimeInterval(7 * 86_400)
        let current = GardenStore.current(now: nextWeek, calendar: calendar, defaults: defaults)
        #expect(current.isEmpty)
        #expect(calendar.isDate(current.weekStart, equalTo: nextWeek, toGranularity: .weekOfYear))
        #expect(GardenStore.nextWeekStart(after: monday, calendar: calendar) == calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: monday)))
        #expect(GardenStore.nextDayStart(after: monday, calendar: calendar) == calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: monday)))
    }
}
