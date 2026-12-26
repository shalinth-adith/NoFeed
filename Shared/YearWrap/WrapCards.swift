//
//  WrapCards.swift
//  NoFeed (shared: app + NoFeedReport)
//
//  The nine cards of the Year End Wrap.
//
//  1      NoFeed's year            drawn by the app
//  2      The other side           drawn by NoFeedReport from here down
//  3      Top 5, #5 to #2, #1 hidden
//  4      Your #1
//  5      All five, converted on screen: minutes → hours → days → the days you could have back
//  6      How often: pickups that went straight to them
//  7      The same five at a third
//  8      The hours and days that gives back
//  9      The whole Wrap on one card
//
//  It opens on what the person did well, so that the Screen Time that follows
//  reads as a challenge to take into the new year rather than a telling-off.
//  Screen Time figures are estimates and every card that shows one says so.
//

import SwiftUI

/// How an app's icon is drawn: Screen Time's own in the extension, an initial elsewhere.
typealias WrapIcon = (WrapApp, CGFloat) -> AnyView

let wrapInitialIcon: WrapIcon = { app, size in AnyView(WrapInitialIcon(app: app, size: size)) }

/// Seconds each card stays up. Card 3 reveals four rows, so it gets longer.
enum WrapTiming {
    /// Seconds on screen, card 1 to 9. scripts/wrap-music/cut.sh cuts each
    /// card's track to the same length; change one, change both.
    static let cards = [8.0, 6.0, 6.5, 6.0, 11.0, 6.0, 6.0, 6.5, 9.0]
    static var totalCards: Int { cards.count }
}

// MARK: - 1. NoFeed's year

struct WrapFocusYearCard: View {
    let focus: WrapFocusYear
    let tone: Color

    var body: some View {
        WrapCard(eyebrow: "\(String(focus.year)) WRAPPED") {
            Text(WrapTierCopy.title(focus.tier))
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .wrapReveal(0.1)

            if focus.tier == .freshStart {
                freshStart
            } else {
                WrapCount(target: focus.daysShowedUp, delay: 0.4, size: 120)
                    .padding(.top, 26)
                Text("^[\(focus.daysShowedUp) day](inflect: true) you showed up")
                    .font(.system(size: 19))
                    .foregroundStyle(WrapPalette.soft(0.75))
                    .wrapReveal(0.5)

                VStack(alignment: .leading, spacing: 16) {
                    stat(Text(FocusHours.text(focus.focusMinutes)), "of focus", delay: 1.3)
                    stat(Text(focus.sessionsFinished.formatted()), "sessions finished", delay: 1.8)
                    if focus.blockedOpens > 0 {
                        stat(Text(focus.blockedOpens.formatted()), "times NoFeed stood between you and the feed", delay: 2.3)
                    }
                }
                .padding(.top, 32)

                note(WrapTierCopy.note(focus), delay: 3.2)
                    .padding(.top, 30)
            }
        }
    }

    /// No zeros: a reason to begin, and anything NoFeed already did.
    private var freshStart: some View {
        VStack(alignment: .leading, spacing: 0) {
            WrapEclipse(tone: tone, size: 150, light: 0.7)
                .frame(maxWidth: .infinity)
                .padding(.top, 36)
                .wrapReveal(0.3)
            note(WrapTierCopy.note(focus), delay: 0.9)
                .padding(.top, 30)
            if focus.blockedOpens > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    WrapCount(target: focus.blockedOpens, delay: 1.8, size: 64, color: tone)
                    Text("times NoFeed already stopped the feed for you")
                        .font(.system(size: 16))
                        .foregroundStyle(WrapPalette.soft(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 26)
                .wrapReveal(1.7)
            }
        }
    }

    private func note(_ text: Text, delay: Double) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(tone).frame(width: 3)
            text
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(WrapPalette.soft(0.9))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
        .wrapReveal(delay)
    }

    private func stat(_ value: Text, _ label: LocalizedStringKey, delay: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            value
                .font(.system(size: 26, weight: .medium).monospacedDigit())
                .foregroundStyle(tone)
            Text(label)
                .font(.system(size: 16))
                .foregroundStyle(WrapPalette.soft(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .wrapReveal(delay)
    }
}

/// What card 1 says to each tier. Approved 2026-12-26.
enum WrapTierCopy {
    static func title(_ tier: WrapFocusTier) -> LocalizedStringKey {
        switch tier {
        case .freshStart: return "Your quiet year starts now."
        case .firstSteps: return "You took the first step."
        case .building: return "You’re building something."
        case .steady: return "Focus is part of your week now."
        case .allIn: return "You made quiet a habit."
        }
    }

    /// One short label, for the summary card.
    static func name(_ tier: WrapFocusTier) -> LocalizedStringKey {
        switch tier {
        case .freshStart: return "Fresh start"
        case .firstSteps: return "First steps"
        case .building: return "Building"
        case .steady: return "Steady"
        case .allIn: return "All in"
        }
    }

    static func note(_ focus: WrapFocusYear) -> Text {
        let days = focus.daysShowedUp
        let hours = FocusHours.text(focus.focusMinutes)
        let next = String(focus.year + 1)
        let streak = focus.bestStreak > 1
            ? Text(" ") + Text("Your best run was ^[\(focus.bestStreak) day](inflect: true) in a row.")
            : Text(verbatim: "")
        switch focus.tier {
        case .freshStart:
            return Text("You haven’t finished a session yet. Start with just 25 minutes: the apps that pull at you stay closed until it ends.")
        case .firstSteps:
            return Text("^[\(days) day](inflect: true), \(hours) of focus. Small, but real. Two sessions a week would make \(next) your biggest year yet.")
        case .building:
            return Text("^[\(days) day](inflect: true) of focus this year. A month of focus days is within reach.") + streak
        case .steady:
            return focus.oneDayInEvery <= 7
                ? Text("^[\(days) day](inflect: true), \(hours) of focus. That’s more than one day in every week of the year.")
                : Text("^[\(days) day](inflect: true), \(hours) of focus. That’s one day in every \(focus.oneDayInEvery), all year.")
        case .allIn:
            return Text("^[\(days) day](inflect: true): \(focus.percentOfDays)% of the days in your year had a focus session in them.") + streak
        }
    }
}

/// "48 hrs" or "35 min", for a whole year of focus.
enum FocusHours {
    static func text(_ minutes: Int) -> String {
        minutes >= 60 ? hrs(minutes / 60) : String(localized: "\(minutes) min")
    }

    /// "1 hr", "316 hrs", "1,003 hrs": the Wrap's one way of writing hours.
    static func hrs(_ hours: Int) -> String {
        hours == 1 ? String(localized: "1 hr") : String(localized: "\(hours.formatted()) hrs")
    }

    /// The unit alone, beside a number that counts up.
    static func unit(_ hours: Int) -> LocalizedStringKey { hours == 1 ? "hr" : "hrs" }
}

// MARK: - 2. The other side

struct WrapOtherSideCard: View {
    let tone: Color
    @State private var light = 1.0

    var body: some View {
        WrapCard {
            WrapEclipse(tone: tone, size: 200, light: light)
                .frame(maxWidth: .infinity)
                .onAppear { withAnimation(.easeInOut(duration: 2.6).delay(0.3)) { light = 0.15 } }
            Text("Now, the other side.")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .padding(.top, 40)
                .wrapReveal(0.6)
            Text("Here’s where the rest of your time went.")
                .font(.system(size: 19))
                .foregroundStyle(WrapPalette.soft(0.75))
                .padding(.top, 10)
                .wrapReveal(1.4)
        }
    }
}

// MARK: - 3. Top 5

struct WrapTopFiveCard: View {
    let data: WrapScreenTime
    let tone: Color
    let icon: WrapIcon

    var body: some View {
        WrapCard(eyebrow: "\(String(data.year)) ON YOUR IPHONE",
                 footnote: WrapFootnote.estimate(data)) {
            Text("Your top 5 apps")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .wrapReveal(0.1)

            VStack(spacing: 14) {
                ForEach(Array(data.topApps.enumerated()), id: \.element.id) { rank, app in
                    row(rank: rank, app: app)
                        // #5 first, up to #2; #1 last of all, and only as a teaser.
                        .wrapReveal(rank == 0 ? 4.6 : 0.6 + Double(data.topApps.count - 1 - rank) * 0.9)
                }
            }
            .padding(.top, 30)
        }
    }

    @ViewBuilder
    private func row(rank: Int, app: WrapApp) -> some View {
        HStack(spacing: 14) {
            Text("\(rank + 1)")
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(rank == 0 ? tone : WrapPalette.soft(0.6))
                .frame(width: 22, alignment: .leading)
            if rank == 0 {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tone.opacity(0.25))
                    .frame(width: 48, height: 48)
                    .overlay(Text(verbatim: "?").font(.system(size: 22, weight: .semibold)).foregroundStyle(tone))
                Text("Your #1 is next")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(WrapPalette.soft(0.75))
                Spacer()
            } else {
                icon(app, 48)
                Text(app.name)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(WrapPalette.ink)
                    .lineLimit(1)
                Spacer()
                Text(FocusHours.hrs(data.yearHours(app)))
                    .font(.system(size: 17).monospacedDigit())
                    .foregroundStyle(WrapPalette.soft(0.75))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 4. Your #1

struct WrapNumberOneCard: View {
    let data: WrapScreenTime
    let tone: Color
    let icon: WrapIcon

    var body: some View {
        let app = data.topApps[0]
        let minutes = data.yearMinutes(app)
        let hours = data.yearHours(app)
        WrapCard(eyebrow: "YOUR #1", footnote: WrapFootnote.estimate(data)) {
            HStack(spacing: 16) {
                icon(app, 72)
                    // A drawn halo, not .shadow: a shadow is re-rendered
                    // off-screen on every frame of the card's fade-in.
                    .background(
                        Circle().fill(RadialGradient(colors: [tone.opacity(0.45), tone.opacity(0)],
                                                     center: .center, startRadius: 20, endRadius: 64))
                            .frame(width: 128, height: 128)
                    )
                Text(app.name)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(WrapPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .wrapReveal(0.2)

            // Minutes first: the biggest true number is the one that lands.
            Text("About \(Int(data.minutesPerDay(app).rounded())) min a day added up to")
                .font(.system(size: 18))
                .foregroundStyle(WrapPalette.soft(0.75))
                .padding(.top, 30)
                .wrapReveal(0.6)
            // Added up a month at a time: twelve steps the eye can follow.
            WrapYearTally(target: minutes, year: data.year, delay: 1.0, size: 88, tone: tone)
                .padding(.top, 4)
                .wrapReveal(0.8)
            Text("minutes in \(String(data.year))")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(WrapPalette.soft(0.75))
                .padding(.top, 16)
                .wrapReveal(4.0)

            HStack(spacing: 10) {
                Text(verbatim: "=")
                    .foregroundStyle(WrapPalette.soft(0.5))
                Text(FocusHours.hrs(hours))
                    .foregroundStyle(WrapPalette.ink)
                if hours >= 24 {
                    Text(verbatim: "=")
                        .foregroundStyle(WrapPalette.soft(0.5))
                    Text("^[\(hours / 24) full day](inflect: true)")
                        .foregroundStyle(tone)
                }
            }
            .font(.system(size: 26, weight: .medium).monospacedDigit())
            .padding(.top, 22)
            // After December.
            .wrapReveal(4.3)
        }
    }
}

// MARK: - 5. All five, as a roadmap

/// One number, converted in front of you: minutes, then hours, then days, then
/// what those days mean. Each conversion is staged the same way so the eye
/// learns it once: an operator chip drops into the number, the number rolls to
/// its new value, the unit flips, and the field underneath regroups — hundreds
/// of minute-dots fly into hour clusters, which grow into calendar days, which
/// light up as the days you could have back. A trail across the top keeps the
/// whole route visible: 60,225 min → 1,004 hrs → 41 days.
struct WrapRoadmapCard: View {
    let data: WrapScreenTime
    let tone: Color

    private enum Unit: Int { case minutes, hours, days }

    @State private var number = 0
    @State private var unit = Unit.minutes
    @State private var stage = 0.0          // field: 0 minutes, 1 hours, 2 days
    @State private var lit = 0.0            // day tiles lit in the tone
    @State private var fieldIn = 0.0        // minute-dots faded in
    @State private var chip: String?
    @State private var chipLanded = false
    @State private var crumbs = 0
    @State private var landed = false       // the final number, in the tone
    @State private var pulse = false
    @State private var insight = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var days: Int { data.totalYearDays }
    private var reachesDays: Bool { days >= 1 }
    /// Tiles drawn for the days: one per day, capped at nine calendar rows.
    private var tiles: Int { min(max(reachesDays ? days : data.totalYearHours, 1), 63) }

    var body: some View {
        WrapCard(eyebrow: "ALL FIVE TOGETHER", footnote: WrapFootnote.estimate(data)) {
            trail
                .wrapReveal(0.1)

            ZStack(alignment: .topTrailing) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // Steps between values as a whole, every digit together
                    // (see `WrapSteppedNumber`).
                    WrapSteppedNumber(value: number, size: 88, color: landed ? tone : WrapPalette.ink)
                    Text(unitLabel(unit))
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(landed ? tone : WrapPalette.soft(0.85))
                        .id(unit)
                        .transition(.push(from: .bottom))
                }
                .scaleEffect(pulse ? 1.05 : 1, anchor: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

                if let chip {
                    Text(verbatim: chip)
                        .font(.system(size: 17, weight: .semibold).monospacedDigit())
                        .foregroundStyle(WrapPalette.ground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(tone))
                        .scaleEffect(chipLanded ? 0.4 : 1)
                        .offset(x: chipLanded ? -80 : 0, y: chipLanded ? 46 : -6)
                        .opacity(chipLanded ? 0 : 1)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .padding(.top, 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(data.totalYearMinutes.formatted()) minutes, \(FocusHours.hrs(data.totalYearHours)), ^[\(days) day](inflect: true)"))

            UnitField(stage: stage, lit: lit, fieldIn: fieldIn, tiles: tiles, tone: tone)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 300)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 6) {
                if insight >= 1 {
                    Text(reachesDays
                         ? "^[\(days) day](inflect: true) you could have back from distractions."
                         : "\(FocusHours.hrs(data.totalYearHours)) you could have back from distractions.")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(WrapPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .offset(y: 12)))
                }
                if insight >= 2 {
                    Text("That’s \(data.percentOfYear)% of your whole year, asleep or awake.")
                        .font(.system(size: 16))
                        .foregroundStyle(tone)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .offset(y: 12)))
                }
            }
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .task { await play() }
    }

    // MARK: Trail

    private var trail: some View {
        HStack(spacing: 8) {
            crumb(Text("\(data.totalYearMinutes.formatted()) min"), shown: crumbs >= 1)
            arrow(shown: crumbs >= 2)
            crumb(Text(FocusHours.hrs(data.totalYearHours)), shown: crumbs >= 2)
            if reachesDays {
                arrow(shown: crumbs >= 3)
                crumb(Text("^[\(days) day](inflect: true)"), shown: crumbs >= 3, highlight: true)
            }
        }
        .font(.system(size: 14, weight: .medium).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityHidden(true)
    }

    private func crumb(_ text: Text, shown: Bool, highlight: Bool = false) -> some View {
        text
            .foregroundStyle(highlight && landed ? tone : WrapPalette.soft(0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(WrapPalette.soft(shown ? 0.08 : 0)))
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.8)
    }

    private func arrow(shown: Bool) -> some View {
        Image(systemName: "arrow.right")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(WrapPalette.soft(0.45))
            .opacity(shown ? 1 : 0)
    }

    private func unitLabel(_ unit: Unit) -> LocalizedStringKey {
        switch unit {
        case .minutes: return "minutes"
        case .hours: return data.totalYearHours == 1 ? "hr" : "hrs"
        case .days: return days == 1 ? "day" : "days"
        }
    }

    // MARK: The sequence

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func play() async {
        if reduceMotion {
            number = reachesDays ? days : data.totalYearHours
            unit = reachesDays ? .days : .hours
            stage = reachesDays ? 2 : 1
            lit = Double(tiles); fieldIn = 1; crumbs = 3; landed = true; insight = 2
            return
        }
        await wait(0.35)
        // 1. Minutes: the five apps added one at a time, while the minute-dots
        //    fill in. Five sums you can read, ending on the total.
        withAnimation(.easeOut(duration: 0.4)) { crumbs = 1 }
        withAnimation(.easeOut(duration: 1.5)) { fieldIn = 1 }
        let apps = Array(data.topApps.prefix(5))
        var sum = 0
        let sums = apps.indices.map { index -> Int in
            sum += data.yearMinutes(apps[index])
            return index == apps.count - 1 ? data.totalYearMinutes : sum
        }
        for next in WrapStep.rolling(sums, after: 0) {
            withAnimation(WrapStep.animation) { number = next }
            await WrapStep.pause()
        }
        await wait(0.6)
        // 2. ÷ 60: the minutes become hours.
        await convert(chip: "÷ 60", to: data.totalYearHours, unit: .hours, stage: 1, crumbs: 2)
        guard reachesDays else { return await finish() }
        await wait(0.35)
        // 3. ÷ 24: the hours become days.
        await convert(chip: "÷ 24", to: days, unit: .days, stage: 2, crumbs: 3)
        await wait(0.25)
        await finish()
    }

    private func convert(chip label: String, to value: Int, unit nextUnit: Unit, stage target: Double, crumbs step: Int) async {
        chipLanded = false
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { chip = label }
        await wait(0.4)
        withAnimation(.easeIn(duration: 0.25)) { chipLanded = true }
        await wait(0.2)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { pulse = true }
        // The field underneath regroups under the falling number.
        withAnimation(.easeInOut(duration: 0.9)) { stage = target }
        // The number is cut down in front of you: four quick drops, each a
        // fraction of the last, the fourth landing on the answer, where the
        // unit turns over with it.
        let from = Double(max(number, 1)), to = Double(max(value, 1))
        let cuts = WrapStep.rolling((1...4).map { cut in
            cut == 4 ? value : Int((from * pow(to / from, Double(cut) / 4)).rounded())
        }, after: number)
        for cut in 1...4 {
            let last = cut == 4
            let next = cuts[cut - 1]
            withAnimation(WrapStep.animation) {
                number = next
                if last { unit = nextUnit; crumbs = step }
            }
            await WrapStep.pause()
            if cut == 1 { withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { pulse = false } }
        }
        await wait(0.45)
        chip = nil
    }

    /// The number lands in the tone, the days light up one by one, and the
    /// sentence that is the point of the card comes in.
    private func finish() async {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { pulse = true; landed = true }
        await wait(0.18)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { pulse = false }
        withAnimation(.easeInOut(duration: 1.4)) { lit = Double(tiles) }
        await wait(0.4)
        withAnimation(.easeOut(duration: 0.5)) { insight = 1 }
        await wait(0.8)
        withAnimation(.easeOut(duration: 0.5)) { insight = 2 }
    }

    // MARK: Pieces

    /// The field under the number. Every particle has a place in three layouts:
    /// a fine grid of minute-dots, a 7-wide grid of hour clusters, and the same
    /// grid as calendar-day tiles. `stage` moves them between layouts; the
    /// particles that are not a tile's own fade as they fold into it.
    private struct UnitField: View, Animatable {
        var stage: Double
        var lit: Double
        var fieldIn: Double
        let tiles: Int
        let tone: Color

        var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
            get { AnimatablePair(AnimatablePair(stage, lit), fieldIn) }
            set { stage = newValue.first.first; lit = newValue.first.second; fieldIn = newValue.second }
        }

        private static let particles = 420
        private static let fineColumns = 21

        var body: some View {
            Canvas(rendersAsynchronously: true) { context, size in
                let fine = size.width / CGFloat(Self.fineColumns)
                let cell = min(size.width / 7, size.height / CGFloat(max(1, (tiles + 6) / 7)))
                let gridWidth = cell * 7
                let originX = (size.width - gridWidth) / 2
                let visibleDots = Int(Double(Self.particles) * fieldIn)
                let foldAlpha = max(0, 1 - stage * 1.4)
                var folding = Path(), tilesDim = Path(), halos = Path(), litTiles = Path()

                for dot in 0..<Self.particles where dot < visibleDots {
                    let group = dot % tiles
                    let isTile = dot < tiles

                    let fineCenter = CGPoint(x: (CGFloat(dot % Self.fineColumns) + 0.5) * fine,
                                             y: (CGFloat(dot / Self.fineColumns) + 0.5) * fine)
                    let gridCenter = CGPoint(x: originX + (CGFloat(group % 7) + 0.5) * cell,
                                             y: (CGFloat(group / 7) + 0.5) * cell)

                    let center: CGPoint
                    let side: CGFloat
                    let roundness: CGFloat   // 1 is a circle, lower is a rounded square
                    if stage <= 1 {
                        let progress = CGFloat(smooth(stage))
                        center = mix(fineCenter, gridCenter, progress)
                        side = 4 + (cell * 0.32 - 4) * progress
                        roundness = 1
                    } else {
                        let progress = CGFloat(smooth(stage - 1))
                        center = gridCenter
                        side = cell * 0.32 + (cell * 0.80 - cell * 0.32) * progress
                        roundness = 1 - 0.55 * progress
                    }

                    // Folding dots all share one alpha; skip them once gone.
                    if !isTile && foldAlpha <= 0.01 { continue }

                    let rect = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
                    let shape = Path(roundedRect: rect, cornerRadius: side / 2 * roundness)
                    if !isTile {
                        folding.addPath(shape)
                    } else if Double(group) < lit {
                        let halo = rect.insetBy(dx: -side * 0.14, dy: -side * 0.14)
                        halos.addPath(Path(roundedRect: halo, cornerRadius: halo.width / 2 * roundness))
                        litTiles.addPath(shape)
                    } else {
                        tilesDim.addPath(shape)
                    }
                }

                // Four fills a frame, however many dots: every dot of one look
                // goes into one path, instead of one draw call per dot.
                let dim = WrapPalette.soft(stage > 1.5 ? 0.22 : 0.8)
                context.fill(folding, with: .color(WrapPalette.soft(0.8).opacity(foldAlpha)))
                context.fill(tilesDim, with: .color(dim))
                context.fill(halos, with: .color(tone.opacity(0.22)))
                context.fill(litTiles, with: .color(tone))
            }
            .accessibilityHidden(true)
        }

        private func smooth(_ value: Double) -> Double {
            let clamped = min(max(value, 0), 1)
            return clamped * clamped * (3 - 2 * clamped)
        }

        private func mix(_ from: CGPoint, _ to: CGPoint, _ amount: CGFloat) -> CGPoint {
            CGPoint(x: from.x + (to.x - from.x) * amount, y: from.y + (to.y - from.y) * amount)
        }
    }
}

// MARK: - How often

/// How often the five pulled you in, not just how long. Screen Time counts a
/// pickup when the iPhone is picked up and the app is the first thing opened,
/// so the card says exactly that rather than "opens".
struct WrapPickupsCard: View {
    let data: WrapScreenTime
    let tone: Color
    let icon: WrapIcon
    /// Apps added to the total so far, 0–5.
    @State private var added = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The total after each app is added; the last is the year's whole count.
    private var running: [Int] {
        var sum = 0
        return WrapStep.rolling(data.topApps.indices.map { index in
            sum += data.yearPickups(data.topApps[index])
            return index == data.topApps.count - 1 ? data.totalYearPickups : sum
        }, after: 0)
    }

    var body: some View {
        let most = Double(max(1, data.topApps.map { data.yearPickups($0) }.max() ?? 1))
        let shown = added == 0 ? 0 : running[added - 1]
        WrapCard(eyebrow: "HOW OFTEN", footnote: WrapFootnote.estimate(data)) {
            Text("You picked up your iPhone and went straight to them")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(WrapPalette.soft(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .wrapReveal(0.1)
            // No "~" on the numbers: every Screen Time card already says, in its
            // footnote, that its figures are estimates.
            // Added an app at a time, stepping as a whole like cards 4 and 5
            // (see `WrapSteppedNumber`): each app's row comes in as its count
            // joins the total.
            WrapSteppedNumber(value: shown, size: 88)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(data.totalYearPickups.formatted()))
                .padding(.top, 14)
                .wrapReveal(0.2)
            Text("times. About \(data.pickupsPerDay) a day.")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tone)
                .wrapReveal(1.8)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(data.topApps.enumerated()), id: \.element.id) { index, app in
                    let count = data.yearPickups(app)
                    HStack(spacing: 12) {
                        icon(app, 30)
                        GeometryReader { proxy in
                            Capsule().fill(tone.opacity(0.55))
                                .frame(width: max(6, proxy.size.width * Double(count) / most))
                        }
                        .frame(height: 10)
                        Text(count.formatted())
                            .font(.system(size: 15).monospacedDigit())
                            .foregroundStyle(WrapPalette.soft(0.75))
                            .frame(width: 72, alignment: .trailing)
                    }
                    .opacity(index < added ? 1 : 0)
                    .offset(y: index < added ? 0 : 8)
                }
            }
            .padding(.top, 30)
        }
        .task {
            if reduceMotion { added = data.topApps.count; return }
            try? await Task.sleep(for: .seconds(0.6))
            // The pace of card 4's months: quick, but each step lands.
            for next in 1...max(1, data.topApps.count) {
                guard !Task.isCancelled else { return }
                withAnimation(WrapStep.animation) { added = next }
                await WrapStep.pause()
            }
        }
    }
}

// MARK: - 6. At a third

struct WrapAtAThirdCard: View {
    let data: WrapScreenTime
    let tone: Color
    let icon: WrapIcon
    @State private var scale = 1.0

    var body: some View {
        let longest = Double(max(1, data.topApps.map { data.yearHours($0) }.max() ?? 1))
        WrapCard(eyebrow: "NOW IMAGINE \(String(data.year + 1))",
                 footnote: Text("A goal, not a promise: the same apps, at a third of the time.")) {
            Text("The same five, at a third.")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .wrapReveal(0.1)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(data.topApps) { app in
                    let hours = Double(data.yearHours(app))
                    HStack(spacing: 12) {
                        icon(app, 34)
                        GeometryReader { proxy in
                            Capsule()
                                .fill(scale < 1 ? tone : WrapPalette.soft(0.6))
                                .frame(width: max(8, proxy.size.width * hours / longest * scale))
                        }
                        .frame(height: 12)
                        AboutHours(hours: hours * scale)
                            .font(.system(size: 15).monospacedDigit())
                            .foregroundStyle(WrapPalette.soft(0.75))
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }
            .padding(.top, 34)
            .wrapReveal(0.4)
            .onAppear { withAnimation(.easeInOut(duration: 1.8).delay(1.6)) { scale = 1.0 / 3 } }
        }
    }
}

/// "316 hrs" counting down to "105 hrs" as the bars shrink. Animatable, so
/// SwiftUI only redraws the digits each frame. `.contentTransition(.numericText())`
/// looked similar but blurred every in-between value on the CPU, five labels
/// at once: the most expensive thing in the whole Wrap, found with Time Profiler.
private struct AboutHours: View, Animatable {
    var hours: Double
    var animatableData: Double {
        get { hours }
        set { hours = newValue }
    }
    var body: some View { Text(FocusHours.hrs(Int(hours.rounded()))) }
}

// MARK: - 7. The days back

struct WrapDaysBackCard: View {
    let data: WrapScreenTime
    let tone: Color
    @State private var filled = 0.0

    var body: some View {
        WrapCard(eyebrow: "IN \(String(data.year + 1))") {
            Text("You’d get back")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(WrapPalette.soft(0.85))
                .wrapReveal(0.1)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if data.daysBackAtAThird >= 1 {
                    WrapSteppedCount(target: data.daysBackAtAThird, delay: 0.5, size: 120, color: tone)
                    Text(data.daysBackAtAThird == 1 ? "day" : "days")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(tone)
                } else {
                    WrapSteppedCount(target: data.hoursBackAtAThird, delay: 0.5, size: 120, color: tone)
                    Text(FocusHours.unit(data.hoursBackAtAThird))
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(tone)
                }
            }
            Text("That’s \(FocusHours.hrs(data.hoursBackAtAThird)) to add back to your year: \(data.minutesBackPerDayAtAThird) min a day.")
                .font(.system(size: 18))
                .foregroundStyle(WrapPalette.soft(0.8))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .wrapReveal(1.8)

            WrapYearField(filled: filled, total: WrapSeason.daysIn(data.year + 1), color: tone)
                .padding(.top, 30)
                .onAppear {
                    withAnimation(.easeInOut(duration: 2).delay(2.2)) { filled = Double(data.daysBackAtAThird) }
                }
        }
    }
}

// MARK: - 8. The whole Wrap

struct WrapSummaryCard: View {
    let data: WrapScreenTime?
    let focus: WrapFocusYear?
    let year: Int
    let tone: Color
    let icon: WrapIcon

    var body: some View {
        WrapCard(footnote: data.map(WrapFootnote.estimate), reserve: 84) {
            HStack(spacing: 14) {
                WrapSunrise(tone: tone, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "NoFeed")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(WrapPalette.soft(0.75))
                    Text("\(String(year)) Wrapped")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(WrapPalette.ink)
                }
            }
            .wrapReveal(0.1)

            VStack(alignment: .leading, spacing: 0) {
                if let focus, focus.tier != .freshStart {
                    line(Text("^[\(focus.daysShowedUp) day](inflect: true)"),
                         "with NoFeed · \(Text(WrapTierCopy.name(focus.tier)))", delay: 0.5)
                    line(Text(FocusHours.text(focus.focusMinutes)), "of focus", delay: 0.8)
                }
                if let data, data.hasEnough {
                    HStack(spacing: 12) {
                        icon(data.topApps[0], 30)
                        Text(data.topApps[0].name)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(WrapPalette.ink)
                            .lineLimit(1)
                        Spacer()
                        Text(FocusHours.hrs(data.yearHours(data.topApps[0])))
                            .font(.system(size: 18).monospacedDigit())
                            .foregroundStyle(WrapPalette.soft(0.75))
                    }
                    .padding(.vertical, 14)
                    .wrapReveal(1.1)
                    divider
                    line(Text(FocusHours.hrs(data.totalYearHours)), "in your top 5", delay: 1.4)
                    if data.totalYearPickups > 0 {
                        line(Text(data.totalYearPickups.formatted()), "times you went straight to them", delay: 1.55)
                    }
                    line(Text("+^[\(max(1, data.daysBackAtAThird)) day](inflect: true)").foregroundColor(tone),
                         "back in \(String(year + 1)) at a third", delay: 1.7)
                }
            }
            .padding(.top, 34)

            Text("Start \(String(year + 1)) with a session.")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [WrapPalette.dawn, tone],
                                                startPoint: .leading, endPoint: .trailing))
                .padding(.top, 34)
                .wrapReveal(2.2)
        }
        .background(alignment: .bottom) {
            WrapRisingLight(tone: tone)
                .frame(height: 420)
                .offset(y: 120)
        }
    }

    private var divider: some View {
        Rectangle().fill(WrapPalette.soft(0.12)).frame(height: 1)
    }

    private func line(_ value: Text, _ label: LocalizedStringKey, delay: Double) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                value
                    .font(.system(size: 24, weight: .medium).monospacedDigit())
                    .foregroundStyle(WrapPalette.ink)
                Text(label)
                    .font(.system(size: 16))
                    .foregroundStyle(WrapPalette.soft(0.75))
                Spacer()
            }
            .padding(.vertical, 14)
            divider
        }
        .wrapReveal(delay)
    }
}

// MARK: - Not enough Screen Time yet

struct WrapNotEnoughCard: View {
    let year: Int
    let tone: Color

    var body: some View {
        WrapCard {
            WrapEclipse(tone: tone, size: 160, light: 0.4)
                .frame(maxWidth: .infinity)
            Text("Screen Time hasn’t kept enough of \(String(year)) to wrap yet.")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(WrapPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 36)
                .wrapReveal(0.3)
            Text("iOS keeps a few weeks of app use. Come back in a few days and your top 5 will be here.")
                .font(.system(size: 17))
                .foregroundStyle(WrapPalette.soft(0.75))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .wrapReveal(0.8)
        }
    }
}

enum WrapFootnote {
    static func estimate(_ data: WrapScreenTime) -> Text {
        Text("Estimated from the ^[\(data.measuredDays) day](inflect: true) of Screen Time iOS still keeps. It never leaves your iPhone.")
    }
}

// MARK: - Cards 2–9, one at a time

/// Card `index` (1–8, i.e. cards 2–9) of the Story. The app's player asks the
/// NoFeedReport extension for one card at a time and draws it in its own frame;
/// the DEBUG preview draws the same view from demo data.
///
/// When Screen Time has too little to wrap, every one of these slots shows the
/// same "not enough yet" card: the app cannot know (the numbers never leave the
/// extension), so the first slot animates it in and the rest hold it still.
struct WrapScreenTimeCard: View {
    let index: Int
    let data: WrapScreenTime
    let focus: WrapFocusYear?
    let tone: Color
    var icon: WrapIcon = wrapInitialIcon

    var body: some View {
        card.wrapBackdrop(index, tone: tone)
    }

    @ViewBuilder
    private var card: some View {
        if !data.hasEnough {
            WrapNotEnoughCard(year: data.year, tone: tone)
                .environment(\.wrapStill, index > 1)
        } else {
            switch index {
            case 1: WrapOtherSideCard(tone: tone)
            case 2: WrapTopFiveCard(data: data, tone: tone, icon: icon)
            case 3: WrapNumberOneCard(data: data, tone: tone, icon: icon)
            case 4: WrapRoadmapCard(data: data, tone: tone)
            case 5: WrapPickupsCard(data: data, tone: tone, icon: icon)
            case 6: WrapAtAThirdCard(data: data, tone: tone, icon: icon)
            case 7: WrapDaysBackCard(data: data, tone: tone)
            default: WrapSummaryCard(data: data, focus: focus, year: data.year, tone: tone, icon: icon)
            }
        }
    }
}
