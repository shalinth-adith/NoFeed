//
//  YearWrapShareCardTests.swift
//  NoFeedTests
//
//  The image the Wrap's Share button posts: Story-sized, opaque, and drawn for
//  every tier, including the one with no numbers to show.
//

import Foundation
import Testing
import UIKit
@testable import NoFeed

@MainActor
struct YearWrapShareCardTests {
    private func year(days: Int) -> WrapFocusYear {
        WrapFocusYear(year: 2026, daysShowedUp: days, focusMinutes: days * 42, sessionsFinished: days * 2,
                      blockedOpens: days * 3, longestSessionMinutes: 50, bestStreak: min(days, 7),
                      topProfile: "Work", accentHex: "7C93E8")
    }

    @Test(arguments: [0, 11, 142])
    func rendersAFullScreenStoryImage(days: Int) throws {
        let data = try SharedYearWrapCard(focus: year(days: days)).pngData()
        let image = try #require(UIImage(data: data))
        #expect(image.size.width * image.scale == 1080)
        #expect(image.size.height * image.scale == 1920)
        // Left in the Simulator's temporary folder, to look at by eye.
        try? data.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("nofeed-wrap-share-\(days).png"))
    }

    @Test func namesTheFileForTheYear() {
        #expect(SharedYearWrapCard(focus: year(days: 11)).suggestedName == "nofeed-2026-wrapped")
    }
}
