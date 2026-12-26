//
//  WrapStory.swift
//  NoFeed (shared: app + NoFeedReport)
//
//  The Story player and the pieces every Wrap card is drawn from.
//
//  The app plays the whole Story with this player: the clock, the bars, taps,
//  holds, the music and closing at the end. Cards 2–9 are Screen Time, so each is
//  drawn by the NoFeedReport extension into the space the player gives it; the
//  extension cannot talk back, which is why the player has to live in the app.
//
//  It is always dark. A Wrap is a thing people screenshot and post, and it should
//  look the same in every feed it lands in, whatever the phone's appearance.
//

import SwiftUI
import QuartzCore

// MARK: - Palette

enum WrapPalette {
    static let ground = Color(hex: "07080A")
    static let ink = Color(hex: "E7E8EC")
    static func soft(_ opacity: Double) -> Color { ink.opacity(opacity) }
    static let defaultTone = "7C93E8"
    /// The warm light the Story rises into: first seen at "Now imagine", full by the summary.
    static let dawn = Color(hex: "F2C48D")
}

// MARK: - The light that rises with the Story

/// Every card's backdrop. The Story moves from night to sunrise the way its
/// music moves from C# minor to E major: the hard numbers sit in a cool, dim
/// room; "Now imagine" brings the first warm light up from the bottom edge;
/// the summary is the full sunrise. Each card draws its own (cards 2–9 inside
/// the extension, where the app can paint nothing), so it cross-fades with the card.
struct WrapBackdrop: View {
    let stage: Int
    let tone: Color
    @State private var risen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Card 1 to 9. Card 2 ("the other side") is the darkest moment.
    static let dawn: [Double] = [0.10, 0.0, 0.04, 0.07, 0.10, 0.14, 0.45, 0.70, 1.0]
    static let glow: [Double] = [0.22, 0.10, 0.15, 0.17, 0.19, 0.21, 0.24, 0.27, 0.32]

    var body: some View {
        let stage = min(max(stage, 0), Self.dawn.count - 1)
        let dawn = Self.dawn[stage]
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                WrapPalette.ground
                RadialGradient(colors: [tone.opacity(Self.glow[stage]), .clear],
                               center: UnitPoint(x: 0.5, y: 0.22),
                               startRadius: 0, endRadius: size.height * 0.55)
                if dawn > 0 {
                    // A horizon wider than the screen, sitting below its bottom
                    // edge and rising into view as the card arrives.
                    Rectangle()
                        .fill(EllipticalGradient(colors: [WrapPalette.dawn.opacity(0.62 * dawn),
                                                          tone.opacity(0.40 * dawn),
                                                          tone.opacity(0)],
                                                 center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                        .frame(width: size.width * 2.2, height: size.height * (0.55 + 0.35 * dawn))
                        .position(x: size.width / 2, y: size.height * (risen ? 1.0 : 1.18))
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if reduceMotion { risen = true; return }
            withAnimation(.easeOut(duration: 2.4)) { risen = true }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Puts card `stage`'s rising light behind it, edge to edge.
    func wrapBackdrop(_ stage: Int, tone: Color) -> some View {
        background { WrapBackdrop(stage: stage, tone: tone) }
    }
}

// MARK: - Player

/// Plays cards like an Instagram Story: each runs for its duration, a tap on the
/// left goes back, anywhere else forward, holding pauses, a swipe down closes,
/// and the last card running out closes the Story.
struct WrapStoryPlayer: View {
    let totalCards: Int
    /// Seconds per card.
    let durations: [Double]
    let tone: Color
    /// Keeps the clock stopped while true: the share sheet is up.
    var hold = false
    /// The last card ran out, or was tapped past.
    var onFinish: () -> Void = {}
    /// Swiped down.
    var onClose: () -> Void = {}
    /// A card started from its beginning (first time, or replayed).
    var onCard: (Int) -> Void = { _ in }
    /// The clock stopped (a hold, VoiceOver) or started again.
    var onRunning: (Bool) -> Void = { _ in }
    let card: (Int) -> AnyView

    // Only these change while a card plays, and only on a tap, a hold or a
    // card change: the card itself is never re-evaluated by the clock. The
    // progress bar reads the clock on its own (see `WrapProgressBars`).
    @State private var index = 0
    @State private var replay = 0               // bumps when the current card restarts
    @State private var banked: Double = 0       // seconds this card ran before the current stretch
    @State private var runningSince: Date?      // nil while held, or under VoiceOver
    @State private var paused = false
    @State private var pressStarted: Date?
    @State private var pull: CGFloat = 0        // how far a swipe down has pulled the card
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var duration: Double { durations[min(index, durations.count - 1)] }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                WrapPalette.ground.ignoresSafeArea()

                // Edge to edge: each card draws its own backdrop and keeps its
                // content clear of the island and the bars itself (`WrapCard`).
                card(index)
                    .id(Page(index: index, replay: replay))
                    .transition(.opacity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    // Cards 2–9 are a remote view from the extension, which would
                    // swallow touches; the player takes every touch itself.
                    .allowsHitTesting(false)

                WrapProgressBars(total: totalCards, current: index, duration: duration,
                                 banked: banked, runningSince: runningSince)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
            }
            .contentShape(Rectangle())
            .gesture(press(width: proxy.size.width))
            .offset(y: pull)
            .scaleEffect(1 - min(pull, 400) / 4000, anchor: .top)
        }
        .task(id: Clock(index: index, replay: replay, stopped: paused || hold || voiceOver)) { await run() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Next card")) { go(to: index + 1) }
        .accessibilityAction(named: Text("Previous card")) { go(to: index - 1) }
        .accessibilityAction(.escape) { onClose() }
    }

    /// A short touch is a tap (left third back, the rest forward); holding
    /// pauses; dragging down pulls the Story away and, far enough, closes it.
    private func press(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if pressStarted == nil {
                    pressStarted = Date()
                    paused = true
                }
                let down = value.translation.height
                if down > 12, down > abs(value.translation.width) { pull = down - 12 }
            }
            .onEnded { value in
                let held = Date().timeIntervalSince(pressStarted ?? Date())
                pressStarted = nil
                if pull > 110 || value.predictedEndTranslation.height > 260 && pull > 30 {
                    onClose()
                    return
                }
                if pull > 0 { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { pull = 0 } }
                paused = false
                guard held < 0.25, abs(value.translation.width) < 30, abs(value.translation.height) < 30 else { return }
                go(to: value.location.x < width / 3 ? index - 1 : index + 1)
            }
    }

    private func go(to next: Int) {
        runningSince = nil
        if next >= durations.count {
            banked = duration
            onFinish()
            return
        }
        banked = 0
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("NoFeedFrameMonitor") { print(String(format: "[card] -> %d at %.2f", max(0, next) + 1, CACurrentMediaTime())) }
        #endif
        if next < 0 || next == index {
            replay += 1          // back on the first card: start it over, like Stories
        } else {
            withAnimation(.easeInOut(duration: 0.35)) { index = next }
        }
    }

    private struct Page: Hashable {
        let index: Int
        let replay: Int
    }

    private struct Clock: Hashable {
        let index: Int
        let replay: Int
        let stopped: Bool
    }

    /// One sleep for the whole card, not a tick loop: the card advances on the
    /// wall clock, so it runs exactly as long as planned, and nothing wakes up
    /// in between. A hold, or VoiceOver, banks what has run and stops the clock;
    /// letting go starts a new sleep for what is left. VoiceOver users advance
    /// themselves: a card that moves on mid-sentence is worse than one that waits.
    private func run() async {
        if let since = runningSince {
            banked += Date().timeIntervalSince(since)
            runningSince = nil
        }
        let fresh = banked == 0
        guard !paused, !hold, !voiceOver else {
            if fresh { onCard(index) }
            onRunning(false)
            return
        }
        if fresh { onCard(index) } else { onRunning(true) }
        runningSince = Date()
        let left = max(0, duration - banked)
        try? await Task.sleep(for: .seconds(left))
        guard !Task.isCancelled else { return }
        go(to: index + 1)
    }
}

/// The bars across the top. A `TimelineView` redraws only these, at the
/// screen's own rate (120 Hz on ProMotion), and stops redrawing while the
/// clock is stopped. Nothing above it is re-evaluated as the bar fills.
private struct WrapProgressBars: View {
    let total: Int
    let current: Int
    let duration: Double
    let banked: Double
    let runningSince: Date?

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: runningSince == nil)) { context in
            let run = banked + (runningSince.map { context.date.timeIntervalSince($0) } ?? 0)
            let progress = min(1, max(0, run / duration))
            HStack(spacing: 4) {
                ForEach(0..<total, id: \.self) { bar in
                    Capsule().fill(WrapPalette.soft(0.22))
                        .overlay(alignment: .leading) {
                            Capsule().fill(WrapPalette.soft(0.9))
                                .scaleEffect(x: bar < current ? 1 : bar > current ? 0 : progress,
                                             anchor: .leading)
                        }
                        .frame(height: 3)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Card layout

/// The frame every card shares: an eyebrow, the content, and a footnote that
/// says where an estimate came from.
///
/// Cards are drawn edge to edge, so this keeps the content clear of the island,
/// the bars and the home indicator itself. Inside the extension the safe area
/// may not reach the card, so the insets have floors. The content sits a third
/// of the way down the free space, not pinned to the top: a short card no longer
/// leaves the bottom half of the screen empty, and a tall one simply fills it.
struct WrapCard<Content: View>: View {
    var eyebrow: LocalizedStringKey?
    var footnote: Text?
    /// Extra room kept clear at the bottom, for the summary's Share button.
    var reserve: CGFloat = 0
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    if let eyebrow {
                        Text(eyebrow)
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(2)
                            .foregroundStyle(WrapPalette.soft(0.62))
                            .padding(.bottom, 18)
                    }
                    content
                }
                Spacer(minLength: 0)
                Spacer(minLength: 0)
                if let footnote {
                    footnote
                        .font(.system(size: 12))
                        .foregroundStyle(WrapPalette.soft(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, max(proxy.safeAreaInsets.top, 54) + 64)
            .padding(.bottom, max(proxy.safeAreaInsets.bottom, 20) + 14 + reserve)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }
}

/// Fades and lifts its content in, `delay` seconds after the card appears.
struct WrapReveal: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.wrapStill) private var still

    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(y: shown || still || reduceMotion ? 0 : 14)
            .onAppear {
                guard !still else { return }
                withAnimation(.easeOut(duration: 0.6).delay(reduceMotion ? 0 : delay)) { shown = true }
            }
    }
}

extension EnvironmentValues {
    /// Draw the card already revealed: for a card repeated in the next slot.
    @Entry var wrapStill = false
}

extension View {
    func wrapReveal(_ delay: Double = 0) -> some View { modifier(WrapReveal(delay: delay)) }
}

/// A number that counts up to `target` when its card appears.
struct WrapCount: View {
    let target: Int
    var delay: Double = 0.2
    var size: CGFloat = 96
    var weight: Font.Weight = .light
    var color: Color = WrapPalette.ink
    @State private var value: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CountText(value: value, size: size, weight: weight, color: color)
            .onAppear {
                if reduceMotion { value = Double(target); return }
                withAnimation(.easeOut(duration: 1.4).delay(delay)) { value = Double(target) }
            }
            .accessibilityLabel(Text(target.formatted()))
    }

    private struct CountText: View, Animatable {
        var value: Double
        let size: CGFloat
        let weight: Font.Weight
        let color: Color
        var animatableData: Double {
            get { value }
            set { value = newValue }
        }
        var body: some View {
            Text(Int(value.rounded()).formatted())
                .font(.system(size: size, weight: weight).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}

/// The year as a field of dots, `filled` of them lit. Animates its fill.
struct WrapYearField: View, Animatable {
    var filled: Double
    let total: Int
    let color: Color
    var columns = 20

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let rows = Int((Double(total) / Double(columns)).rounded(.up))
            let gap: CGFloat = 4
            let cell = min((size.width - gap * CGFloat(columns - 1)) / CGFloat(columns),
                           (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows))
            // Two fills a frame, not one per day: lit days and the rest.
            var lit = Path(), unlit = Path()
            for day in 0..<total {
                let dot = CGRect(x: CGFloat(day % columns) * (cell + gap),
                                 y: CGFloat(day / columns) * (cell + gap),
                                 width: cell, height: cell)
                if Double(day) < filled { lit.addEllipse(in: dot) } else { unlit.addEllipse(in: dot) }
            }
            context.fill(unlit, with: .color(WrapPalette.soft(0.12)))
            context.fill(lit, with: .color(color))
        }
        .aspectRatio(CGFloat(columns) / CGFloat((Double(total) / Double(columns)).rounded(.up)), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The NoFeed mark: a lit ring around a covered disc.
struct WrapEclipse: View {
    let tone: Color
    var size: CGFloat = 120
    /// 1 is fully lit; the "other side" card dims it towards 0.
    var light: Double = 1

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tone.opacity(0.55 * light), tone.opacity(0)],
                                     center: .center, startRadius: size * 0.22, endRadius: size * 0.5))
            Circle()
                .stroke(tone.opacity(0.25 + 0.75 * light), lineWidth: size * 0.025)
                .frame(width: size * 0.48, height: size * 0.48)
            Circle()
                .fill(WrapPalette.ground)
                .frame(width: size * 0.455, height: size * 0.455)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Stands in for an app's icon where Screen Time's own can't be drawn:
/// previews, tests and the Simulator.
struct WrapInitialIcon: View {
    let app: WrapApp
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(WrapPalette.soft(0.12))
            .overlay(
                Text(String(app.name.prefix(1)))
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(WrapPalette.soft(0.85))
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
