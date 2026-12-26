//
//  WrapStoryTapTests.swift
//  NoFeedUITests
//
//  Taps through the Year Wrap Story the way a finger does. Meant for a real
//  iPhone, where cards 2–9 are a live Screen Time view: a touch there has to
//  get past that view to the player, which the Simulator never tests.
//
//  The app writes what it received to Documents/wrap-touch.log (DEBUG, with
//  NoFeedFrameMonitor); copy it off with `devicectl device copy from`.
//

import XCTest

final class WrapStoryTapTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    func testTapsGoForwardAndBack() {
        let app = XCUIApplication()
        app.launchArguments = ["NoFeedOpenWrap", "NoFeedFrameMonitor", "NoFeedSeedDemoHistory",
                               "NoFeedUITestSkipOnboarding", "NoFeedUITestBypassScreenTime"]
        app.launch()
        sleep(5) // the Wrap opens 2 s after launch; give Screen Time a moment

        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.6))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.6))

        func shot(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        shot("01-card1")
        right.tap(); usleep(1_500_000); shot("02-after-right")      // → 2
        right.tap(); usleep(1_500_000); shot("03-after-right")      // → 3
        left.tap(); usleep(1_500_000); shot("04-after-left")        // → 2
        left.tap(); usleep(1_500_000); shot("05-after-left")        // → 1
        for _ in 0..<4 { right.tap(); usleep(700_000) }             // → 5
        shot("06-after-4-rights")
        right.press(forDuration: 2.0); shot("07-after-hold")        // held: stays on 5
        left.tap(); usleep(1_500_000); shot("08-after-left")        // → 4
        for _ in 0..<4 { right.tap(); usleep(700_000) }             // → 8
        usleep(1_500_000); shot("09-card8")
        right.tap(); usleep(2_500_000); shot("10-card9")            // → 9 (summary)
        let close = app.buttons["Close"]
        if close.exists { close.tap() }
        usleep(1_500_000); shot("11-closed")
        XCTAssertFalse(app.buttons["Close"].exists, "the X should close the Story")
    }

    /// Holding pauses and never moves the card, wherever the finger is.
    @MainActor
    func testHoldPauses() {
        let app = XCUIApplication()
        app.launchArguments = ["NoFeedOpenWrap", "NoFeedFrameMonitor", "NoFeedSeedDemoHistory",
                               "NoFeedUITestSkipOnboarding", "NoFeedUITestBypassScreenTime"]
        app.launch()
        sleep(4)
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.6))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.6))
        right.press(forDuration: 2.5)
        usleep(500_000)
        left.press(forDuration: 2.5)
        usleep(500_000)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
