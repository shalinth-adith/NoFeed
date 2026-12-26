//
//  NoFeedApp.swift
//  NoFeed
//
//  Composition root. Creates the shared @Observable controllers once and
//  injects them into the environment. Refreshes the active session's countdown
//  whenever the app returns to the foreground (drift-free resync).
//

import SwiftUI

/// The app's long-lived stores, each created exactly once.
///
/// `@State` may evaluate its initial value more than once, and a copy of the
/// App struct taken before SwiftUI installs its storage (the Watch handlers
/// set up in `init`) evaluates it on every read. With the initializers
/// written inline, every Watch push built a fresh `FocusSessionController`,
/// whose `init` re-pointed `FocusSessionController.current` and the Live
/// Activity handler at an object freed a moment later: the Watch saw "idle"
/// mid-session and the Live Activity buttons stopped working. Pointing each
/// `@State` at one static instance makes every evaluation the same object.
@MainActor
enum AppStores {
    static let authorization = AuthorizationService()
    static let profiles = ProfileStore()
    static let schedules = ScheduleStore()
    static let session = FocusSessionController()
    static let analytics = AnalyticsService()
    static let achievements = AchievementService()
    static let challenges = ChallengeService()
    static let limits = LimitStore()
}

@main
struct NoFeedApp: App {
    @State private var authorization = AppStores.authorization
    @State private var profiles = AppStores.profiles
    @State private var schedules = AppStores.schedules
    @State private var session = AppStores.session
    @State private var analytics = AppStores.analytics
    @State private var achievements = AppStores.achievements
    @State private var challenges = AppStores.challenges
    @State private var limits = AppStores.limits

    @Environment(\.scenePhase) private var scenePhase

    init() {
        BackgroundRefresh.register()
        // Install the notification delegate before anything schedules or
        // delivers — otherwise foreground notifications are silently dropped.
        NotificationService.shared.activate()
        // Before the first frame: a background relaunch for "arrived at a
        // saved place" has to find the region listener running again. Does
        // nothing (and asks for nothing) until a place has been saved.
        MainActor.assumeIsolated {
            PlaceTriggers.shared.start()
            // A friend's SharePlay invitation can arrive at any time.
            FocusTogether.shared.startListening()
            // The Watch can ask to start or end a session while NoFeed is in
            // the background; the link has to be up to hear it, and so do the
            // handlers. They used to be set in the root view's `.task`, but a
            // Watch message wakes NoFeed in the background with no scene, so
            // no view ever ran and the command was dropped without a word.
            // The stores are reference types created with this struct, so a
            // copy of it reaches the same instances the views will use.
            let app = self
            WatchLink.shared.currentState = { app.watchState() }
            WatchLink.shared.perform = { command in app.performWatchCommand(command) }
            WatchLink.shared.activate()
        }
        #if DEBUG
        // Before anything reads it — `FocusSessionController.restoreIfNeeded`
        // runs on the first `.active` and would bring a test's leftover session
        // straight back.
        DebugSeed.clearSessionIfRequested()
        DebugSeed.resetOnboardingIfRequested()
        DebugSeed.completeOnboardingIfRequested()
        DebugSeed.simulateStoreFailureIfRequested()
        DebugSeed.skipNotificationRationaleIfTesting()
        MainActor.assumeIsolated {
            DebugSeed.clearHistoryIfRequested()
            DebugSeed.clearSchedulesIfRequested()
            DebugSeed.seedDemoHistoryIfRequested()
            DebugSeed.seedGardenWeekIfRequested()
            DebugSeed.growGardenTodayIfRequested()
            DebugSeed.showCapacityBannerIfRequested()
            DebugSeed.seedManyProfilesIfRequested()
            // Stored-property initializers run before this body, so `profiles`
            // has already fetched by the time the seed inserts anything. The
            // history seed doesn't care — Insights queries on demand — but the
            // profile list is held in memory and would simply not show them.
            profiles.fetch()
            if DebugSeed.wantsProfileReset { profiles.resetToDefaultsForUITests() }
            // Same reason for the schedule list after a UI-test reset.
            schedules.fetch()
            // App Store screenshot 4: one weekday-morning schedule.
            if DebugSeed.wantsDemoSchedule, schedules.schedules.isEmpty {
                var draft = ScheduleDraft()
                draft.title = "Morning focus"
                draft.endHour = 11
                _ = schedules.create(from: draft)
            }
        }
        DebugSeed.primeShieldPreviewSession()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if DebugSeed.wantsYearWrapPreview {
                YearWrapView(demoScreenTime: DebugSeed.demoWrapScreenTime(year: WrapSeason.year(for: Date())),
                             demoFocus: DebugSeed.wrapPreviewFocus)
                    .onAppear { if FrameMonitor.wanted { FrameMonitor.shared.start() } }
                    .environment(analytics)
                    .environment(profiles)
                    .environment(authorization)
            } else if let subject = DebugSeed.blockScreenPreviewSubject {
                // Screen 03 — the block screen. iOS draws the real one and
                // Simulator cannot raise a shield, so this puts the extension's
                // own strings on screen.
                BlockScreenPreview(
                    subject: subject,
                    tone: ZTheme.tone(forHex: profiles.activeProfile?.accentHex))
            } else if let subject = DebugSeed.shieldPreviewSubject {
                // Screen 03 normally needs a Screen Time shield to have fired,
                // which Simulator will never allow. Standing it up as the root
                // under a launch argument is the only way to look at it while
                // building. This is the real view, not a mock of one.
                AppPausedView(subject: subject,
                              tone: ZTheme.tone(forHex: profiles.activeProfile?.accentHex),
                              remaining: "16:12",
                              onDismiss: {})
            } else {
                root
            }
            #else
            root
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            #if DEBUG
            // The shield preview is standing in for another process. Letting the
            // app's own foreground work run behind it would auto-start scheduled
            // sessions nobody asked for.
            if DebugSeed.shieldPreviewSubject != nil || DebugSeed.blockScreenPreviewSubject != nil
                || DebugSeed.wantsYearWrapPreview { return }
            #endif
            switch phase {
            case .active:
                authorization.refresh()
                session.restoreIfNeeded()
                // "No app can be deleted" must never outlive its session. With
                // the session restored (or finished) above, a lock that no
                // running session owns is a leftover, whatever its end time.
                if !session.lockActive, LockedSession.endsAt != nil {
                    LockedSession.release()
                }
                // After restore, so a session that just finished has its row.
                session.applyPendingReflection()
                session.applyPendingControlRequest()
                session.refresh()
                // Recompute the shields from what is true right now.
                //
                // The shared ManagedSettingsStore outlives every process that
                // writes to it, so it can drift: a session under fifteen minutes
                // is never handed to DeviceActivity (Apple's floor), which means
                // no extension wakes to tear it down if iOS kills the app
                // mid-session. Reconciling on foreground is what settles that.
                //
                // Safe in every state: it derives the answer from the activities
                // registered right now, so it re-asserts a live session or an
                // open schedule window and clears when neither applies.
                session.reapplyEnforcement()
                limits.armAll()
                applyFocusFilterProfile()
                startPendingFocusIfNeeded()
                ScheduleAutoStart.run(schedules: schedules, session: session, profiles: profiles)
                ScheduleCountdown.run(schedules: schedules, session: session, profiles: profiles)
                rescheduleDailyReminder()
                analytics.armWeeklyRecap()
                WrapAnnouncement.arm()
            case .background:
                BackgroundRefresh.schedule()
            default:
                break
            }
        }
    }

    private var root: some View {
        AppEntryView()
            // Text follows the user's size up to the first accessibility step,
            // roughly 1.6× the default. The Focus screen is a fixed composition
            // and the session orb has one size; past this they would overflow.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .environment(authorization)
            .environment(profiles)
            .environment(schedules)
            .environment(session)
            .environment(analytics)
            .environment(achievements)
            .environment(challenges)
            .environment(limits)
            .environment(PlaceTriggers.shared)
            .environment(FocusTogether.shared)
            .task {
                FocusTogether.shared.startLocalSession = { minutes in
                    startTogetherSession(minutes: minutes)
                }
                WatchLink.shared.push()
            }
            // Keep the Watch's copy current. Pushes only when something the
            // Watch shows has changed.
            .onChange(of: session.phase) { _, _ in WatchLink.shared.push() }
            .onChange(of: session.isPaused) { _, _ in WatchLink.shared.push() }
            .onChange(of: profiles.profiles.map(\.objectID)) { _, _ in WatchLink.shared.push() }
            .onChange(of: profiles.activeProfileID) { _, _ in WatchLink.shared.push() }
            // The widget's "Start Work" tap. A widget cannot run an intent that
            // opens the app, so it sends a URL instead; this turns it into the
            // same request the intents make and starts straight away — the
            // `.active` handler may already have run by the time the URL lands.
            .onOpenURL { url in
                // The Moon Garden widget opens Insights, where the garden is.
                if url.scheme?.lowercased() == FocusLaunchRequest.scheme, url.host?.lowercased() == "insights" {
                    NotificationCenter.default.post(name: .noFeedOpenInsights, object: nil)
                    return
                }
                // A friend's invite link: focus until they do.
                if let invite = TogetherInvite(url: url) {
                    if let minutes = invite.minutesLeft() { startTogetherSession(minutes: minutes) }
                    return
                }
                guard let pending = FocusLaunchRequest.pending(from: url) else { return }
                FocusLaunchRequest.request(profileID: pending.profileID)
                startPendingFocusIfNeeded()
            }
    }

    /// Start a session requested from outside the app (App Intent / Control
    /// Center / Siri / widget), using the profile it named or else the active one.
    private func startPendingFocusIfNeeded() {
        guard let pending = FocusLaunchRequest.consume(),
              session.phase == .idle else { return }
        if let id = pending.profileID, profiles.profiles.contains(where: { $0.id == id }) {
            profiles.activeProfileID = id
        }
        guard let profile = profiles.activeProfile else { return }
        session.startFocus(
            profileName: profile.name ?? "Focus",
            accentHex: profile.accentHex ?? "1A3FA8",
            focusMinutes: Int(profile.focusMinutes),
            breakMinutes: Int(profile.breakMinutes),
            isStrict: profile.isStrict,
            isMindful: MindfulPause.isOn(forProfile: profile.name),
            isLocked: LockedSession.isOn(forProfile: profile.name),
            blockAll: profile.blockAllApps,
            allowedWebDomains: WebDomainList.parse(profile.allowedWebDomains ?? ""),
            block: profiles.block(for: profile),
            allow: profiles.allow(for: profile)
        )
    }

    // MARK: - Apple Watch

    /// The session as the Watch draws it.
    private func watchState() -> WatchState {
        let phase: WatchState.Phase
        switch session.phase {
        case .focus: phase = session.isPaused ? .held : .focus
        case .breakTime: phase = .breakTime
        default: phase = .idle
        }
        let active = phase != .idle
        let today = GardenStore.current().plant(on: Date())
        return WatchState(
            phase: phase,
            profileName: active ? session.profileName : nil,
            accentHex: active ? session.accentHex : nil,
            endsAt: session.phaseEndsAt,
            remainingSeconds: phase == .held ? session.remainingSeconds : nil,
            isStrict: session.strictLockActive,
            profiles: profiles.profiles.compactMap { profile in
                guard let id = profile.id else { return nil }
                return WatchProfile(id: id, name: profile.name ?? "Focus",
                                    accentHex: profile.accentHex ?? "7C93E8",
                                    minutes: Int(profile.focusMinutes))
            },
            activeProfileID: profiles.activeProfileID,
            canBlock: authorization.isAuthorized,
            totalSeconds: active ? session.totalSeconds : nil,
            // Today's garden plant, for the watch face complication.
            todaySessions: today?.sessions ?? 0,
            todayHex: today?.accentHex,
            todayDay: Calendar.current.startOfDay(for: Date()))
    }

    /// "Start" and "End early" from the Watch, run exactly as the iPhone's own
    /// buttons would: the same start path as Siri and the widget, and the same
    /// end as the hold (the Watch did the hold).
    private func performWatchCommand(_ command: WatchCommand) {
        // A background launch has not restored a session iOS killed: the
        // controller is idle until the first `.active`. Restore first, or
        // "end" finds nothing to end and "start" starts a second session
        // over the one still enforcing.
        session.restoreIfNeeded()
        switch command {
        case .start(let profileID):
            guard session.phase == .idle else { return }
            FocusLaunchRequest.request(profileID: profileID)
            startPendingFocusIfNeeded()
        case .endEarly:
            session.endEarly()
        }
    }

    /// Start a session that ends when a friend's does: from SharePlay or an
    /// invite link. Uses the active profile; does nothing if a session is
    /// already running, since that one is the user's own choice.
    private func startTogetherSession(minutes: Int) {
        guard session.phase == .idle, let profile = profiles.activeProfile else { return }
        print("[NoFeed] startTogetherSession: \(minutes) min with \(profile.name ?? "")")
        session.startFocus(
            profileName: profile.name ?? "Focus",
            accentHex: profile.accentHex ?? "1A3FA8",
            focusMinutes: minutes,
            breakMinutes: 0,
            isStrict: profile.isStrict,
            isMindful: MindfulPause.isOn(forProfile: profile.name),
            isLocked: false,
            blockAll: profile.blockAllApps,
            allowedWebDomains: WebDomainList.parse(profile.allowedWebDomains ?? ""),
            block: profiles.block(for: profile),
            allow: profiles.allow(for: profile)
        )
    }

    /// Re-arm the smart daily reminder for today's state (focused → break nudge,
    /// not yet → start-focus nudge). No-op when the reminder is disabled.
    private func rescheduleDailyReminder() {
        let defaults = AppGroup.defaults
        guard defaults.bool(forKey: "breakReminderEnabled") else {
            NotificationService.shared.cancelDailyBreakReminder()
            return
        }
        let hour = defaults.object(forKey: "breakReminderHour") as? Int ?? 15
        let minute = defaults.object(forKey: "breakReminderMinute") as? Int ?? 0
        NotificationService.shared.scheduleDailyReminder(
            hour: hour, minute: minute,
            focusedToday: session.todayFocusMinutes() > 0)
    }

    /// Switch to the profile chosen by an active iOS Focus filter, if any.
    private func applyFocusFilterProfile() {
        guard let name = AppGroup.defaults.string(forKey: "focusFilterProfile"),
              let profile = profiles.profiles.first(where: { $0.name == name }) else { return }
        profiles.setActive(profile)
    }
}
