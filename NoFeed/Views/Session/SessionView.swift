//
//  SessionView.swift
//  NoFeed
//
//  Full-screen, immersive session timer with a single end action: a hold.
//  Three seconds normally; a full minute during a strict focus, where the
//  length of the hold is the whole gate.
//
//  Redesign: the breathing Focus Orb with a progress ring of light on the warmer
//  session aurora (Claude Design spec, NoFeed.dc.html). Logic unchanged.
//

import SwiftUI

struct SessionView: View {
    @Environment(FocusSessionController.self) private var session
    /// The app a shield stood in front of in the last few minutes, if any.
    @State private var paused: (name: String, at: Date)?

    /// Dismiss the full-screen timer without ending the session.
    var onMinimize: () -> Void = {}

    private var tint: Color { ZTheme.tone(forHex: session.accentHex) }
    private var isBreak: Bool { session.phase == .breakTime }

    /// "Focusing · Work", or the state the session is actually in.
    private var eyebrow: String {
        if isBreak { return String(localized: "BREAK") }
        if session.isPaused { return String(localized: "HELD · \(session.profileName.uppercased())") }
        return String(localized: "FOCUSING · \(session.profileName.uppercased())")
    }

    var body: some View {
        ZStack {
            NoFeedBackground(variant: .session, calm: true)

            VStack(spacing: 0) {
                HStack {
                    GlassIconButton(systemImage: "chevron.down", action: onMinimize)
                        .accessibilityLabel("Minimize timer")
                    Spacer()
                }
                .padding(.horizontal, ZTheme.Spacing.xl)
                .padding(.top, 12)

                Spacer()

                VStack(spacing: 0) {
                    // "Focusing · Work" — one quiet tracked line, not a heading
                    // stack. The screen's subject is the number, not the label.
                    Text(eyebrow)
                        .font(ZTheme.Font.body(11))
                        .tracking(3.08)                    // .28em at 11pt
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .padding(.bottom, 44)

                    FocusOrb(state: .active(progress: session.progress),
                             diameter: 300, ringTint: tint, living: false) {
                        VStack(spacing: 10) {
                            Text(session.timeString)
                                .font(ZTheme.Font.numeral(62, weight: .regular))
                                .monospacedDigit()
                                .foregroundStyle(ZTheme.Palette.textPrimary)
                            // Medium weight and stronger ink: 11pt tracked caps
                            // over the tone halo measured under 4.5:1 at 72%.
                            Text(session.isPaused ? "HELD" : "REMAINING")
                                .font(ZTheme.Font.body(11, weight: .medium))
                                .tracking(2.64)            // .24em at 11pt
                                .foregroundStyle(ZTheme.Palette.text(0.85))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isBreak ? "Break time remaining" : "Focus time remaining")
                    .accessibilityValue(session.timeString)

                    Text(sessionMessage)
                        .font(ZTheme.Font.body(15))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .multilineTextAlignment(.center)
                        .padding(.top, 44)
                }

                Spacer()

                VStack(spacing: 10) {
                    // Pausing is only offered when the session isn't strict —
                    // strict exists so a session can't be wriggled out of, and
                    // an open-ended pause would be exactly that.
                    if !isBreak && !session.strictLockActive {
                        QuietCircleButton(systemImage: session.isPaused ? "play.fill" : "pause.fill",
                                          label: session.isPaused ? "Resume session" : "Pause session") {
                            session.isPaused ? session.resume() : session.pause()
                        }
                        .accessibilityIdentifier("session-pause")
                    }

                    // Strict mode makes the hold long rather than adding a
                    // dialog: a minute with a thumb on the screen is deliberate
                    // in a way a tap on "Confirm" never is, and it asks nothing.
                    // The VoiceOver shortcut is off for strict for the same
                    // reason — an instant activation would be a side door.
                    if session.lockActive {
                        lockedExit
                    } else {
                        QuietHoldToEnd(tone: tint,
                                       idleLabel: .verbatim(holdLabel),
                                       duration: session.strictLockActive ? 60 : 3,
                                       allowsAccessibilityShortcut: !session.strictLockActive,
                                       action: endTapped)
                    }
                }
                .padding(.bottom, 40)
            }
        }
        // Quiet spec screen 03b — what the app says when you come back from the
        // block screen having tapped "Back to focus". See `AppPausedView`.
        .overlay {
            if let paused {
                AppPausedView(subject: paused.name,
                              tone: tint,
                              remaining: session.timeString,
                              onDismiss: dismissPaused)
                    .transition(.opacity)
            }
        }
        .animation(ZTheme.Motion.smooth, value: paused?.at)
        .onAppear(perform: refreshPaused)
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in refreshPaused() }
    }

    // MARK: - 03b · Back to focus

    private func refreshPaused() {
        // Only while something is actually being blocked. A held session has no
        // shields up, so there is nothing to have been stopped by.
        guard session.phase == .focus, !session.isPaused else {
            paused = nil
            return
        }
        paused = PausedApp.pending()
    }

    private func dismissPaused() {
        PausedApp.markSeen()
        paused = nil
    }

    private var sessionMessage: String {
        if session.isPaused { return String(localized: "Held for you. Nothing is blocked while you\u{2019}re away.") }
        if isBreak { return String(localized: "Take a breath.") }
        if session.lockActive { return String(localized: "Locked. Stay with it.") }
        return String(localized: "Stay with it.")
    }

    private var holdLabel: String {
        if isBreak { return String(localized: "Hold to end the break") }
        if session.strictLockActive { return String(localized: "Hold for a minute to end early — it won\u{2019}t count") }
        return String(localized: "Hold to end early")
    }

    // MARK: - Locked

    /// A locked session's only way out. Five minutes with a thumb on the
    /// screen, once a calendar week; no VoiceOver shortcut, for the same reason
    /// strict has none. When this week's is spent, the screen says when the
    /// next one comes rather than showing a control that does nothing.
    @ViewBuilder
    private var lockedExit: some View {
        if session.emergencyExitAvailable {
            QuietHoldToEnd(tone: tint,
                           idleLabel: .verbatim(String(localized: "Emergency exit \u{2014} hold for five minutes")),
                           duration: TimeInterval(LockedSession.exitHoldSeconds),
                           allowsAccessibilityShortcut: false,
                           action: { session.emergencyExit() })
                .accessibilityIdentifier("session-emergency-exit")
        } else {
            let next = LockedSession.nextExit().formatted(.dateTime.weekday(.wide))
            Text("This week\u{2019}s emergency exit is used; the next one comes on \(next).")
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, ZTheme.Spacing.xl)
                .accessibilityIdentifier("session-exit-used")
        }
    }

    private func endTapped() {
        session.endEarly()
    }
}
