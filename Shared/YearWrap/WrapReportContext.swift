//
//  WrapReportContext.swift
//  NoFeed (shared: app + NoFeedReport)
//
//  The name the app asks for and the extension answers to. One definition, so
//  the two can never disagree: a mismatched context shows a blank view, silently.
//

import DeviceActivity
import SwiftUI

extension DeviceActivityReport.Context {
    /// Cards 2–9, all of them, in one view that stays up for the whole Story.
    ///
    /// Not one view per card. That was the first design, and on an iPhone it
    /// broke after three or four cards: every card created a fresh Screen Time
    /// view (and a fresh request to the extension), and once a few had come and
    /// gone iOS stopped drawing new ones, silently, with no crash. Any card drew
    /// fine when it was among the first few opened. One view, switched from the
    /// inside, never asks again.
    static let yearWrapStory = Self("NoFeed Year Wrap story")
}

/// Which card the app's Story is on, so the extension's one view can show it.
/// Written by the app on every card change; read by the extension about ten
/// times a second. `page` goes up on every change, replays included, so a card
/// shown again starts its animation again.
enum WrapNowPlaying {
    private static let cardKey = "yearWrap.now.card"
    private static let pageKey = "yearWrap.now.page"

    static func write(card: Int, page: Int, defaults: UserDefaults) {
        defaults.set(card, forKey: cardKey)
        defaults.set(page, forKey: pageKey)
    }

    static func read(_ defaults: UserDefaults) -> (card: Int, page: Int) {
        (defaults.integer(forKey: cardKey), defaults.integer(forKey: pageKey))
    }
}

extension DeviceActivityFilter {
    /// Every day of `year` iOS still has, on this iPhone.
    static func yearWrap(_ year: Int, now: Date = Date()) -> DeviceActivityFilter {
        DeviceActivityFilter(segment: .daily(during: WrapSeason.interval(for: year, now: now)),
                             users: .all,
                             devices: .init([.iPhone]))
    }
}
