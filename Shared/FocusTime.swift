//
//  FocusTime.swift
//  NoFeed (shared: app, widget, watch)
//
//  The one way NoFeed writes an amount of focus time: "6 min", "1 hr 25 min",
//  "7 hr", in the phone's language (Foundation's duration formatting, so
//  every language gets its own units for free).
//
//  Before this there were four: "0.1 hours", "1h 25m", "1h" (which dropped
//  the minutes) and "245 min today" (which never became hours). Use this for
//  every total; a single session's length is fine as a plain "25 min".
//

import SwiftUI

enum FocusTime {
    /// "6 min", "1 hr 25 min", "7 hr", "0 min". Never a decimal of an hour.
    static func text(_ minutes: Int, width: Duration.UnitsFormatStyle.UnitWidth = .abbreviated) -> String {
        guard minutes > 0 else {
            return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: width))
        }
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: width, zeroValueUnits: .hide))
            // "1 hr, 25 min" reads as a list; one amount wants no comma.
            .replacingOccurrences(of: ", ", with: " ")
    }

    /// `text`, with its digits in one font and its words in another, for the
    /// big totals ("5 hrs 22 min" with the numbers large).
    static func styled(_ minutes: Int, number: Font, unit: Font, color: Color) -> Text {
        var result = Text(verbatim: "")
        var run = ""
        var runIsDigits = false
        func flush() {
            guard !run.isEmpty else { return }
            result = result + Text(verbatim: run).font(runIsDigits ? number : unit).foregroundColor(color)
            run = ""
        }
        for character in text(minutes) {
            let isDigit = character.isNumber
            if isDigit != runIsDigits { flush(); runIsDigits = isDigit }
            run.append(character)
        }
        flush()
        return result
    }
}
