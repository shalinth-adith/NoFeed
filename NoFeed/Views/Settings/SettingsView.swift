//
//  SettingsView.swift
//  NoFeed
//
//  Screen Time permission status and daily break reminders (scheduled with a
//  UNCalendarNotificationTrigger). Preferences persist in the App Group.
//
//  Redesign: grouped glass settings over the aurora with the glowing toggle and
//  brand tint (Claude Design spec, NoFeed.dc.html). Controls and logic unchanged.
//
//  This is the one screen built from the system's grouped Form rather than the
//  Quiet row components, and that is a decision, not an oversight (review 2.3,
//  M7): steppers, toggles, a time picker and a multiline field are exactly the
//  controls the system styles better than a hand-drawn row would, and the
//  Form is also what gives this screen its full Dynamic Type behaviour.
//  (The mockup's account / "NoFeed Plus" / sign-out card is intentionally omitted
//  — NoFeed has no user accounts.)
//

import SwiftUI

struct SettingsView: View {
    @Environment(AuthorizationService.self) private var authorization
    @Environment(ProfileStore.self) private var profiles
    @Environment(AnalyticsService.self) private var analytics
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL

    /// The name shown in the Focus greeting ("Good evening, <name>"). Empty by
    /// default → a plain greeting; the user types their own name here.
    @AppStorage("userDisplayName", store: AppGroup.defaults) private var userName = ""

    @AppStorage("dailyGoalMinutes", store: AppGroup.defaults) private var dailyGoalMinutes = 120
    @AppStorage("dailySessionsGoal", store: AppGroup.defaults) private var dailySessionsGoal = 3
    @AppStorage("streakGoal", store: AppGroup.defaults) private var streakGoal = 7
    @AppStorage(ShieldMessage.storageKey, store: AppGroup.defaults) private var shieldMessage = ""
    @AppStorage("breakReminderEnabled", store: AppGroup.defaults) private var reminderEnabled = false
    @AppStorage("breakReminderHour", store: AppGroup.defaults) private var reminderHour = 15
    @AppStorage("breakReminderMinute", store: AppGroup.defaults) private var reminderMinute = 0
    /// Defaults to **true**, unlike the break reminder above. The recap is a
    /// once-a-week summary rather than a nudge, and it is suppressed entirely on
    /// a week with nothing in it — so an unused install is never notified by it.
    /// The default here and the `?? true` in `NoFeedApp.rescheduleWeeklyRecap`
    /// must agree; a mismatch ships the feature silently off.
    @AppStorage("weeklyRecapEnabled", store: AppGroup.defaults) private var recapEnabled = true
    @AppStorage("weeklyRecapHour", store: AppGroup.defaults) private var recapHour = 18
    @AppStorage("weeklyRecapMinute", store: AppGroup.defaults) private var recapMinute = 0
    /// Minutes a block-screen pass lasts; 0 = off, which is the default. Keys
    /// must match `UnlockWindow` exactly — the shield extensions read this same
    /// App Group value and have no other way to learn the setting.
    @AppStorage("unlockWindowMinutes", store: AppGroup.defaults) private var unlockMinutes = 0

    /// A source the user picked but hasn't confirmed switching to yet.
    @State private var showProfiles = false
    @State private var cloudSync = CloudSync.shared
    /// Bumped on toggle: `isRequested` lives in defaults, which SwiftUI
    /// cannot watch.
    @State private var cloudSyncRevision = 0
    /// Shown when nothing on the device will take a `mailto:` link — a phone
    /// with no mail account set up, or the Simulator.
    @State private var showMailFallback = false

    /// Drives the keyboard's Done button for the multiline shield-message field.
    @FocusState private var shieldFieldFocused: Bool

    /// Frosted row background that lets the section's rounded corners clip it.
    private var glassRow: some View {
        Rectangle()
            .fill(ZTheme.Palette.matte)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NoFeedBackground()

                Form {
                    youSection
                    permissionSection
                    goalSection
                    shieldSection
                    breakReminderSection
                    unlockSection
                    weeklyRecapSection
                    iCloudSection
                    aboutSection
                }
                .scrollContentBackground(.hidden)
                .tint(ZTheme.Palette.textPrimary)
                // LabeledContent values ("120 min", "3", the version) draw in the
                // hierarchical secondary style, which defaulted to the system
                // grey at about 3:1 on this ground. Pin both lower levels to the
                // Quiet ink floor.
                .foregroundStyle(ZTheme.Palette.textPrimary,
                                 ZTheme.Palette.text(0.72),
                                 ZTheme.Palette.text(0.66))
                // Drag the form downward to dismiss. Independent of any toolbar,
                // so it works even where the keyboard accessory does not render.
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Settings")
            .toolbarBackground(.hidden, for: .navigationBar)
            // The shield-message field uses `axis: .vertical`, where Return
            // inserts a newline instead of submitting — so the keyboard needs an
            // explicit way out. Three independent paths, because a keyboard
            // accessory attached to a subview inside the ZStack does not
            // reliably render:
            //   1. this Done item, now hung off the NavigationStack's content root
            //   2. interactive scroll-to-dismiss (above)
            //   3. tapping the Done row in the section footer (see shieldSection)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { shieldFieldFocused = false }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showProfiles) { ProfilesView() }
            .onChange(of: reminderEnabled) { _, _ in updateReminder() }
            .onChange(of: reminderHour) { _, _ in updateReminder() }
            .onChange(of: reminderMinute) { _, _ in updateReminder() }
        }
    }

    /// Label + text field. Side-by-side normally; stacked at accessibility text
    /// sizes, where an `HStack` leaves neither child enough width and the field
    /// draws on top of the wrapped label.
    private var nameRow: some View {
        let field = TextField(text: $userName,
                              prompt: Text("Add your name").foregroundStyle(ZTheme.Palette.text(0.72))) {
            Text("Your name")
        }
            .foregroundStyle(ZTheme.Palette.text(0.7))
            .submitLabel(.done)

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your name")
                    field.multilineTextAlignment(.leading)
                }
                .padding(.vertical, 2)
            } else {
                HStack {
                    Text("Your name")
                    Spacer()
                    field.multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private var youSection: some View {
        Section {
            nameRow
            Button {
                showProfiles = true
            } label: {
                HStack {
                    Text("Focus profiles")
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Spacer()
                    Text(profiles.profiles.count, format: .number)
                        .foregroundStyle(ZTheme.Palette.text(0.5))
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ZTheme.Palette.text(0.3))
                }
            }
        } header: {
            sectionHeader("You")
        }
    }

    private var permissionSection: some View {
        Section {
            switch authorization.status {
            case .approved:
                // Neutral Quiet chrome: the checkmark shape still reads as
                // "granted"; no standout green competing with the flat palette.
                Label("Access granted", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(ZTheme.Palette.textPrimary)
            default:
                Button("Grant Screen Time Access") {
                    Task { await authorization.requestAuthorization() }
                }
            }
        } header: {
            sectionHeader("Screen Time")
        }
        .listRowBackground(glassRow)
    }

    private var shieldSection: some View {
        Section {
            // `axis: .vertical` makes Return insert a newline instead of
            // submitting, so this field needs an explicit way out of the
            // keyboard — otherwise it can be opened and never dismissed.
            TextField(text: $shieldMessage,
                      prompt: Text("e.g. Future you will thank you.").foregroundStyle(ZTheme.Palette.text(0.72)),
                      axis: .vertical) {
                Text("Shield message")
            }
                .lineLimit(1...3)
                .focused($shieldFieldFocused)

            // Always-rendered escape hatch. The keyboard accessory can fail to
            // appear depending on how SwiftUI resolves the toolbar; an ordinary
            // row in the section cannot.
            if shieldFieldFocused {
                Button {
                    shieldFieldFocused = false
                } label: {
                    HStack {
                        Spacer()
                        Text("Done")
                            .font(ZTheme.Font.body(15, weight: .semibold))
                            .foregroundStyle(ZTheme.Palette.brandBright)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Done editing shield message")
            }
        } header: {
            sectionHeader("Shield message")
        } footer: {
            Text("Shown on the block screen when you open a distracting app during focus. Leave empty for the default.")
                .foregroundStyle(ZTheme.Palette.text(0.72))
        }
        .listRowBackground(glassRow)
    }

    private var goalSection: some View {
        Section {
            Stepper(value: $dailyGoalMinutes, in: 30...480, step: 30) {
                LabeledContent("Daily focus goal", value: FocusTime.text(dailyGoalMinutes))
            }
            Stepper(value: $dailySessionsGoal, in: 1...12, step: 1) {
                LabeledContent("Daily sessions goal", value: "\(dailySessionsGoal)")
            }
            // The streak-goal stepper is gone: nothing on Insights read it
            // (review 2.3, M1). Its stored value stays for the day a screen does.
        } header: {
            sectionHeader("Daily Goals")
        } footer: {
            Text("Your daily targets, shown as weekly progress bars on Insights.")
                .foregroundStyle(ZTheme.Palette.text(0.72))
        }
        .listRowBackground(glassRow)
    }

    private var breakReminderSection: some View {
        Section {
            Toggle("Daily break reminder", isOn: $reminderEnabled)
                .toggleStyle(.noFeed)
            if reminderEnabled {
                DatePicker("Remind me at", selection: reminderTime, displayedComponents: .hourAndMinute)
            }
        } header: {
            sectionHeader("Break Reminders")
        } footer: {
            Text("A gentle daily nudge to step away and recharge.")
                .foregroundStyle(ZTheme.Palette.text(0.72))
        }
        .listRowBackground(glassRow)
    }

    private var unlockSection: some View {
        Section {
            Picker("Unlock window", selection: $unlockMinutes) {
                Text("Off").tag(0)
                ForEach(UnlockWindow.choices.filter { $0 > 0 }, id: \.self) { minutes in
                    Text("\(minutes) minutes").tag(minutes)
                }
            }
            .accessibilityIdentifier("settings-unlock-window")
        } header: {
            sectionHeader("Unlock Window")
        } footer: {
            // Says why fifteen is the floor, because "why can't I pick 2 minutes"
            // is the first question this setting raises and the answer is a real
            // constraint rather than a preference. Also says it lifts everything,
            // since a pass that only looked like it covered one app would be the
            // more dangerous misunderstanding.
            //
            // The last sentence says "anything strict", not "a strict session",
            // and both words are load-bearing.
            //
            // It briefly read "A strict session always hides it; a scheduled
            // block may still offer it" — deliberately weaker than intended,
            // because a strict SCHEDULE is not a session until
            // `ScheduleAutoStart.run` converts it in the foreground, so one that
            // fired while the app was closed was still offered the pass. That
            // gap is now closed: `ActivityShieldStore` carries strictness per
            // activity, and both `ShieldTheme` (which draws the button) and
            // `ShieldActionExtension.grantPass` (which grants the pass) consult
            // it alongside `ActiveSessionInfo`.
            //
            // Do not weaken or strengthen this sentence without checking those
            // two call sites — it is the user-facing statement of what they
            // enforce, and the whole value of strict mode is that the promise
            // holds.
            Text("Adds a second button to the block screen that lifts every block for a while, then puts them back. Fifteen minutes is the shortest window iOS can reliably close on its own. Never offered while anything strict is running — a session or a schedule.")
                .foregroundStyle(ZTheme.Palette.text(0.72))
        }
        .listRowBackground(glassRow)
        .onChange(of: unlockMinutes) { _, new in
            // Ending a pass that is already running when the setting is turned
            // off — otherwise switching it off would leave the phone unshielded
            // for the rest of a window nobody can see any more.
            if new == 0 { UnlockWindow.clear() }
        }
    }

    private var weeklyRecapSection: some View {
        Section {
            Toggle("Weekly recap", isOn: $recapEnabled)
                .toggleStyle(.noFeed)
                .accessibilityIdentifier("settings-weekly-recap")
            if recapEnabled {
                DatePicker("Send it at", selection: recapTime, displayedComponents: .hourAndMinute)
            }
        } header: {
            sectionHeader("Weekly Recap")
        } footer: {
            // Says the day out loud because it is derived from the locale rather
            // than fixed — Sunday for most readers, Saturday where the week
            // starts on Sunday — and a setting that will not say when it fires
            // is a setting people turn off.
            Text("A summary of your week on \(lastDayOfWeekName) — hours focused, and how many times you reached for a blocked app and stopped. Skipped on weeks with no sessions.")
                .foregroundStyle(ZTheme.Palette.text(0.72))
        }
        .listRowBackground(glassRow)
        .onChange(of: recapEnabled) { _, _ in updateRecap() }
        .onChange(of: recapHour) { _, _ in updateRecap() }
        .onChange(of: recapMinute) { _, _ in updateRecap() }
    }

    private var recapTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: recapHour, minute: recapMinute,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                recapHour = comps.hour ?? 18
                recapMinute = comps.minute ?? 0
            }
        )
    }

    /// The name of the last day of the reader's week, matching the day
    /// `NotificationService.nextWeekEnd` will actually pick.
    private var lastDayOfWeekName: String {
        let calendar = Calendar.current
        let index = calendar.firstWeekday == 1 ? 7 : calendar.firstWeekday - 1
        let symbols = calendar.weekdaySymbols          // [Sunday ... Saturday]
        return symbols.indices.contains(index - 1) ? symbols[index - 1] : "Sunday"
    }

    // MARK: - iCloud

    /// Opt-in sync. The switch shows what was asked for; the footer says what
    /// is true now, including "next time you open NoFeed" while a change waits
    /// for the store to reopen. See `CloudSync`.
    private var iCloudSection: some View {
        Section {
            Toggle("Sync with iCloud", isOn: Binding(
                get: { CloudSync.isRequested },
                set: { on in
                    cloudSync.setRequested(on)
                    cloudSyncRevision += 1
                }))
                .toggleStyle(.noFeed)
                .accessibilityIdentifier("settings-icloud")
        } header: {
            sectionHeader("iCloud")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Sessions, profiles and schedules on your other iPhones and iPads, through your own iCloud. Which apps each profile blocks stays on each device: Screen Time choices only work where they were made.")
                if let status = iCloudStatus {
                    Text(verbatim: status)
                        .accessibilityIdentifier("settings-icloud-status")
                }
            }
            .foregroundStyle(ZTheme.Palette.text(0.72))
            .id(cloudSyncRevision)
        }
        .listRowBackground(glassRow)
        .task { await cloudSync.refreshAccount() }
    }

    private var iCloudStatus: String? {
        _ = cloudSyncRevision
        if cloudSync.pendingRestart {
            return CloudSync.isRequested
                ? String(localized: "Starts the next time you open NoFeed.")
                : String(localized: "Stops the next time you open NoFeed. Everything stays on this iPhone.")
        }
        guard CloudSync.isActiveThisLaunch else { return nil }
        switch cloudSync.account {
        case .noAccount:
            return String(localized: "Sign in to iCloud in the Settings app to sync.")
        case .restricted:
            return String(localized: "iCloud isn\u{2019}t available on this iPhone.")
        default:
            if cloudSync.lastError != nil { return String(localized: "Couldn\u{2019}t sync just now. It will try again.") }
            if let last = cloudSync.lastSync {
                return String(localized: "Synced \(last.formatted(.relative(presentation: .named))).")
            }
            return String(localized: "On.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: appVersion)
            Link(destination: URL(string: "https://shalinth-adith.github.io/NoFeed/privacy-policy.html")!) {
                settingsLinkLabel("Privacy policy")
            }
            Link(destination: URL(string: "https://shalinth-adith.github.io/NoFeed/support.html")!) {
                settingsLinkLabel("Support")
            }
            // Always here, never pushed: the timed ask after a session is
            // Apple's sheet and iOS may decline to show it, so anyone who wants
            // to rate has a door that always opens. Using it also stops the
            // timed ask for good: this person has rated. See `ReviewPrompt`.
            Button {
                ReviewPrompt.recordOpenedReviewPage()
                openURL(ReviewPrompt.writeReviewURL)
            } label: {
                settingsLinkLabel("Rate NoFeed")
            }
            .accessibilityIdentifier("settings-rate")
            .accessibilityHint("Opens NoFeed in the App Store to leave a rating")
            Button(action: sendFeedback) {
                HStack {
                    Text("Send feedback")
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ZTheme.Palette.text(0.3))
                }
            }
            .accessibilityIdentifier("settings-send-feedback")
            .accessibilityHint("Opens a new email with your app and device details filled in")
        } header: {
            sectionHeader("About")
        }
        .listRowBackground(glassRow)
        .alert("No mail app is set up", isPresented: $showMailFallback) {
            Button("Copy address") {
                UIPasteboard.general.string = FeedbackMail.address
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Write to \(FeedbackMail.address) and mention version \(appVersion).")
        }
    }

    private func settingsLinkLabel(_ title: LocalizedStringResource) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(ZTheme.Palette.textPrimary)
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ZTheme.Palette.text(0.3))
        }
    }

    /// Section headers and footers in the Quiet ink rather than the system's
    /// secondary grey, which measured about 3:1 on the cream ground.
    private func sectionHeader(_ title: LocalizedStringResource) -> some View {
        Text(title).foregroundStyle(ZTheme.Palette.text(0.72))
    }

    /// Hands the pre-filled link to whatever mail client the system has. If
    /// nothing claims it, fall back to showing the address rather than silently
    /// doing nothing — a dead tap on "Send feedback" is itself feedback-worthy.
    private func sendFeedback() {
        guard let url = FeedbackMail.current() else {
            showMailFallback = true
            return
        }
        openURL(url) { accepted in
            if !accepted { showMailFallback = true }
        }
    }

    // There was a "Phase — 2 · Sessions & Scheduling" row here. It is gone, and
    // should not come back:
    //
    //   · It was the development roadmap leaking into a shipped screen. Nobody
    //     outside this repo knows what a phase is, and it answered no question a
    //     user of the app was asking.
    //   · It was a hardcoded string, so it could only ever go stale — and had.
    //     The app has weekly recaps, share cards and unlock windows now, none of
    //     which are "Sessions & Scheduling".
    //   · Sitting directly under the version it read "Version 2.1 / Phase 2",
    //     two unrelated 2s stacked, which looks like a bug even though it wasn't.
    //
    // Version stays because it answers a real question — the one asked whenever
    // somebody reports something odd.

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                reminderHour = comps.hour ?? 15
                reminderMinute = comps.minute ?? 0
            }
        )
    }

    /// "2.3 (1)" — the build in brackets is what tells two uploads of the same
    /// version apart when someone reports something odd.
    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func updateReminder() {
        if reminderEnabled {
            NotificationService.shared.scheduleDailyReminder(
                hour: reminderHour, minute: reminderMinute,
                focusedToday: SessionHistory().todayFocusMinutes() > 0)
        } else {
            NotificationService.shared.cancelDailyBreakReminder()
        }
    }

    /// Re-arm the recap after a settings change rather than waiting for the next
    /// foreground. The decision itself lives in `AnalyticsService.armWeeklyRecap`,
    /// which reads these same keys — duplicating it here is how the toggle and
    /// the app end up disagreeing about whether the recap is on.
    private func updateRecap() {
        analytics.armWeeklyRecap()
    }
}
