//
//  YearWrapView.swift
//  NoFeed
//
//  The Year End Wrap, full screen. The app plays card 1 (NoFeed's year) itself,
//  then hands the screen to the NoFeedReport extension for cards 2–9, which are
//  Screen Time and so can only be drawn there. See Shared/YearWrap.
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

    /// DEBUG only: plays cards 2–9 from demo data, because Simulator has no
    /// Screen Time and the real extension draws nothing there.
    var demoScreenTime: WrapScreenTime?
    /// DEBUG only: stands card 1 up at a given tier without seeding a year of sessions.
    var demoFocus: WrapFocusYear?

    @State private var focus: WrapFocusYear?
    @State private var showingScreenTime = false

    private let year = WrapSeason.year(for: Date())
    private var tone: Color { Color(hex: focus?.accentHex ?? WrapPalette.defaultTone) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            WrapPalette.ground.ignoresSafeArea()

            if let focus {
                if showingScreenTime {
                    screenTime(focus)
                        .transition(.opacity)
                } else {
                    WrapStoryPlayer(totalCards: WrapTiming.totalCards, first: 0,
                                    durations: [WrapTiming.focusYear], tone: tone,
                                    onFinish: { withAnimation(.easeInOut(duration: 0.5)) { showingScreenTime = true } }) { _ in
                        AnyView(WrapFocusYearCard(focus: focus, tone: tone))
                    }
                    .transition(.opacity)
                }
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WrapPalette.soft(0.85))
                    .frame(width: 44, height: 44)
            }
            .padding(.top, 18)
            .padding(.trailing, 8)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("wrap-close")
        }
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onAppear(perform: prepare)
    }

    @ViewBuilder
    private func screenTime(_ focus: WrapFocusYear) -> some View {
        if let demoScreenTime {
            WrapScreenTimeStory(data: demoScreenTime, focus: focus, tone: tone)
        } else if authorization.isAuthorized {
            DeviceActivityReport(.yearWrap, filter: .yearWrap(year))
        } else {
            WrapStoryPlayer(totalCards: 2, first: 1, durations: [10], tone: tone) { _ in
                AnyView(WrapNeedsScreenTimeCard(tone: tone))
            }
        }
    }

    private func prepare() {
        guard focus == nil else { return }
        let built = demoFocus ?? analytics.focusYear(year, accentHex: profiles.activeProfile?.accentHex)
        WrapHandoff.save(built, defaults: AppGroup.defaults)
        focus = built
    }
}

/// Shown instead of cards 2–9 when NoFeed has no Screen Time access, so the
/// extension has nothing to read.
private struct WrapNeedsScreenTimeCard: View {
    let tone: Color

    var body: some View {
        WrapCard {
            Spacer(minLength: 40)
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
