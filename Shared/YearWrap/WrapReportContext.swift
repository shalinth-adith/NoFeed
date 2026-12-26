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
    /// One context per Screen Time card, so the app's player can ask for card
    /// `index` (1–8, i.e. cards 2–9) by name. The extension answers all eight.
    static func yearWrapCard(_ index: Int) -> Self { Self("NoFeed Year Wrap card \(index + 1)") }

    static let yearWrapCards = (1...8).map(yearWrapCard)
}

extension DeviceActivityFilter {
    /// Every day of `year` iOS still has, on this iPhone.
    static func yearWrap(_ year: Int, now: Date = Date()) -> DeviceActivityFilter {
        DeviceActivityFilter(segment: .daily(during: WrapSeason.interval(for: year, now: now)),
                             users: .all,
                             devices: .init([.iPhone]))
    }
}
