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
    static let yearWrap = Self("NoFeed Year Wrap")
}

extension DeviceActivityFilter {
    /// Every day of `year` iOS still has, on this iPhone.
    static func yearWrap(_ year: Int, now: Date = Date()) -> DeviceActivityFilter {
        DeviceActivityFilter(segment: .daily(during: WrapSeason.interval(for: year, now: now)),
                             users: .all,
                             devices: .init([.iPhone]))
    }
}
