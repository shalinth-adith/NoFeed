//
//  WrapAnnouncement.swift
//  NoFeed
//
//  "Your 2026 Wrapped is here. Tap to view." At 1 pm and 7 pm every day of the
//  Wrap season (20 December to 30 January) until the Story is opened, and
//  never again once it has been.
//
//  NoFeed has no server, so these are local notifications the app schedules
//  for itself. iOS holds at most 64 pending notifications per app and the
//  season has more slots than that, so only the next week is kept scheduled,
//  topped up on every foreground and background refresh. Someone who stops
//  opening the app entirely gets a week of reminders, then silence, which is
//  the right outcome anyway.
//
//  It never asks for notification permission. Someone who said no, or was never
//  asked, simply finds the Wrap on Home.
//

import Foundation
import UserNotifications

enum WrapAnnouncement {
    static let kind = "yearWrap"
    /// 1 pm and 7 pm: a lunch break and the evening, when people look back.
    static let hours = [13, 19]
    /// A week of reminders, well inside iOS's 64 and leaving room for the
    /// app's other notifications.
    static let scheduledAhead = 14

    private static let idPrefix = "nofeed.year.wrap."
    private static func openedKey(_ year: Int) -> String { "yearWrap.opened.\(year)" }

    static func requestID(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        return idPrefix + String(format: "%04d%02d%02d%02d", parts.year ?? 0, parts.month ?? 0,
                                 parts.day ?? 0, parts.hour ?? 0)
    }

    /// The reminder times still to come, seen from `now`: 1 pm and 7 pm each
    /// day, at least half an hour away (someone opening the app at 6:50 is not
    /// told about a Wrap they're looking at), and only within the season.
    static func fireDates(now: Date = Date(), calendar: Calendar = .current,
                          limit: Int = scheduledAhead) -> [Date] {
        guard WrapSeason.showsOnHome(now, calendar: calendar) else { return [] }
        var dates: [Date] = []
        var day = calendar.startOfDay(for: now)
        while dates.count < limit, WrapSeason.showsOnHome(day, calendar: calendar) {
            for hour in hours {
                guard let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                      date.timeIntervalSince(now) >= 30 * 60, dates.count < limit else { continue }
                dates.append(date)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return dates
    }

    /// The words rotate so twice a day doesn't read as the same nag. The first
    /// one of the season announces; later ones say it's still there.
    static func content(year: Int, ordinal: Int) -> (title: String, body: String) {
        let next = String(year + 1)
        let year = String(year)
        switch ordinal % 3 {
        case 0:
            return (String(localized: "Your \(year) Wrapped is here"),
                    String(localized: "Your year in focus and your top 5 apps, as a Story. Tap to view."))
        case 1:
            return (String(localized: "Your \(year) Wrapped is waiting"),
                    String(localized: "About a minute, with music. Tap to view."))
        default:
            return (String(localized: "Your \(year), in a minute"),
                    String(localized: "See where your hours went, and what \(next) could look like. Tap to view."))
        }
    }

    /// Keeps the next week of reminders scheduled. Safe to call on every
    /// foreground and background refresh: the slots are named by their date and
    /// hour, so re-adding one replaces it rather than doubling it.
    static func arm(now: Date = Date(), defaults: UserDefaults = .standard) {
        let year = WrapSeason.year(for: now)
        guard !defaults.bool(forKey: openedKey(year)) else { return }
        var dates = fireDates(now: now)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("NoFeedWrapAnnounceNow") {
            dates.insert(now.addingTimeInterval(5), at: 0)
        }
        #endif
        guard !dates.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
            // Counted from the season's first slot, so the words carry on across
            // launches instead of restarting at "is here" every time.
            let calendar = Calendar.current
            let opening = calendar.date(from: DateComponents(year: year, month: 12, day: 20)) ?? now
            for date in dates {
                let days = calendar.dateComponents([.day], from: opening, to: date).day ?? 0
                let slot = hours.firstIndex(of: calendar.component(.hour, from: date)) ?? 0
                let words = content(year: year, ordinal: max(0, days) * hours.count + slot)
                let message = UNMutableNotificationContent()
                message.title = words.title
                message.body = words.body
                message.sound = .default
                message.userInfo = ["kind": kind]
                message.threadIdentifier = idPrefix + String(year)
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                center.add(UNNotificationRequest(identifier: requestID(for: date), content: message, trigger: trigger))
            }
        }
    }

    /// The Story was opened: no more reminders this season, and the ones
    /// already on the Lock Screen go too.
    static func wrapOpened(year: Int, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: openedKey(year))
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(
                withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) })
        }
        center.getDeliveredNotifications { delivered in
            center.removeDeliveredNotifications(
                withIdentifiers: delivered.map(\.request.identifier).filter { $0.hasPrefix(idPrefix) })
        }
    }
}
