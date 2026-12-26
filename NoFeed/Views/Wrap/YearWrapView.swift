//
//  YearWrapView.swift
//  NoFeed
//
//  The Year End Wrap, full screen, played like an Instagram Story. The app owns
//  the whole Story (clock, bars, taps, music, closing at the end) and draws card
//  1 itself; cards 2–9 are Screen Time, so for each one it asks the NoFeedReport
//  extension to draw that card into the frame. See Shared/YearWrap.
//
//  Before it opens, card 1's numbers are left in the App Group so the extension's
//  last card can quote them. That is the only direction anything travels.
//

import DeviceActivity
import SwiftUI

struct YearWrapView: View {
    @Environment(AnalyticsService.self) private var analytics
    @Environment(ProfileStore.self) private var profiles
    @Environment(AuthorizationService.self) private var authorization
    @Environment(\.dismiss) private var dismiss

    /// DEBUG only: draws cards 2–9 from demo data, because Simulator has no
    /// Screen Time and the real extension draws nothing there.
    var demoScreenTime: WrapScreenTime? = Self.simulatorScreenTime
    /// DEBUG only: stands card 1 up at a given tier without seeding a year of sessions.
    var demoFocus: WrapFocusYear?

    /// DEBUG runs that bypass Screen Time (UI tests, Simulator) get demo data
    /// on every path into the Wrap, so Home → Wrap → Home can be exercised.
    private static var simulatorScreenTime: WrapScreenTime? {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("NoFeedUITestBypassScreenTime") else { return nil }
        return DebugSeed.demoWrapScreenTime(year: WrapSeason.year(for: Date()))
        #else
        return nil
        #endif
    }

    @State private var focus: WrapFocusYear?
    @State private var music = WrapMusic()
    @State private var closing = false
    @State private var current = 0
    /// Goes up on every card change, replays too; see `WrapNowPlaying`.
    @State private var page = 0
    /// The Share button was tapped: the Story stops on the summary and waits.
    @State private var sharing = false
    /// How far a swipe down has pulled the Story (see `WrapStoryPlayer.pull`).
    @State private var pull: CGFloat = 0

    private let year = WrapSeason.year(for: Date())
    private var tone: Color { Color(hex: focus?.accentHex ?? WrapPalette.defaultTone) }

    /// Without Screen Time access there is nothing for cards 2–9 to show: the
    /// Story is card 1 and one card asking for access.
    private var durations: [Double] {
        demoScreenTime != nil || authorization.isAuthorized ? WrapTiming.cards : [WrapTiming.cards[0], 10]
    }

    /// Only the full Story ends on the summary, which is what Share posts.
    private var onSummary: Bool { durations.count == WrapTiming.totalCards && current == durations.count - 1 }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            WrapPalette.ground.ignoresSafeArea()

            // Cards 2–9, from the extension, in one view for the whole Story. It
            // is up from the first moment, under card 1, so the year is added up
            // while card 1 plays. Underneath it, what shows until the extension
            // has drawn: the card's own light, never a black screen.
            Group {
            if usesScreenTimeView {
                ZStack {
                    WrapLoadingCard(stage: max(1, current), tone: tone)
                    DeviceActivityReport(.yearWrapStory, filter: .yearWrap(year))
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            if let focus {
                WrapStoryPlayer(totalCards: durations.count, durations: durations, tone: tone,
                                hold: sharing, opaque: !usesScreenTimeView,
                                pull: $pull, closing: closing,
                                chrome: AnyView(controls(focus)),
                                onFinish: close, onClose: close,
                                onCard: { index in
                                    current = index
                                    page += 1
                                    WrapNowPlaying.write(card: index, page: page, defaults: AppGroup.defaults)
                                    music.play(card: index)
                                },
                                onRunning: { music.setRunning($0) }) { index in
                    card(index, focus: focus)
                }
            }
            }
            // The whole Story follows the finger: the Screen Time card and the
            // player together.
            .offset(y: pull)
            .scaleEffect(1 - min(pull, 400) / 4000, anchor: .top)
        }
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onAppear(perform: prepare)
        .onDisappear { music.stop() }
    }

    /// Sound and close at the top, Share on the summary: drawn in the control
    /// window, above the taps, so they work over the Screen Time view.
    private func controls(_ focus: WrapFocusYear) -> some View {
        ZStack(alignment: .topTrailing) {
            if onSummary {
                shareButton(focus)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 26)
                    .transition(.opacity.combined(with: .offset(y: 12)))
            }

            HStack(spacing: 0) {
                Button {
                    music.toggleMute()
                } label: {
                    Image(systemName: music.muted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(WrapPalette.soft(0.7))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                // Plain: on iOS 26 a default button here gets a grey glass
                // circle, which made both look big on the Story.
                .buttonStyle(.plain)
                .accessibilityLabel(music.muted ? "Turn music on" : "Turn music off")
                .accessibilityIdentifier("wrap-music")

                Button(action: close) {
                    // Small to look at, still a full 44-point target to hit.
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WrapPalette.soft(0.7))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("wrap-close")
            }
            .padding(.top, 18)
            .padding(.trailing, 8)
        }
        .animation(.easeOut(duration: 0.5).delay(onSummary ? 2.4 : 0), value: onSummary)
    }

    private func shareButton(_ focus: WrapFocusYear) -> some View {
        ShareLink(item: SharedYearWrapCard(focus: focus),
                  preview: SharePreview("My \(String(year)) Wrapped", image: Image(systemName: "sun.horizon"))) {
            Label("Share your Wrap", systemImage: "square.and.arrow.up")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: "0B0C10"))
                .padding(.horizontal, 24)
                .frame(height: 50)
                .background(Capsule().fill(LinearGradient(colors: [WrapPalette.dawn, tone],
                                                          startPoint: .leading, endPoint: .trailing)))
        }
        // The last card would otherwise run out and close the Wrap under the sheet.
        .simultaneousGesture(TapGesture().onEnded { sharing = true })
        .accessibilityIdentifier("wrap-share")
    }

    private func card(_ index: Int, focus: WrapFocusYear) -> AnyView {
        if index == 0 { return AnyView(WrapFocusYearCard(focus: focus, tone: tone).wrapBackdrop(0, tone: tone)) }
        if let demoScreenTime {
            return AnyView(WrapScreenTimeCard(index: index, data: demoScreenTime, focus: focus, tone: tone))
        }
        // Clear: the Screen Time view underneath shows the card.
        if usesScreenTimeView { return AnyView(Color.clear) }
        return AnyView(WrapNeedsScreenTimeCard(tone: tone).wrapBackdrop(1, tone: tone))
    }

    /// Real Screen Time, drawn by the extension, rather than demo data or the
    /// card asking for access.
    private var usesScreenTimeView: Bool { demoScreenTime == nil && authorization.isAuthorized }

    /// The last card ran out, the close button, or a swipe down: back to where
    /// the Wrap was opened from.
    private func close() {
        #if DEBUG
        wrapLog("[close] called, already closing=\(closing)\n")
        #endif
        guard !closing else { return }
        closing = true
        music.stop()
        dismiss()
    }

    private func prepare() {
        guard focus == nil else { return }
        #if DEBUG
        WrapTrace.reset()
        wrapLog("[wrap] opened, screenTimeView=\(usesScreenTimeView)\n")
        #endif
        let built = demoFocus ?? analytics.focusYear(year, accentHex: profiles.activeProfile?.accentHex)
        WrapHandoff.save(built, defaults: AppGroup.defaults)
        WrapNowPlaying.write(card: 0, page: 0, defaults: AppGroup.defaults)
        WrapAnnouncement.wrapOpened(year: year)
        music.prepare(cards: durations.count)
        focus = built
    }
}

/// Behind a Screen Time card until the extension draws it over the top.
private struct WrapLoadingCard: View {
    let stage: Int
    let tone: Color

    var body: some View {
        WrapBackdrop(stage: stage, tone: tone)
            .overlay {
                Text("Adding up your year…")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(WrapPalette.soft(0.5))
                    .phaseAnimator([0.5, 1.0]) { text, phase in text.opacity(phase) } animation: { _ in
                        .easeInOut(duration: 1.1)
                    }
            }
            .ignoresSafeArea()
    }
}

/// Shown instead of cards 2–9 when NoFeed has no Screen Time access, so the
/// extension has nothing to read.
private struct WrapNeedsScreenTimeCard: View {
    let tone: Color

    var body: some View {
        WrapCard {
            WrapEclipse(tone: tone, size: 160, light: 0.4)
                .frame(maxWidth: .infinity)
            Text("The rest of your Wrap needs Screen Time.")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 36)
                .wrapReveal(0.3)
            Text("Allow NoFeed to use Screen Time on Home, then open your Wrap again to see your top 5 apps.")
                .font(.system(size: 17))
                .foregroundStyle(WrapPalette.soft(0.75))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .wrapReveal(0.8)
        }
    }
}

/// The way into the Wrap from Home and Insights.
struct YearWrapEntry: View {
    var compact = false
    let action: () -> Void

    private var year: Int { WrapSeason.year(for: Date()) }

    var body: some View {
        Button(action: {
            Haptics.light()
            action()
        }) {
            HStack(spacing: 12) {
                WrapEclipse(tone: ZTheme.Palette.tone, size: compact ? 30 : 36)
                Text("Your \(String(year)) Wrapped")
                    .font(ZTheme.Font.body(15, weight: compact ? .regular : .medium))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ZTheme.Palette.text(0.30))
            }
            .padding(.vertical, compact ? 8 : 10)
            .padding(.horizontal, compact ? 0 : 14)
            .background {
                if !compact {
                    RoundedRectangle(cornerRadius: ZTheme.Radius.chip, style: .continuous)
                        .fill(ZTheme.Palette.matte)
                        .overlay(RoundedRectangle(cornerRadius: ZTheme.Radius.chip, style: .continuous)
                            .stroke(ZTheme.Palette.matteBorder, lineWidth: 1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("year-wrap-entry")
        .accessibilityHint("Plays your year with NoFeed and your most-used apps")
    }
}
