//
//  ReviewPromptTests.swift
//  NoFeedTests
//
//  The rating request: first on the third completed session, then at most once
//  per new version after ten more sessions and ninety days, three times ever.
//  Each test gets its own UserDefaults suite so nothing touches the App Group.
//

import Testing
import Foundation
@testable import NoFeed

struct ReviewPromptTests {

    private func freshDefaults() -> UserDefaults {
        let name = "ReviewPromptTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func days(_ n: Int) -> Date { start.addingTimeInterval(Double(n) * 86_400) }

    /// Runs `n` sessions and returns how many of them asked.
    @discardableResult
    private func sessions(_ n: Int, version: String, at date: Date, _ d: UserDefaults) -> Int {
        (0..<n).filter { _ in ReviewPrompt.recordCompletedSession(version: version, now: date, defaults: d) }.count
    }

    @Test func firstAskIsOnTheThirdCompletedSession() {
        let d = freshDefaults()
        #expect(!ReviewPrompt.recordCompletedSession(version: "2.3", now: start, defaults: d))
        #expect(!ReviewPrompt.recordCompletedSession(version: "2.3", now: start, defaults: d))
        #expect(ReviewPrompt.recordCompletedSession(version: "2.3", now: start, defaults: d))
        #expect(ReviewPrompt.hasRequested(defaults: d))
    }

    @Test func neverTwiceInTheSameVersion() {
        let d = freshDefaults()
        sessions(3, version: "2.3", at: start, d)
        #expect(sessions(50, version: "2.3", at: days(400), d) == 0)
    }

    @Test func aNewVersionAsksAgainOnlyAfterTenSessionsAndNinetyDays() {
        let d = freshDefaults()
        sessions(3, version: "2.3", at: start, d)
        // Enough sessions, too soon.
        #expect(sessions(12, version: "2.4", at: days(30), d) == 0)
        // Enough time and sessions: the next one asks, once.
        #expect(sessions(5, version: "2.4", at: days(91), d) == 1)
    }

    @Test func aNewVersionNeedsTenMoreSessions() {
        let d = freshDefaults()
        sessions(3, version: "2.3", at: start, d)
        #expect(sessions(9, version: "2.4", at: days(200), d) == 0)
        #expect(sessions(1, version: "2.4", at: days(200), d) == 1)
    }

    @Test func threeAsksThenNeverAgain() {
        let d = freshDefaults()
        sessions(3, version: "1", at: start, d)
        sessions(10, version: "2", at: days(100), d)
        sessions(10, version: "3", at: days(200), d)
        #expect(ReviewPrompt.timesRequested(defaults: d) == 3)
        #expect(sessions(100, version: "4", at: days(400), d) == 0)
    }

    /// An install that already asked under the old one-shot build counts that
    /// ask, and can be asked again in a later version.
    @Test func anAskFromTheOldBuildCountsAsOne() {
        let d = freshDefaults()
        d.set(3, forKey: "reviewPromptCompletedSessions")
        d.set(true, forKey: "reviewPromptRequested")
        #expect(ReviewPrompt.timesRequested(defaults: d) == 1)
        #expect(sessions(9, version: "2.4", at: start, d) == 0)
        #expect(sessions(1, version: "2.4", at: start, d) == 1)
    }

    /// Opening the review page from Settings means they have rated: no more
    /// asks, in this version or any later one.
    @Test func openingTheReviewPageStopsTheAsking() {
        let d = freshDefaults()
        sessions(2, version: "2.3", at: start, d)
        ReviewPrompt.recordOpenedReviewPage(defaults: d)
        #expect(sessions(1, version: "2.3", at: start, d) == 0)
        #expect(sessions(100, version: "9", at: days(1000), d) == 0)
    }

    /// "Not Now" is never followed by another ask within a day or two.
    @Test func noSecondAskWithinNinetyDays() {
        let d = freshDefaults()
        sessions(3, version: "2.3", at: start, d)
        #expect(sessions(30, version: "2.4", at: days(2), d) == 0)
        #expect(sessions(30, version: "2.4", at: days(89), d) == 0)
    }

    @Test func resetForgetsEverything() {
        let d = freshDefaults()
        sessions(3, version: "2.3", at: start, d)
        ReviewPrompt.reset(defaults: d)
        #expect(!ReviewPrompt.hasRequested(defaults: d))
        #expect(!ReviewPrompt.recordCompletedSession(version: "2.3", now: start, defaults: d))
    }
}
