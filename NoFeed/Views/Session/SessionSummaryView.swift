//
//  SessionSummaryView.swift
//  NoFeed
//
//  What a finished session lands on — Quiet spec screens 04 ("Complete") and
//  04b ("Ended early").
//
//  These are two different screens, not one screen with a different adjective.
//  A completed session gets the checkmark, the total, and the streak. A session
//  ended early gets a ring showing how far it actually got, a sentence that
//  refuses to treat it as a failure, and an offer of something shorter — the
//  spec is explicit that "nothing about today is broken".
//

import SwiftUI
import StoreKit

struct SessionSummaryView: View {
    @Environment(FocusSessionController.self) private var session
    @Environment(AchievementService.self) private var achievements
    @Environment(ChallengeService.self) private var challenges
    @Environment(AnalyticsService.self) private var analytics
    @Environment(\.requestReview) private var requestReview

    @State private var newBadges: [BadgeDefinition] = []
    @State private var reflection: SessionReflection = .none
    /// Rendered once when the screen appears rather than when the button is
    /// tapped — ImageRenderer is synchronous, and doing it on tap puts a hitch
    /// between the tap and the share sheet.
    @State private var shareCard: SharedSessionCard?

    var body: some View {
        ZStack {
            NoFeedBackground()
            if let summary = session.summary {
                // No confetti. The comp's completion screen is the quietest in
                // the set — a thin tone check on a soft halo, and the sentence
                // "A calm, unbroken session." Seventy rainbow rectangles falling
                // across it contradicts both the words underneath them and the
                // one rule the whole design runs on ("neutral throughout, a
                // single highlight"). The halo behind the check *is* the
                // celebration.
                if summary.wasCompleted {
                    completed(summary)
                        .overlay(alignment: .topTrailing) { shareButton(summary) }
                } else {
                    endedEarly(summary)
                }
            }
        }
        .onAppear {
            guard let summary = session.summary, summary.wasCompleted else { return }
            // An answer may already be in: tapped on the Lock Screen before the
            // app was opened. Show it rather than asking twice.
            reflection = session.lastSessionReflection
            newBadges = achievements.evaluate()
            // This session may be the one that finishes the week's challenge;
            // refreshing here is what sends its notification.
            challenges.refresh()
            if let image = SessionShareCardRenderer.image(for: summary) {
                shareCard = SharedSessionCard(image: image,
                                              minutes: summary.completedMinutes)
            }
            // Finishing a session in the foreground produces no `scenePhase`
            // change, so the app's own re-arm on `.active` does not run here.
            // Without this the first session of a week would not arm the recap
            // until the app happened to be backgrounded and reopened, and every
            // later session would leave its numbers stale.
            analytics.armWeeklyRecap()

            // The rating request, on a schedule `ReviewPrompt` decides (third
            // completed session first, then rarely, three times ever).
            // Delayed so it lands after the summary has settled rather than
            // over its entrance; StoreKit may still decline to show it.
            if ReviewPrompt.recordCompletedSession() {
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    requestReview()
                }
            }
        }
    }

    private func tone(_ summary: SessionSummary) -> Color {
        ZTheme.tone(forHex: summary.accentHex)
    }

    // MARK: - Share

    /// A corner icon rather than a third stacked button. The comp leaves the
    /// band under the stat empty on purpose and the file already argues against
    /// turning this screen into a list; a standard iOS share glyph in the
    /// trailing corner is discoverable without touching the vertical rhythm.
    ///
    /// Absent until the card has rendered, so the sheet can never open empty.
    @ViewBuilder
    private func shareButton(_ summary: SessionSummary) -> some View {
        if let card = shareCard {
            ShareLink(
                item: card,
                preview: SharePreview("\(summary.completedMinutes) minutes of focus",
                                      image: Image(uiImage: card.image))
            ) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17))
                    .foregroundStyle(ZTheme.Palette.text(0.40))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Share this session")
            .accessibilityIdentifier("summary-share")
            .padding(.trailing, 10)
            .padding(.top, 6)
        }
    }

    // MARK: - 04 · Complete

    private func completed(_ summary: SessionSummary) -> some View {
        VStack(spacing: 0) {
            // Centred when it fits; scrolls when it does not (a small
            // phone, a larger text size), so nothing is cut to "…" and
            // nothing slides under the buttons, which stay pinned.
            FitOrScroll {
                ZStack {
                    Circle()
                        .fill(ZTheme.orbHalo(tone: tone(summary), diameter: 108))
                        .frame(width: 108, height: 108)
                    CompCheck()
                        .stroke(tone(summary),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: 40, height: 40)
                }
                .padding(.bottom, 30)

                Text("You focused for")
                    .font(ZTheme.Font.body(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(summary.completedMinutes, format: .number)
                        .font(ZTheme.Font.numeral(64, weight: .regular))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Text("min")
                        .font(ZTheme.Font.body(22))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                }
                .padding(.top, 4)

                Text("A calm, unbroken session.")
                    .font(ZTheme.Font.display(17, weight: .semibold))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                    .padding(.top, 20)

                Text(weekLine(summary))
                    .font(ZTheme.Font.body(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 260)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                ReflectionChips(selection: $reflection, tone: tone(summary), idPrefix: "summary")
                    .padding(.top, 30)

                Text("How did it feel?")
                    .font(ZTheme.Font.body(12))
                    .foregroundStyle(ZTheme.Palette.text(0.30))
                    .padding(.top, 12)

                // At most two. The comp leaves this band empty, and a first-ever
                // session can unlock four badges at once — four stacked lines turn
                // the calmest screen in the app into a list. The rest are still
                // earned and stored; there is no screen that lists them yet.
                ForEach(newBadges.prefix(2)) { badge in
                    badgeLine(badge, tone: tone(summary))
                        .padding(.top, 16)
                }
            }

            VStack(spacing: 6) {
                Button("Done") {
                    session.saveReflection(reflection)
                    session.dismissSummary()
                }
                .buttonStyle(QuietCTAStyle(tone: tone(summary), isReady: true))
                .accessibilityIdentifier("summary-done")

                Button(session.canTakeBreak ? "Take a break" : "Start another") {
                    session.saveReflection(reflection)
                    if session.canTakeBreak {
                        session.startBreak()
                    } else {
                        session.repeatLastSession()
                    }
                }
                .font(ZTheme.Font.body(15))
                .foregroundStyle(ZTheme.Palette.text(0.55))
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 34)
        .padding(.top, 60)
        .padding(.bottom, 24)
    }

    // MARK: - 04b · Ended early

    private func endedEarly(_ summary: SessionSummary) -> some View {
        VStack(spacing: 0) {
            // Centred when it fits; scrolls when it does not (a small
            // phone, a larger text size), so nothing is cut to "…" and
            // nothing slides under the buttons, which stay pinned.
            FitOrScroll {
                // A ring showing how far it actually got — the point of the screen
                // is that the part you did is real, so it is drawn rather than
                // described.
                ZStack {
                    Circle()
                        .stroke(ZTheme.Palette.glassStroke, lineWidth: 1.5)
                    Circle()
                        .trim(from: 0, to: fractionKept(summary))
                        .stroke(tone(summary),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(summary.clock)
                        .font(ZTheme.Font.numeral(26))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .accessibilityLabel(clockSpoken(summary))
                        .accessibilityIdentifier("summary-elapsed-clock")
                }
                .frame(width: 130, height: 130)
                .padding(.bottom, 34)

                Text(headline(summary))
                    .font(ZTheme.Font.display(22, weight: .semibold))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Some days that\u{2019}s what there is. \(keptPhrase(summary)) still count — nothing about today is broken.")
                    .font(ZTheme.Font.body(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 264)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                Text(streakLine(summary))
                    .font(ZTheme.Font.body(12))
                    .foregroundStyle(ZTheme.Palette.text(0.30))
                    .multilineTextAlignment(.center)
                    .padding(.top, 18)
            }

            VStack(spacing: 6) {
                Button("Try a shorter one — \(shorterMinutes(summary)) min") {
                    session.dismissSummary()
                    session.repeatLastSession(minutes: shorterMinutes(summary))
                }
                .buttonStyle(QuietCTAStyle(tone: tone(summary), isReady: true))
                .accessibilityIdentifier("summary-try-shorter")

                Button { session.dismissSummary() } label: {
                    Text("That\u{2019}s all for now")
                        .font(ZTheme.Font.body(15))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 34)
        .padding(.top, 60)
        .padding(.bottom, 24)
    }

    // MARK: - Pieces

    private func badgeLine(_ badge: BadgeDefinition, tone: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: badge.systemImage)
                .font(.system(size: 13))
                .foregroundStyle(tone.readable)
            Text(badge.title)
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.55))
        }
    }

    // MARK: - Copy

    /// "That's your fourth this week — the streak holds."
    private func weekLine(_ summary: SessionSummary) -> String {
        let count = analytics.calendarWeekSessionCount()
        let ordinal = Self.ordinal(count)
        let streak = summary.streak > 1 ? String(localized: " — the streak holds.") : "."
        return count > 0 ? String(localized: "That\u{2019}s your \(ordinal) this week\(streak)")
                         : String(localized: "The first of the week\(streak)")
    }

    private func headline(_ summary: SessionSummary) -> String {
        let minutes = summary.completedMinutes
        guard minutes >= 1 else { return String(localized: "You made a start.") }
        if let spelled = Self.spelledEnglish(minutes) {
            return "You gave it \(spelled) minute\(minutes == 1 ? "" : "s")."
        }
        return String(localized: "You gave it \(minutes) minutes.")
    }

    private func keptPhrase(_ summary: SessionSummary) -> String {
        let minutes = summary.completedMinutes
        guard minutes >= 1 else { return String(localized: "Starting at all does") }
        if let spelled = Self.spelledEnglish(minutes) {
            return "The \(spelled) minute\(minutes == 1 ? "" : "s")"
        }
        return String(localized: "The \(minutes) minutes")
    }

    /// "Your streak is safe · kept 4 of 5 this week"
    private func streakLine(_ summary: SessionSummary) -> String {
        let kept = analytics.calendarWeekSessionCount()
        let safe = summary.streak > 0 ? String(localized: "Your streak is safe") : String(localized: "Nothing lost")
        return kept > 0 ? String(localized: "\(safe) · kept \(kept) this week") : safe
    }

    /// Something genuinely easier than what was just abandoned: round the time
    /// actually managed up to the nearest 5, and never suggest longer.
    private func shorterMinutes(_ summary: SessionSummary) -> Int {
        let managed = max(5, ((summary.completedMinutes + 4) / 5) * 5)
        return min(managed, max(5, summary.plannedMinutes - 5))
    }

    /// The ring is drawn from seconds, not minutes: at the short end this screen
    /// lives at, whole minutes quantise a 90-second session to the same arc as a
    /// 60-second one.
    private func fractionKept(_ summary: SessionSummary) -> Double {
        guard summary.plannedMinutes > 0 else { return 0 }
        let planned = Double(summary.plannedMinutes * 60)
        return min(1, max(0.02, Double(summary.completedSeconds) / planned))
    }

    /// VoiceOver reads "2:24" as a time of day. Say what it is.
    private func clockSpoken(_ summary: SessionSummary) -> String {
        let seconds = max(0, summary.completedSeconds)
        let m = seconds / 60, s = seconds % 60
        var parts: [String] = []
        if m > 0 { parts.append(String(localized: "\(m) minutes")) }
        if s > 0 { parts.append(String(localized: "\(s) seconds")) }
        return parts.isEmpty ? String(localized: "Under a second focused")
                             : String(localized: "\(parts.joined(separator: " ")) focused", comment: "The argument is a spoken duration, like “2 minutes 24 seconds”.")
    }

    /// "fourth" in English, where the word list is right; elsewhere the
    /// locale's own ordinal numeral ("4.", "4º", "4e"), which needs no grammar
    /// from this file.
    private static func ordinal(_ count: Int) -> String {
        if Bundle.main.preferredLocalizations.first == "en" {
            return ordinals[min(count, ordinals.count - 1)]
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        formatter.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        return formatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }

    private static let ordinals = ["none", "first", "second", "third", "fourth", "fifth",
                                   "sixth", "seventh", "eighth", "ninth", "tenth", "latest"]
    /// "Five minutes" reads better than "5 minutes" at the short end, but the
    /// word list and the one/other choice are English grammar. Other languages
    /// get digits and the catalog's plural rules instead.
    private static func spelledEnglish(_ minutes: Int) -> String? {
        guard minutes <= 10, Bundle.main.preferredLocalizations.first == "en" else { return nil }
        return spelled[minutes]
    }

    private static let spelled = ["zero", "one", "two", "three", "four", "five",
                                  "six", "seven", "eight", "nine", "ten"]
}

/// The comp's checkmark, traced from it: `M13 26l8 8 16-18` on a 50-unit
/// viewBox, 3-wide round-capped stroke.
///
/// SF Symbols' `checkmark` is a different drawing — heavier, with a longer tail
/// and a tighter elbow — and at this size, alone on an otherwise empty screen,
/// the difference is the whole character of the mark. This is the one place in
/// the app worth spending a `Shape` on.
private struct CompCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 50
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * s, y: rect.minY + y * s)
        }
        var path = Path()
        path.move(to: p(13, 26))
        path.addLine(to: p(21, 34))   // l8 8
        path.addLine(to: p(37, 16))   // l16 -18
        return path
    }
}

/// The summary's content: centred in the space above the buttons when it fits,
/// scrolling when it does not. Without this a long week line was cut to "…"
/// and a badge slid under Done at larger text sizes.
private struct FitOrScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                content
                Spacer(minLength: 0)
            }
            ScrollView {
                VStack(spacing: 0) { content }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
        }
    }
}
