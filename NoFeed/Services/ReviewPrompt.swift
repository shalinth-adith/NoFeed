//
//  ReviewPrompt.swift
//  NoFeed
//
//  Decides when to ask for an App Store rating. Always after a *completed*
//  focus session: the summary is the one screen where the user has just
//  received something rather than been interrupted, and never right after
//  install, when there is nothing yet to rate.
//
//  The schedule:
//
//    · the first ask on the third completed session — the smallest number that
//      proves the app did its job more than once;
//    · after that, at most once per new app version, and only once at least
//      ten more sessions and ninety days have passed since the last ask;
//    · three asks in the life of the install, then never again;
//    · never again once the person has opened the review page themselves from
//      "Rate NoFeed" in Settings.
//
//  Every gap after an ask is ninety days at the least, so "Not Now" is always
//  respected for far longer than a day or two. iOS does not tell the app
//  whether the sheet was rated or dismissed, so opening the review page is the
//  one sure sign of "I have rated", and it stops the asking for good.
//
//  Every ask is Apple's own sheet (`requestReview`), which always has "Not
//  Now", and iOS applies its own cap on top (three a year, none in TestFlight).
//  App Review does not allow a custom rating prompt, and a rating that is
//  optional is the only kind worth having. Anyone who wants to rate sooner can
//  use "Rate NoFeed" in Settings, which opens the App Store directly.
//
//  The decision is kept apart from the request itself so it can be tested
//  without StoreKit. `SessionSummaryView` calls `recordCompletedSession()` and
//  only then asks the system.
//

import Foundation

enum ReviewPrompt {
    /// Completed sessions needed before the first request.
    static let sessionsBeforeRequest = 3
    /// Completed sessions between one request and the next.
    static let sessionsBetweenRequests = 10
    /// Days between one request and the next.
    static let daysBetweenRequests = 90
    /// Requests in the life of the install.
    static let maximumRequests = 3

    /// The App Store page's "write a review" link, for the Settings row.
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6781226387?action=write-review")!

    private static let countKey = "reviewPromptCompletedSessions"
    /// Written by the first version of this file, which asked once only.
    /// Read as "one request made, version and date unknown".
    private static let requestedKey = "reviewPromptRequested"
    private static let timesKey = "reviewPromptTimesRequested"
    private static let lastCountKey = "reviewPromptLastRequestSessions"
    private static let lastDateKey = "reviewPromptLastRequestDate"
    private static let lastVersionKey = "reviewPromptLastRequestVersion"
    private static let openedReviewKey = "reviewPromptOpenedReviewPage"

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    /// Records one more completed session. Returns `true` when this is the
    /// session to ask on.
    static func recordCompletedSession(version: String = currentVersion,
                                       now: Date = Date(),
                                       defaults: UserDefaults = AppGroup.defaults) -> Bool {
        let count = defaults.integer(forKey: countKey) + 1
        defaults.set(count, forKey: countKey)

        guard !defaults.bool(forKey: openedReviewKey) else { return false }
        let times = timesRequested(defaults: defaults)
        guard times < maximumRequests else { return false }

        if times == 0 {
            guard count >= sessionsBeforeRequest else { return false }
        } else {
            // The old one-shot build kept no count for its ask, but it always
            // asked on the third session, so that is where the gap starts.
            let lastCount = defaults.object(forKey: lastCountKey) == nil
                ? sessionsBeforeRequest : defaults.integer(forKey: lastCountKey)
            guard defaults.string(forKey: lastVersionKey) != version,
                  count - lastCount >= sessionsBetweenRequests else { return false }
            // An ask made by the old one-shot build has no date; the session
            // and version rules are enough to space that one out.
            let last = defaults.double(forKey: lastDateKey)
            if last > 0 {
                let days = now.timeIntervalSince(Date(timeIntervalSinceReferenceDate: last)) / 86_400
                guard days >= Double(daysBetweenRequests) else { return false }
            }
        }

        defaults.set(times + 1, forKey: timesKey)
        defaults.set(count, forKey: lastCountKey)
        defaults.set(now.timeIntervalSinceReferenceDate, forKey: lastDateKey)
        defaults.set(version, forKey: lastVersionKey)
        defaults.set(true, forKey: requestedKey)
        return true
    }

    /// The person opened the App Store review page from Settings. They have
    /// rated, or chosen not to; either way, the app stops asking.
    static func recordOpenedReviewPage(defaults: UserDefaults = AppGroup.defaults) {
        defaults.set(true, forKey: openedReviewKey)
    }

    static func timesRequested(defaults: UserDefaults = AppGroup.defaults) -> Int {
        max(defaults.integer(forKey: timesKey), defaults.bool(forKey: requestedKey) ? 1 : 0)
    }

    /// Whether a request has been made on this install.
    static func hasRequested(defaults: UserDefaults = AppGroup.defaults) -> Bool {
        timesRequested(defaults: defaults) > 0
    }

    /// Forget everything. Only used by tests.
    static func reset(defaults: UserDefaults = AppGroup.defaults) {
        for key in [countKey, requestedKey, timesKey, lastCountKey, lastDateKey, lastVersionKey, openedReviewKey] {
            defaults.removeObject(forKey: key)
        }
    }
}
