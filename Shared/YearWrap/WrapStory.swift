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
    /// False when something underneath draws the cards (the Screen Time view):
    /// the player then leaves its own background out so that shows through.
    var opaque = true
    /// How far a swipe down has pulled the Story. Owned by whoever presents the
    /// player, because that is who has to move: the Screen Time view sits
    /// under the player, not in it, so moving the player alone left the card
    /// on the page with only the bars sliding down.
    @Binding var pull: CGFloat
    /// True once the Story is closing: the controls go at once, since they
    /// are in a window of their own and would stay put while the Story leaves.
    var closing = false
    /// Buttons drawn above the taps, in the same control window (see
    /// `WrapControlWindow`): sound, close, Share.
    var chrome: AnyView = AnyView(EmptyView())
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
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var duration: Double { durations[min(index, durations.count - 1)] }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                if opaque { WrapPalette.ground.ignoresSafeArea() }

                // Edge to edge: each card draws its own backdrop and keeps its
                // content clear of the island and the bars itself (`WrapCard`).
                card(index)
                    .id(Page(index: index, replay: replay))
                    .transition(.opacity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                WrapProgressBars(total: totalCards, current: index, duration: duration,
                                 banked: banked, runningSince: runningSince)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    // The bars follow the clock and nothing else: a finished
                    // bar is full at once, never eased there by the card's fade.
                    .transaction { $0.animation = nil }
            }
            // Every touch lands in a window of its own above the Story (see
            // `WrapControlWindow`), never on the Screen Time view.
            .background {
                WrapControlWindow(visible: !closing) {
                    ZStack(alignment: .topTrailing) {
                        WrapTouchLayer(onPress: pressBegan,
                                       onDrag: pressMoved,
                                       onRelease: { location, moved, held, speed in
                                           pressEnded(at: location, moved: moved, held: held, downSpeed: speed,
                                                      width: proxy.size.width)
                                       },
                                       onCancel: pressCancelled)
                            .ignoresSafeArea()
                        chrome
                    }
                    .preferredColorScheme(.dark)
                }
            }
        }
        #if DEBUG
        // `NoFeedWrapStart 5`: open on card 5, to test one card on a device.
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let at = args.firstIndex(of: "NoFeedWrapStart"), at + 1 < args.count,
               let card = Int(args[at + 1]), (1...totalCards).contains(card) { index = card - 1 }
        }
        #endif
        .task(id: Clock(index: index, replay: replay, stopped: paused || hold || voiceOver)) { await run() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Next card")) { go(to: index + 1) }
        .accessibilityAction(named: Text("Previous card")) { go(to: index - 1) }
        .accessibilityAction(.escape) { onClose() }
    }

    // A short touch is a tap (left third back, the rest forward); holding
    // pauses; dragging down pulls the Story away and, far enough, closes it.

    private func pressBegan() {
        paused = true
        #if DEBUG
        if WrapTrace.on { wrapLog("[touch] down on card \(index + 1)\n") }
        #endif
    }

    private func pressMoved(_ moved: CGSize) {
        if moved.height > 12, moved.height > abs(moved.width) { pull = moved.height - 12 }
    }

    private func pressEnded(at location: CGPoint, moved: CGSize, held: TimeInterval, downSpeed: CGFloat,
                            width: CGFloat) {
        #if DEBUG
        if WrapTrace.on {
            wrapLog(String(format: "[touch] up x=%.0f of %.0f moved=%.0f,%.0f held=%.2f on card %d\n",
                         location.x, width, moved.width, moved.height, held, index + 1))
        }
        #endif
        if pull > 110 || (downSpeed > 900 && pull > 30) {
            onClose()
            return
        }
        if pull > 0 { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { pull = 0 } }
        paused = false
        // A tap, not a hold or a swipe. A third of a second, as Stories allow.
        guard held < 0.35, abs(moved.width) < 30, abs(moved.height) < 30 else { return }
        go(to: location.x < width / 3 ? index - 1 : index + 1)
    }

    /// iOS took the touch away (a call, Control Center): never stay paused.
    private func pressCancelled() {
        if pull > 0 { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { pull = 0 } }
        paused = false
    }

    private func go(to next: Int) {
        if next >= durations.count {
            runningSince = nil
            banked = duration
            onFinish()
            return
        }
        #if DEBUG
        if WrapTrace.on { wrapLog("[card] -> \(max(0, next) + 1)\n") }
        #endif
        // The clock and the card change together, in one transaction. Zeroing
        // the clock first and then changing the card inside `withAnimation`
        // made two updates: for one frame the bar of the card that had just
        // finished was drawn empty, then filled again as the next one began.
        withTransaction(Transaction(animation: .easeInOut(duration: 0.35))) {
            runningSince = nil
            banked = 0
            if next < 0 || next == index {
                replay += 1      // back on the first card: start it over, like Stories
            } else {
                index = next
            }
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

/// The pace of every stepped number (cards 4, 5 and 6), first set on card 6: a
/// step rolls in over `roll` seconds and the next one starts `beat` seconds
/// after it, just as the roll has landed.
enum WrapStep {
    static let roll = 0.21
    static let beat = 0.24
    static var animation: Animation { .snappy(duration: roll) }
    static func pause() async { try? await Task.sleep(for: .seconds(beat)) }

    /// The values to step through, adjusted so no two in a row end in the same
    /// digit. The rolling-digit transition only moves a digit that changes:
    /// when a step ended in the digit the last one did, that digit stood still
    /// on the right while the rest of the number rolled. So a step on the way
    /// is moved by one or two where it has to be; `after` (what is showing
    /// before the first step) and the last value, the true total, never are.
    static func rolling(_ values: [Int], after shown: Int) -> [Int] {
        var result = values
        var previous = shown
        for index in result.indices.dropLast() {
            let following = index == result.count - 2 ? result[index + 1] : nil
            var candidate = result[index]
            var tries = 0
            while tries < 3, candidate % 10 == previous % 10 || candidate % 10 == (following ?? -1) % 10 {
                candidate = max(1, candidate - 1)
                tries += 1
            }
            result[index] = candidate
            previous = candidate
        }
        return result
    }
}

/// The big number on cards 4, 5 and 6: one view, so all three move alike. A new
/// value rolls in with iOS's own rolling-digit transition. Change the value
/// inside `withAnimation(WrapStep.animation)`, leave `WrapStep.pause()` before
/// the next change, and take the values from `WrapStep.rolling`.
///
/// This is the one effect that plays inside the Screen Time view on an iPhone:
/// two hand-made rolls (views swapped in and out, then an animated offset)
/// both ran in Simulator and showed nothing at all on the device.
struct WrapSteppedNumber: View {
    let value: Int
    var size: CGFloat = 88
    var color: Color = WrapPalette.ink

    var body: some View {
        Text(value.formatted())
            .font(.system(size: size, weight: .light).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: Double(value)))
    }
}

/// A total that arrives in a few even steps with the stepped number's roll,
/// for a figure with no parts of its own to add up (card 8's days back).
struct WrapSteppedCount: View {
    let target: Int
    var delay: Double = 0.5
    var size: CGFloat = 88
    var color: Color = WrapPalette.ink
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WrapSteppedNumber(value: shown, size: size, color: color)
            .accessibilityLabel(Text(target.formatted()))
            .task {
                if reduceMotion { shown = target; return }
                try? await Task.sleep(for: .seconds(delay))
                let steps = max(1, min(5, target))
                let values = (1...steps).map { $0 == steps ? target : target * $0 / steps }
                for next in WrapStep.rolling(values, after: 0) {
                    guard !Task.isCancelled else { return }
                    withAnimation(WrapStep.animation) { shown = next }
                    await WrapStep.pause()
                }
            }
    }
}

/// A year's total, added up the way it was actually spent: a month at a time.
///
/// Twelve months light up one after another, and with each the number steps to
/// the total so far. Twelve readable steps instead of a blur of figures: the
/// eye can follow why the number is as large as it is.
struct WrapYearTally: View {
    /// The whole year's total.
    let target: Int
    let year: Int
    var delay: Double = 0.2
    var size: CGFloat = 84
    var tone: Color = WrapPalette.dawn

    @State private var month = 0        // months counted so far, 0–12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The total at the end of each month: the daily rate times the days gone.
    private var running: [Int] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let lengths = (1...12).map { month -> Int in
            let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
            return calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        }
        let days = Double(lengths.reduce(0, +))
        var gone = 0
        return WrapStep.rolling(lengths.enumerated().map { index, length in
            gone += length
            return index == 11 ? target : Int((Double(target) * Double(gone) / days).rounded())
        }, after: 0)
    }

    var body: some View {
        let shown = month == 0 ? 0 : running[month - 1]
        VStack(alignment: .leading, spacing: 14) {
            WrapSteppedNumber(value: shown, size: size)

            HStack(spacing: 5) {
                ForEach(0..<12, id: \.self) { index in
                    VStack(spacing: 6) {
                        Capsule()
                            .fill(index < month ? tone : WrapPalette.soft(0.16))
                            .frame(height: 5)
                        Text(Self.initials[index])
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WrapPalette.soft(index < month ? 0.85 : 0.35))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(target.formatted()))
        .task {
            if reduceMotion { month = 12; return }
            try? await Task.sleep(for: .seconds(delay))
            for next in 1...12 {
                guard !Task.isCancelled else { return }
                withAnimation(WrapStep.animation) { month = next }
                await WrapStep.pause()
            }
        }
    }

    private static let initials: [String] = {
        let symbols = Calendar.current.veryShortStandaloneMonthSymbols
        return symbols.count == 12 ? symbols : ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
    }()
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
