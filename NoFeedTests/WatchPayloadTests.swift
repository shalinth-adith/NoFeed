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

    @Test func somethingElseIsNotAState() {
        #expect(WatchKeys.decode(WatchState.self, from: Data("nope".utf8)) == nil)
        #expect(WatchKeys.decode(WatchState.self, from: "not data") == nil)
    }
}
