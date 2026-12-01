//
//  WatchPayloadTests.swift
//  NoFeedTests
//
//  The iPhone–Watch message format. Both sides compile Shared/WatchPayload,
//  so these pin what crosses the link: state round-trips exactly, commands
//  survive the trip, and the Watch's hold matches the iPhone's.
//

import Testing
import Foundation
@testable import NoFeed

struct WatchPayloadTests {

    @Test func stateRoundTrips() throws {
        let state = WatchState(
            phase: .focus, profileName: "Work", accentHex: "7C93E8",
            endsAt: Date(timeIntervalSinceReferenceDate: 800_000_000),
            remainingSeconds: nil, isStrict: true,
            profiles: [WatchProfile(id: UUID(), name: "Work", accentHex: "7C93E8", minutes: 25)],
            activeProfileID: nil, canBlock: true)
        let data = try #require(WatchKeys.encode(state))
        #expect(WatchKeys.decode(WatchState.self, from: data) == state)
    }

    @Test func commandsRoundTrip() throws {
        let id = UUID()
        for command in [WatchCommand.start(profileID: id), .start(profileID: nil), .endEarly] {
            let data = try #require(WatchKeys.encode(command))
            #expect(WatchKeys.decode(WatchCommand.self, from: data) == command)
        }
    }

    /// Ending early from the Watch asks the same of the finger as the iPhone:
    /// three seconds, or a full minute when strict (or locked).
    @Test func theWatchHoldMatchesTheIPhone() {
        #expect(WatchState(phase: .focus, isStrict: false, profiles: [], canBlock: true).holdSeconds == 3)
        #expect(WatchState(phase: .focus, isStrict: true, profiles: [], canBlock: true).holdSeconds == 60)
    }

    // MARK: - The ring and the watch face

    /// A Watch holding a state saved before the ring and the garden existed
    /// still reads it: the new fields are simply empty.
    @Test func anOlderStateStillDecodes() throws {
        let old = #"{"phase":"focus","isStrict":false,"profiles":[],"canBlock":true,"endsAt":0}"#
        let state = try #require(WatchKeys.decode(WatchState.self, from: Data(old.utf8)))
        #expect(state.phase == .focus)
        #expect(state.totalSeconds == nil)
        #expect(state.startedAt == nil)
        #expect(state.sessionsToday() == 0)
    }

    /// The ring's start is the end less the phase's length.
    @Test func theRingKnowsWhenThePhaseBegan() {
        let end = Date(timeIntervalSinceReferenceDate: 10_000)
        let state = WatchState(phase: .focus, endsAt: end, isStrict: false, profiles: [], canBlock: true,
                               totalSeconds: 1500)
        #expect(state.startedAt == end.addingTimeInterval(-1500))
    }

    /// Today's plant belongs to today: once the day turns, the face shows a
    /// seed even if the iPhone has not said anything since.
    @Test func yesterdaysFlowerIsTodaysSeed() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2))!
        let state = WatchState(phase: .idle, isStrict: false, profiles: [], canBlock: true,
                               todaySessions: 5, todayHex: "7C93E8", todayDay: today)
        #expect(state.sessionsToday(now: today.addingTimeInterval(20 * 3600), calendar: calendar) == 5)
        #expect(state.sessionsToday(now: today.addingTimeInterval(25 * 3600), calendar: calendar) == 0)
    }

    @Test func somethingElseIsNotAState() {
        #expect(WatchKeys.decode(WatchState.self, from: Data("nope".utf8)) == nil)
        #expect(WatchKeys.decode(WatchState.self, from: "not data") == nil)
    }
}
