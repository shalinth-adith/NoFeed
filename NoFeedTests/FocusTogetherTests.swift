//
//  FocusTogetherTests.swift
//  NoFeedTests
//
//  Focus with a friend: the invite link, and what goes over SharePlay. The
//  SharePlay session itself needs two devices; this covers everything around
//  it that decides what each side does.
//

import Testing
import Foundation
@testable import NoFeed

struct FocusTogetherTests {

    private let end = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func theInviteLinkCarriesOnlyTheLengthAndEndTime() {
        let url = TogetherInvite(minutes: 25, endsAt: end).webURL
        #expect(url.absoluteString ==
                "https://shalinth-adith.github.io/NoFeed/together.html#m=25&end=1800000000")
    }

    @Test func theAppLinkReadsBack() throws {
        let invite = try #require(TogetherInvite(url: URL(string: "nofeed://together?m=25&end=1800000000")!))
        #expect(invite == TogetherInvite(minutes: 25, endsAt: end))
    }

    @Test func otherLinksAreNotInvites() {
        #expect(TogetherInvite(url: URL(string: "nofeed://start")!) == nil)
        #expect(TogetherInvite(url: URL(string: "nofeed://together?m=0&end=1800000000")!) == nil)
        #expect(TogetherInvite(url: URL(string: "nofeed://together?m=9999&end=1800000000")!) == nil)
        #expect(TogetherInvite(url: URL(string: "https://example.test/together?m=25&end=1")!) == nil)
    }

    /// Joining late focuses for the time that is left, so both end together.
    @Test func joiningLateFocusesForWhatIsLeft() {
        let invite = TogetherInvite(minutes: 25, endsAt: end)
        #expect(invite.minutesLeft(now: end.addingTimeInterval(-10 * 60)) == 10)
        // Opened a few seconds after the link was made: still 10, not 9.
        #expect(invite.minutesLeft(now: end.addingTimeInterval(-10 * 60 + 5)) == 10)
        #expect(invite.minutesLeft(now: end.addingTimeInterval(-30 * 60)) == 25)  // never longer than asked
    }

    @Test func aFinishedInviteStartsNothing() {
        let invite = TogetherInvite(minutes: 25, endsAt: end)
        #expect(invite.minutesLeft(now: end.addingTimeInterval(-30)) == nil)
        #expect(invite.minutesLeft(now: end.addingTimeInterval(60)) == nil)
    }

    /// The whole message: one word. No name, no profile, no apps.
    @Test func theOnlyThingSentIsAState() throws {
        let data = try JSONEncoder().encode(PartnerUpdate(state: .endedEarly))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["state"])
        #expect(try JSONDecoder().decode(PartnerUpdate.self, from: data) == PartnerUpdate(state: .endedEarly))
    }
}
