//
//  HomeView.swift
//  NoFeed
//
//  The hub: pick the active profile, see today's streak, and start a focus
//  session. Presents the full-screen Session / Summary flow while one is active.
//
//  Redesign: the "calm focus universe" — drifting aurora, the breathing Focus
//  Orb, and frosted glass cards (Claude Design spec, NoFeed.dc.html). All logic,
//  state, and bindings are unchanged; only the presentation layer was restyled.
//

import SwiftUI

struct HomeView: View {
    @Environment(ProfileStore.self) private var profiles
    @Environment(FocusSessionController.self) private var session
    @Environment(AuthorizationService.self) private var authorization
    @Environment(AnalyticsService.self) private var analytics

    /// The name shown in the greeting, set by the user in Settings › You.
    @AppStorage("userDisplayName", store: AppGroup.defaults) private var userName = ""

    @State private var selectedMinutes = 25
    /// One line of rationale before the system's notifications prompt. Asked
    /// at the first session start, not on first landing (review 2.3, H4):
    /// the end-of-session alert is the first real reason to want one.
    @State private var showNotificationRationale = false
    /// Asked before every locked session: it is the one start that cannot be
    /// taken back, and it stops apps being deleted.
    @State private var showLockConfirmation = false
    @AppStorage("didExplainNotifications", store: AppGroup.defaults) private var didExplainNotifications = false
    /// Width of the profile switcher's scroll viewport, so the row inside can be
    /// told how much space it has to spread into. See `profilePicker`.
    @State private var viewportWidth: CGFloat = 0
    @State private var showingWrap = false

    var body: some View {
        NavigationStack {
            ZStack {
                NoFeedBackground()

                // A single, non-scrolling focus screen (Quiet comp 01): profile
                // row up top, the breathing halo orb as the hero balanced by
                // spacers, then the "Begin focus" CTA and the streak footer.
                GeometryReader { proxy in
                    VStack(spacing: ZTheme.Spacing.lg) {
                        header

                        if session.isActive && session.isMinimized {
                            resumeBanner
                        }
                        if !authorization.isAuthorized {
                            permissionCard
                        }
                        // The Year End Wrap, 20 Dec – 15 Jan. Not while a session
                        // is waiting to be resumed: that banner is the next step.
                        if WrapSeason.showsOnHome(), !(session.isActive && session.isMinimized) {
                            YearWrapEntry { showingWrap = true }
                        }

                        if profiles.profiles.isEmpty {
                            Spacer(minLength: 0)
                            emptyProfilesCard
                            Spacer(minLength: 0)
                        } else {
                            profilePicker
                            // Capped so the orb sits nearer the profile row on
                            // tall phones instead of in the middle of a void
                            // (review 2.3, L6); the lower spacer takes the rest.
                            Spacer(minLength: 0).frame(maxHeight: 56)
                            orbSection(diameter: orbDiameter(for: proxy.size.height))
                            Spacer(minLength: 0)
                            beginSection
                            streakFooter
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.horizontal, ZTheme.Spacing.lg)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $showingWrap) { YearWrapView() }
            .task { await prepare() }
            .onChange(of: profiles.activeProfileID) { _, _ in syncDuration() }
            .alert("NoFeed will ask to send notifications", isPresented: $showNotificationRationale) {
                Button("Continue") {
                    didExplainNotifications = true
                    Task {
                        await NotificationService.shared.requestAuthorization()
                        confirmThenBegin()
                    }
                }
            } message: {
                Text("One when a session ends, and one before a scheduled session starts. Nothing else.")
            }
            .alert("Lock this session?", isPresented: $showLockConfirmation) {
                Button("Lock it") { beginSession() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(lockMessage)
            }
        }
    }

    // MARK: - Header

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return String(localized: "Good morning")
        case 12..<17: return String(localized: "Good afternoon")
        case 17..<22: return String(localized: "Good evening")
        default: return String(localized: "Good night")
        }
    }

    private var header: some View {
        // Quiet spec: a single soft greeting line — no bold headline competing
        // for attention. Includes the user's name when they've set one.
        Text(userName.isEmpty ? greeting : "\(greeting), \(userName)")
            .font(ZTheme.Font.body(15))
            .foregroundStyle(ZTheme.Palette.text(0.55))
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }

    private var resumeBanner: some View {
        Button { session.surface() } label: {
            HStack(spacing: 10) {
                Image(systemName: session.phase == .breakTime ? "cup.and.saucer.fill" : "timer")
                Text(session.phase == .breakTime ? "Break" : session.profileName)
                    .fontWeight(.semibold)
                Spacer()
                Text(session.timeString).monospacedDigit()
                Image(systemName: "chevron.up").font(.caption.weight(.bold))
            }
            .font(ZTheme.Font.body(16, weight: .medium))
            .foregroundStyle(Color(hex: "0A0B0E"))
            .padding()
            .background(
                ZTheme.tone(forHex: session.accentHex),
                in: RoundedRectangle(cornerRadius: ZTheme.Radius.chip, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.phase == .breakTime ? "Resume break timer" : "Resume focus timer")
        .accessibilityValue(session.timeString)
    }

    private var activeProfile: FocusProfile? { profiles.activeProfile }
    /// The single accent — the active profile's Quiet tone.
    private var tint: Color { ZTheme.tone(forHex: activeProfile?.accentHex) }

    // MARK: - Sections

    private var emptyProfilesCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.largeTitle)
                .foregroundStyle(ZTheme.Palette.brandBright)
            Text("No focus profiles")
                .font(ZTheme.Font.display(17, weight: .semibold))
                .foregroundStyle(ZTheme.Palette.textPrimary)
            Text("Create a profile in the Profiles tab to start a focus session.")
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.55))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .glassCard()
    }

    private var permissionCard: some View {
        VStack(spacing: 12) {
            Label("Screen Time access needed", systemImage: "hand.raised.fill")
                .font(ZTheme.Font.display(16, weight: .semibold))
                .foregroundStyle(ZTheme.Palette.textPrimary)
            Text("NoFeed needs Screen Time access to block distracting apps during focus.")
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.6))
                .multilineTextAlignment(.center)
            Button("Grant Access") {
                Task { await authorization.requestAuthorization() }
            }
            .buttonStyle(.zenlyPrimary(tint: ZTheme.Palette.brand, height: 48))
        }
        .frame(maxWidth: .infinity)
        .glassCard()
        .overlay(
            RoundedRectangle(cornerRadius: ZTheme.Radius.card, style: .continuous)
                .strokeBorder(ZTheme.Palette.streak.opacity(0.4), lineWidth: 1)
        )
    }

    /// Quiet-spec profile selector: centered text labels, each with a small
    /// tone dot beneath the active one. No pills, no icons — the name is enough,
    /// and the single coloured dot is the only bright mark. Drag still reorders.
    private var profilePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            QuietSpreadRow(minSpacing: 28) {
                ForEach(profiles.profiles, id: \.objectID) { profile in
                    let isActive = profile.id == profiles.activeProfileID
                    let tone = ZTheme.tone(forHex: profile.accentHex)
                    Button {
                        Haptics.light()
                        profiles.setActive(profile)
                    } label: {
                        VStack(spacing: 7) {
                            Text(profile.name ?? "Untitled")
                                .font(ZTheme.Font.body(15, weight: isActive ? .medium : .regular))
                                .foregroundStyle(isActive ? ZTheme.Palette.textPrimary
                                                          : ZTheme.Palette.text(0.5))
                                .lineLimit(1)
                                .fixedSize()
                            Circle()
                                .fill(isActive ? tone : .clear)
                                .frame(width: 5, height: 5)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .animation(ZTheme.Motion.smooth, value: isActive)
                    .accessibilityLabel(profile.name ?? "Untitled")
                    .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
                    // Long-press to drag a label onto another to reorder; the new
                    // order persists via FocusProfile.sortIndex (ProfileStore.move).
                    .draggable(profile.id?.uuidString ?? "")
                    .dropDestination(for: String.self) { items, _ in
                        guard let raw = items.first,
                              let draggedID = UUID(uuidString: raw),
                              let targetID = profile.id else { return false }
                        profiles.move(id: draggedID, before: targetID)
                        return true
                    }
                }
            }
            .padding(.vertical, 2)
            // Never narrower than the row it sits in. This is what turns the
            // spread on and off: given the full width, `QuietSpreadRow` opens
            // the gaps out to fill it; once the names need more than that, the
            // layout reports its own larger width, the frame gives way, and the
            // ScrollView starts scrolling. One rule, both behaviours, no state.
            .frame(minWidth: viewportWidth, alignment: .leading)
            // Each profile label is a snap target.
            .scrollTargetLayout()
        }
        // Snap so a name always lands whole at the leading edge — a label never
        // rests sliced mid-letter, and there's no fade dimming the active one.
        // The parent column's horizontal padding supplies the resting gutter.
        .scrollTargetBehavior(.viewAligned)
        // Measured on the ScrollView, not inside it: a horizontal ScrollView
        // proposes unbounded width to its content, so the content itself can
        // never see how much room there actually is.
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { viewportWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in viewportWidth = width }
            }
        }
    }

    /// Shrink the hero orb on shorter screens so the non-scrolling layout fits
    /// (e.g. iPhone SE) without changing its look on larger devices.
    private func orbDiameter(for availableHeight: CGFloat) -> CGFloat {
        max(150, min(212, availableHeight * 0.28))
    }

    private func orbSection(diameter: CGFloat) -> some View {
        VStack(spacing: ZTheme.Spacing.lg) {
            // The tone halo breathes softly behind large, thin ink numerals —
            // the number is neutral; only the halo carries the profile's colour.
            FocusOrb(state: .idle, diameter: diameter, ringTint: tint,
                     living: false, breathes: true) {
                VStack(spacing: 8) {
                    Text(selectedMinutes, format: .number)
                        .font(ZTheme.Font.numeral(min(86, diameter * 0.4), weight: .regular))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Text("MINUTES")
                        .font(ZTheme.Font.body(11, weight: .medium))
                        .tracking(3)
                        .foregroundStyle(ZTheme.Palette.text(0.85))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Focus duration")
            .accessibilityValue("\(selectedMinutes) minutes")

            durationStepper
        }
    }

    /// The one bright action, pinned near the bottom of the screen.
    private var beginSection: some View {
        VStack(spacing: 8) {
            Button(action: startFocus) {
                Text("Begin focus")
            }
            .buttonStyle(.zenlyPrimary(tint: tint, height: 56))
            .disabled(activeProfile == nil || !authorization.isAuthorized || session.isActive)
            .opacity(activeProfile == nil || !authorization.isAuthorized || session.isActive ? 0.45 : 1)

            // Why the button is dimmed, next to the button rather than only in
            // the card at the top of the screen (review 2.3, L8).
            if !authorization.isAuthorized {
                Text("Grant Screen Time access to begin")
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
        }
    }

    /// "N-day streak · M min today" — the quiet stat line beneath the CTA.
    private var streakFooter: some View {
        Text("\(analytics.streak())-day streak · \(FocusTime.text(analytics.todayMinutes())) today")
            .font(ZTheme.Font.body(13))
            .foregroundStyle(ZTheme.Palette.text(0.45))
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .accessibilityLabel("\(analytics.streak()) day streak, \(FocusTime.text(analytics.todayMinutes(), width: .wide)) today")
    }

    private var durationStepper: some View {
        HStack(spacing: ZTheme.Spacing.lg) {
            GlassIconButton(systemImage: "minus", size: 46, corner: 23) { adjustDuration(-5) }
                .accessibilityLabel("Decrease focus duration")
                .accessibilityValue("\(selectedMinutes) minutes")
            Text("session\nlength")
                .font(ZTheme.Font.body(14))
                .foregroundStyle(ZTheme.Palette.text(0.5))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 90)
            GlassIconButton(systemImage: "plus", size: 46, corner: 23) { adjustDuration(5) }
                .accessibilityLabel("Increase focus duration")
                .accessibilityValue("\(selectedMinutes) minutes")
        }
    }

    // MARK: - Actions

    private func prepare() async {
        authorization.refresh() // pick up persisted Screen Time approval
        // The 9am "open NoFeed to see today's challenge" nudge pointed at a
        // screen that does not exist (review 2.3, M1). Installed devices still
        // carry the repeating request, so it is cancelled here, every launch.
        NotificationService.shared.cancelDailyChallengeReminder()
        syncDuration()
    }

    /// Reset the editable duration to the active profile's default.
    private func syncDuration() {
        if let profile = activeProfile {
            selectedMinutes = Int(profile.focusMinutes)
        }
    }

    private func adjustDuration(_ delta: Int) {
        selectedMinutes = max(5, min(120, selectedMinutes + delta))
    }

    private func startFocus() {
        guard activeProfile != nil else { return }
        if !didExplainNotifications {
            showNotificationRationale = true
            return
        }
        confirmThenBegin()
    }

    private var activeProfileIsLocked: Bool {
        LockedSession.isOn(forProfile: activeProfile?.name)
    }

    private func confirmThenBegin() {
        if activeProfileIsLocked {
            showLockConfirmation = true
        } else {
            beginSession()
        }
    }

    private var lockMessage: String {
        let end = Date().addingTimeInterval(TimeInterval(selectedMinutes * 60))
        let time = end.formatted(date: .omitted, time: .shortened)
        return String(localized: "Until \(time) no app can be deleted, NoFeed included. Ending early takes a full minute\u{2019}s hold.")
    }

    private func beginSession() {
        guard let profile = activeProfile else { return }
        session.startFocus(
            profileName: profile.name ?? "Focus",
            accentHex: profile.accentHex ?? "1A3FA8",
            focusMinutes: selectedMinutes,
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
}

/// A quiet progress bar: a hairline track with a flat tone fill (no glow).
struct NoFeedProgressBar: View {
    var value: Double
    var height: CGFloat = 8
    var tint: Color = ZTheme.Palette.tone

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ZTheme.Palette.glassStroke)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}
