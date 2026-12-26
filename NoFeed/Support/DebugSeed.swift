//
//  DebugSeed.swift
//  NoFeed
//
//  DEBUG-only launch hooks that make the screens which need *state* possible to
//  look at on a Simulator.
//
//  Three of the Quiet comp's screens cannot be reached there under their own
//  power. 03 (App paused) is drawn by iOS from inside the shield extension and
//  needs a Screen Time shield, which Simulator will not grant. 05 (Insights)
//  needs a week of completed sessions. 04 / 04b need a session that has run and
//  finished. Without a way in, the only screens anyone ever sees while building
//  are the empty ones.
//
//  Everything here is gated twice: the file is compiled out of Release entirely,
//  and each hook is inert unless its launch argument is passed. Nothing writes
//  to Core Data unless asked.
//
//  Every seeded row carries the `demoMarker` in its note, so the rows say on
//  screen that they are demo data and the seeder can recognise its own work.
//

#if DEBUG

import CoreData
import DeviceActivity
import Foundation

enum DebugSeed {

    /// Prefixed onto every seeded note. Visible on screen on purpose: a history
    /// row that looks exactly like real history is how fake data gets mistaken
    /// for a bug report.
    static let demoMarker = "Demo"

    // MARK: - Launch arguments

    /// `NoFeedPreviewShield Instagram` — stand screen 03 up as the app's root.
    ///
    /// No leading dash: NSUserDefaults parses `-key value` pairs out of the
    /// argument list, so a lone `-flag` corrupts the defaults around it.
    static var shieldPreviewSubject: String? {
        argument(after: "NoFeedPreviewShield")
    }

    /// `NoFeedPreviewBlockScreen Instagram` — stand screen 03 (the block screen)
    /// up as the app's root. iOS draws the real one and Simulator cannot raise
    /// a shield at all, so this is the only way to look at it while building.
    static var blockScreenPreviewSubject: String? {
        argument(after: "NoFeedPreviewBlockScreen")
    }

    /// `NoFeedPreviewYearWrap` — open the Year End Wrap as the app's root, with
    /// demo Screen Time for cards 2–9. Simulator has no Screen Time, so the real
    /// report extension draws nothing there.
    static var wantsYearWrapPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedPreviewYearWrap")
    }

    /// `NoFeedPreviewWrapDays 18` — with the Wrap preview, card 1 as if the user
    /// had finished sessions on that many days, to see each tier's wording.
    static var wrapPreviewFocus: WrapFocusYear? {
        guard let value = argument(after: "NoFeedPreviewWrapDays"), let days = Int(value) else { return nil }
        let year = WrapSeason.year(for: Date())
        return WrapFocusYear(year: year, daysShowedUp: days, focusMinutes: days * 42,
                             sessionsFinished: days * 2, blockedOpens: days == 0 ? 23 : days * 9,
                             longestSessionMinutes: days > 0 ? 90 : 0, bestStreak: min(days, max(1, days / 7)),
                             topProfile: days > 0 ? "Work" : nil, accentHex: WrapPalette.defaultTone)
    }

    /// Five apps over 24 recorded days, for the Wrap preview only. Named after
    /// the apps people actually block, so the cards read the way they will on a
    /// real phone; the footnote on every card says the hours are estimates.
    static func demoWrapScreenTime(year: Int) -> WrapScreenTime {
        let apps: [(String, Double, Int)] = [("Instagram", 52, 21), ("YouTube", 41, 8), ("TikTok", 33, 14),
                                             ("WhatsApp", 24, 26), ("X", 15, 9)]
        return WrapScreenTime(
            year: year,
            topApps: apps.map { WrapApp(id: $0.0, name: $0.0, tokenData: nil,
                                        measuredMinutes: $0.1 * 24, measuredPickups: $0.2 * 24) },
            measuredDays: 24,
            daysInYear: WrapSeason.daysIn(year))
    }

    /// The value following `flag`, defaulting to "Instagram".
    private static func argument(after flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag) else { return nil }
        let next = arguments.index(after: index)
        guard next < arguments.count else { return "Instagram" }
        let value = arguments[next]
        return value.hasPrefix("-") ? "Instagram" : value
    }

    /// `NoFeedSeedDemoHistory` — fill this calendar week with focus sessions so
    /// Insights renders its populated state instead of its first-run state.
    /// `NoFeedSeedDemoSchedule` — one Mon–Fri 9:00–11:00 schedule for the
    /// first profile, for the App Store Schedules screenshot. Only seeds into an
    /// empty list, so pair it with `NoFeedUITestResetSchedules`.
    static var wantsDemoSchedule: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedSeedDemoSchedule")
    }

    static var wantsPlainNotes: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedSeedPlainNotes")
    }

    static var wantsDemoHistory: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedSeedDemoHistory")
    }

    /// `NoFeedSeedManyProfiles` — add enough profiles that Home's switcher row
    /// stops fitting and has to scroll.
    ///
    /// The row spreads to fill the width while the names fit and overflows once
    /// they don't (`QuietSpreadRow`). The second half of that is unreachable on
    /// a default install, which ships four short names — so without this the
    /// only way to see the scrolling state is to sit and create profiles by
    /// hand, which nobody does, which is how that state goes unlooked-at.
    static var wantsManyProfiles: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedSeedManyProfiles")
    }

    /// The block screen quotes a running session ("Back at 7:43 · 16 minutes")
    /// and goes quiet when there isn't one. Previewing it against an empty App
    /// Group would therefore show the screen with its last line missing — the
    /// one line the person standing in front of it is waiting to read. So the
    /// preview puts a session there first.
    ///
    /// Sixteen minutes because that is what the comp shows.
    static func primeShieldPreviewSession() {
        guard shieldPreviewSubject != nil || blockScreenPreviewSubject != nil else { return }
        let endsAt = Date().addingTimeInterval(16 * 60)
        ActiveSessionInfo.set(profileName: "Work", endsAt: endsAt)
        // `NoFeedPreviewClock 9:24` makes the screen quote a 9:24 start
        // ("Opens at 9:40 AM") whatever the time of capture.
        if let raw = argument(after: "NoFeedPreviewClock") {
            let parts = raw.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2,
               let target = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) {
                // Measured from the end time itself, so it lands on the minute.
                ShieldMessage.previewClockShift = target.addingTimeInterval(16 * 60).timeIntervalSince(endsAt)
            }
        }
    }

    /// Drop any persisted session so the app launches idle.
    ///
    /// A running session now covers the whole app (see `RootView`), so one left
    /// behind by an earlier UI test is restored on the next launch and sits over
    /// the tab bar, failing everything that follows. Ending a session through
    /// the UI is a deliberate hold — slow and easy to miss — so tests that start
    /// one ask for a clean slate instead.
    static func clearSessionIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestResetSession")
        else { return }
        FocusSessionStore.clear()
        ActiveSessionInfo.clear()
        LockedSession.release()
    }

    /// Every recorded session gone, so Insights shows its first-run state.
    /// `testInsightsFirstRunScreen` asks for this; nothing else should.
    @MainActor
    static func clearHistoryIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestResetHistory")
        else { return }
        let request = FocusSession.fetchRequest()
        for session in (try? context.fetch(request)) ?? [] {
            context.delete(session)
        }
        try? context.save()
    }

    /// UI tests that bypass Screen Time are not about the notifications
    /// prompt either; the rationale alert before it would sit over every
    /// "Begin focus" tap.
    static func skipNotificationRationaleIfTesting() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestBypassScreenTime")
        else { return }
        AppGroup.defaults.set(true, forKey: "didExplainNotifications")
    }

    /// The opposite: a test that is not about onboarding skips it, whatever
    /// an earlier test left behind.
    static func completeOnboardingIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestSkipOnboarding")
        else { return }
        AppGroup.defaults.set(true, forKey: "hasCompletedOnboarding")
    }

    /// Raise the storage-failure banner without breaking a real store.
    static func simulateStoreFailureIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestSimulateStoreFailure")
        else { return }
        struct Simulated: LocalizedError { var errorDescription: String? { "Simulated failure" } }
        StoreHealth.shared.storeUnavailable(Simulated())
    }

    /// Show onboarding again on this launch, so a review can look at it
    /// without erasing the simulator.
    static func resetOnboardingIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestResetOnboarding")
        else { return }
        AppGroup.defaults.set(false, forKey: "hasCompletedOnboarding")
    }

    static var wantsProfileReset: Bool {
        ProcessInfo.processInfo.arguments.contains("NoFeedUITestResetProfiles")
    }

    /// Every schedule gone. `testScheduleEditorScreens` creates one and then
    /// deliberately collides with it; a leftover from an earlier run collides
    /// one step too early. Simulator never registers DeviceActivity, so
    /// deleting the rows is the whole teardown.
    @MainActor
    static func clearSchedulesIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestResetSchedules")
        else { return }
        let request = FocusSchedule.fetchRequest()
        for schedule in (try? context.fetch(request)) ?? [] {
            context.delete(schedule)
        }
        try? context.save()
    }

    // MARK: - Seeding

    /// Four more profiles, so Home's switcher has eight names and must scroll.
    ///
    /// Idempotent, like the history seed: names carry the `demoMarker` so a
    /// relaunch inside one test does not keep adding to the row.
    @MainActor
    static func seedManyProfilesIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard wantsManyProfiles else { return }

        let request = FocusProfile.fetchRequest()
        request.predicate = NSPredicate(format: "name BEGINSWITH %@", demoMarker)
        request.fetchLimit = 1
        guard ((try? context.count(for: request)) ?? 0) == 0 else { return }

        let existing = (try? context.count(for: FocusProfile.fetchRequest())) ?? 0
        let plan = [("Reading", "D6A85C", 45), ("Writing", "7C93E8", 90),
                    ("Practice", "7FBE9A", 30), ("Wind down", "9B8AD6", 20)]

        for (index, entry) in plan.enumerated() {
            let profile = FocusProfile(context: context)
            profile.id = UUID()
            profile.name = "\(demoMarker) \(entry.0)"
            profile.accentHex = entry.1
            profile.focusMinutes = Int16(entry.2)
            profile.breakMinutes = 5
            profile.sortIndex = Int16(existing + index)
        }

        try? context.save()
    }

    /// A week of completed sessions shaped like the comp's chart: a clear best
    /// day, a couple of thin ones, and today part-way up.
    ///
    /// Idempotent — re-running against an already-seeded store does nothing, so
    /// a relaunch inside one test does not double the totals.
    @MainActor
    static func seedDemoHistoryIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard wantsDemoHistory, !isSeeded(in: context) else { return }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start
        else { return }

        // dayOffset, minutes, profile, what it was. Days after today are left
        // out — a chart with the future already filled in is one nobody believes.
        let plan: [(Int, Int, String, String)] = [
            (0, 56,  "Work",  "Inbox"),
            (1, 80,  "Study", "Reading"),
            (2, 43,  "Gym",   "Workout"),
            (3, 110, "Work",  "Deep focus"),
            (4, 93,  "Work",  "Deep focus"),
            (5, 33,  "Study", "Notes"),
            (6, 17,  "Sleep", "Wind down")
        ]

        let todayOffset = calendar.dateComponents([.day], from: weekStart, to: today).day ?? 0

        for (offset, minutes, profile, what) in plan where offset <= todayOffset {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart),
                  let started = calendar.date(byAdding: .hour, value: 9, to: day),
                  let ended = calendar.date(byAdding: .minute, value: minutes, to: started)
            else { continue }

            let session = FocusSession(context: context)
            session.id = UUID()
            session.profileName = profile
            session.plannedMinutes = Int16(minutes)
            session.completedMinutes = Int16(minutes)
            session.kind = "focus"
            session.wasCompleted = true
            session.endedEarly = false
            session.startedAt = started
            session.endedAt = ended
            // `NoFeedSeedPlainNotes` drops the marker for App Store screenshots.
            // Those runs pair it with `NoFeedUITestResetHistory`, so the
            // idempotence check that reads the marker is never needed.
            session.note = wantsPlainNotes ? what : "\(demoMarker) · \(what)"
            // Mostly focused, so "What works for you" has something to say,
            // with a couple of the other answers so the rows are not uniform.
            session.reflection = offset % 4 == 3 ? .distracted
                               : offset % 5 == 2 ? .interrupted
                               : .focused
        }

        // Blocked-attempt counts, so a demo week can actually show the sentence
        // the weekly recap is built around ("you reached for a blocked app N
        // times, and stopped every time"). Without these the seeded week reports
        // "Nothing pulled at you this week", which is the one branch of the recap
        // that does not demonstrate anything.
        //
        // Uneven on purpose — a flat count across seven days looks generated,
        // which it is. Guarded by the same `isSeeded` check above, so relaunching
        // into an already-seeded store does not double them.
        // Spaced seven minutes apart, not stacked on one timestamp:
        // `recordAttempt` drops repeats inside a 1.5s window (iOS asks for the
        // shield configuration more than once per app open, and without that
        // guard a single glance would count three times). Seeding them all at
        // 11:00 therefore records exactly one per day — which is how this fixture
        // first produced "4 distractions" for a week meant to have seventeen.
        let attemptsPerDay = [3, 5, 2, 7, 4, 1, 1]
        for (offset, count) in attemptsPerDay.enumerated() where offset <= todayOffset {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { continue }
            for i in 0..<count {
                guard let at = calendar.date(byAdding: .minute, value: 11 * 60 + i * 7, to: day)
                else { continue }
                DistractionLog.recordAttempt(on: at)
            }
        }

        try? context.save()
    }

    /// `NoFeedSeedGardenWeek 1,2,4` — add that many extra 5-minute sessions to
    /// each past day of this week, in order from the week's first day, so the
    /// Moon Garden shows its stages (a plant's stage is its day's session
    /// count). For App Store art; pairs with `NoFeedSeedDemoHistory`, which
    /// gives each day one. Each day keeps its demo profile's tone.
    @MainActor
    static func seedGardenWeekIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard let raw = argument(after: "NoFeedSeedGardenWeek") else { return }
        let extras = raw.split(separator: ",").compactMap { Int($0) }
        let calendar = Calendar.current
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return }
        let profiles = ["Work", "Study", "Gym", "Work", "Work", "Study", "Sleep"]
        for (offset, count) in extras.enumerated() where count > 0 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart),
                  day < calendar.startOfDay(for: Date()) else { continue }
            for i in 0..<count {
                let started = day.addingTimeInterval(TimeInterval(14 * 3600 + i * 900))
                let session = FocusSession(context: context)
                session.id = UUID()
                session.profileName = profiles[offset % profiles.count]
                session.plannedMinutes = 5
                session.completedMinutes = 5
                session.kind = "focus"
                session.wasCompleted = true
                session.endedEarly = false
                session.startedAt = started
                session.endedAt = started.addingTimeInterval(5 * 60)
                session.note = wantsPlainNotes ? "Short focus" : "\(demoMarker) · Garden"
            }
        }
        try? context.save()
        WidgetRefresh.sessionChanged(history: SessionHistory(context: context))
        print("[NoFeed] DebugSeed.seedGardenWeek: \(extras)")
    }

    /// `NoFeedShowCapacityBanner` — raise the "too many schedules and limits"
    /// banner. The Simulator runs no DeviceActivity, so iOS can never refuse
    /// a registration there; this is the only way to see the banner.
    @MainActor
    static func showCapacityBannerIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("NoFeedShowCapacityBanner") else { return }
        MonitoringCapacity.shared.report(DeviceActivityCenter.MonitoringError.excessiveActivities)
    }

    /// `NoFeedGrowGardenToday 2` — record that many finished 5-minute Work
    /// sessions today, then refresh the widgets exactly as a real session
    /// does. Simulator cannot run a real session (no Screen Time), and the
    /// Moon Garden grows by sessions per day, so this is how to watch the
    /// Home Screen widget grow, one launch at a time. Adds on every launch.
    @MainActor
    static func growGardenTodayIfRequested(
        context: NSManagedObjectContext = PersistenceController.shared.container.viewContext
    ) {
        guard let raw = argument(after: "NoFeedGrowGardenToday"), let count = Int(raw), count > 0 else { return }
        let now = Date()
        for i in 0..<count {
            let ended = now.addingTimeInterval(Double(-i) * 60)
            let session = FocusSession(context: context)
            session.id = UUID()
            session.profileName = "Work"
            session.plannedMinutes = 5
            session.completedMinutes = 5
            session.kind = "focus"
            session.wasCompleted = true
            session.endedEarly = false
            session.startedAt = ended.addingTimeInterval(-5 * 60)
            session.endedAt = ended
            session.note = wantsPlainNotes ? "Garden" : "\(demoMarker) · Garden"
        }
        try? context.save()
        WidgetRefresh.sessionChanged(history: SessionHistory(context: context))
        print("[NoFeed] DebugSeed.growGardenToday: added \(count) sessions")
    }

    private static func isSeeded(in context: NSManagedObjectContext) -> Bool {
        let request = FocusSession.fetchRequest()
        request.predicate = NSPredicate(format: "note BEGINSWITH %@", demoMarker)
        request.fetchLimit = 1
        return ((try? context.count(for: request)) ?? 0) > 0
    }
}

#endif
