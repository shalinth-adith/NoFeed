//
//  MoonGardenTests.swift
//  NoFeedTests
//
//  The Moon Garden's rules: one plant per finished session, grown by its
//  length, in its profile's tone; only this week; a full plot keeps the
//  longest; fireflies capped; and the widget's copy turns over with the week.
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

    @Test func longerSessionsGrowTaller() {
        #expect(GardenPlant.stage(forMinutes: 5) == .sprout)
        #expect(GardenPlant.stage(forMinutes: 15) == .leaf)
        #expect(GardenPlant.stage(forMinutes: 30) == .bud)
        #expect(GardenPlant.stage(forMinutes: 49) == .bud)
        #expect(GardenPlant.stage(forMinutes: 50) == .flower)
        #expect(GardenPlant.stage(forMinutes: 480) == .flower)
    }

    @Test func eachFinishedSessionThisWeekPlantsOne() {
        let garden = MoonGarden.make(for: monday,
                                     sessions: [session(-1, 60), session(0, 25, "D6A85C"), session(2, 55), session(7, 40)],
                                     attempts: 3, calendar: calendar)
        #expect(garden.plants.count == 2)                         // last Sunday and next Monday left out
        #expect(garden.plants.map(\.accentHex) == ["D6A85C", "7C93E8"])  // planted in order, in their tones
        #expect(garden.flowerCount == 1)
        #expect(garden.fireflies == 3)
    }

    /// A full plot keeps the longest sessions, still in the order planted.
    @Test func aFullPlotKeepsTheLongest() {
        var sessions = (0..<MoonGarden.maxPlants).map { session(0, 10, hour: $0 % 20) }
        sessions.append(session(6, 90, "9B8AD6"))
        let garden = MoonGarden.make(for: monday, sessions: sessions, attempts: 0, calendar: calendar)
        #expect(garden.plants.count == MoonGarden.maxPlants)
        #expect(garden.plants.last?.accentHex == "9B8AD6")
    }

    @Test func firefliesAreCapped() {
        let garden = MoonGarden.make(for: monday, sessions: [], attempts: 500, calendar: calendar)
        #expect(garden.fireflies == MoonGarden.maxFireflies)
        #expect(garden.isEmpty)
    }

    /// A plant keeps its place: the same session gives the same seed.
    @Test func plantsAreStable() {
        let a = MoonGarden.make(for: monday, sessions: [session(1, 30)], attempts: 0, calendar: calendar)
        let b = MoonGarden.make(for: monday, sessions: [session(1, 30), session(2, 20)], attempts: 0, calendar: calendar)
        #expect(a.plants.first == b.plants.first)
    }

    // MARK: - The small widget's single plant

    /// One plant the whole week grows: a seed, then about a stage every two
    /// sessions, in flower from seven (roughly one a day).
    @Test func theWeekGrowsOnePlant() {
        func stage(_ count: Int) -> GardenPlant.Stage? {
            MoonGarden.make(for: monday, sessions: (0..<count).map { session(0, 25, hour: $0) },
                            attempts: 0, calendar: calendar).weekStage
        }
        #expect(stage(0) == nil)
        #expect(stage(1) == .sprout)
        #expect(stage(3) == .leaf)
        #expect(stage(5) == .bud)
        #expect(stage(7) == .flower)
        #expect(stage(15) == .flower)
    }

    @Test func theSinglePlantTakesTheWeeksMainTone() {
        let garden = MoonGarden.make(for: monday,
                                     sessions: [session(0, 25, "D6A85C"), session(1, 25, "7C93E8"), session(2, 25, "D6A85C")],
                                     attempts: 0, calendar: calendar)
        #expect(garden.dominantHex == "D6A85C")
        #expect(MoonGarden.empty(weekStart: monday).dominantHex == nil)
    }

    // MARK: - The medium widget: one plant per day

    /// Each day's longest session, in day order, so a busy week still reads.
    @Test func onePlantPerDayKeepsEachDaysLongest() {
        let garden = MoonGarden.make(for: monday,
                                     sessions: [session(0, 20, hour: 1), session(0, 55, "D6A85C", hour: 3),
                                                session(2, 10, hour: 2), session(2, 30, "7FBE9A", hour: 5),
                                                session(4, 45, hour: 1)],
                                     attempts: 0, calendar: calendar)
        let daily = garden.onePerDay(calendar: calendar)
        #expect(daily.map(\.minutes) == [55, 30, 45])
        #expect(daily.map(\.accentHex) == ["D6A85C", "7FBE9A", "7C93E8"])
    }

    /// A garden saved before plants kept their date still shows, as the
    /// seven longest.
    @Test func undatedPlantsFallBackToTheLongestSeven() {
        let plants = (0..<10).map { GardenPlant(seed: UInt64($0), accentHex: "7C93E8", minutes: 10 + $0) }
        let daily = MoonGarden(weekStart: monday, plants: plants, fireflies: 0).onePerDay(calendar: calendar)
        #expect(daily.count == 7)
        #expect(daily.map(\.minutes) == Array(13...19))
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
    }
}
