//
//  WrapAnnouncement.swift
//  NoFeed
//
//  "Your 2026 Wrapped is here. Tap to view." Once a year, to everyone who has
//  notifications on.
//
//  NoFeed has no server, so this is a local notification the app schedules for
//  itself the first time it runs in the Wrap season (on opening, or in a
//  background refresh). It goes out at 7 pm, the evening slot people look back
//  in, never twice in a year, and is called off if the Wrap is opened first:
//  announcing something someone has already watched is noise.
//
//  It never asks for notification permission. Someone who said no, or was never
//  asked, simply finds the Wrap on Home.
//

import Foundation
import UserNotifications

enum WrapAnnouncement {
    static let kind = "yearWrap"
    static let hour = 19

    static func requestID(_ year: Int) -> String { "nofeed.year.wrap.\(year)" }
    private static func doneKey(_ year: Int) -> String { "yearWrap.announced.\(year)" }

    /// When to announce, seen from `now`: the next 7 pm at least half an hour
    /// away, so someone opening the app at 6:50 isn't told about a Wrap they're
    /// looking at. Nil once that would fall after the Home card's season.
    static func fireDate(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard WrapSeason.showsOnHome(now, calendar: calendar) else { return nil }
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = 0
        guard var date = calendar.nextDate(after: now, matching: comps, matchingPolicy: .nextTime) else { return nil }
        if date.timeIntervalSince(now) < 30 * 60,
           let later = calendar.date(byAdding: .day, value: 1, to: date) {
            date = later
        }
        return WrapSeason.showsOnHome(date, calendar: calendar) ? date : nil
    }

    /// Schedules this season's announcement if it hasn't been. Safe to call on
    /// every foreground and background refresh.
    static func arm(now: Date = Date(), defaults: UserDefaults = .standard) {
        let year = WrapSeason.year(for: now)
        guard !defaults.bool(forKey: doneKey(year)), var date = fireDate(now: now) else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("NoFeedWrapAnnounceNow") { date = now.addingTimeInterval(5) }
        #endif
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            // Not marked done without permission: if they turn notifications on
            // later in the season, the next refresh still announces it.
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Your \(String(year)) Wrapped is here")
            content.body = String(localized: "Your year in focus and your top 5 apps, as a Story. Tap to view.")
            content.sound = .default
            content.userInfo = ["kind": kind]
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: requestID(year), content: content, trigger: trigger)) { error in
                if error == nil { defaults.set(true, forKey: doneKey(year)) }
            }
        }
    }

    /// The Wrap was opened: nothing left to announce this season.
    static func wrapOpened(year: Int, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: doneKey(year))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestID(year)])
    }
}
