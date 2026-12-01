//
//  MoonGardenView.swift
//  NoFeed (shared: app + NoFeedWidget)
//
//  Draws a `MoonGarden`: a night sky with the eclipse moon, a low hill, the
//  week's plants (one per day, in seven patches) and a few fireflies. Drawn in code with `Canvas`, so the same
//  view renders in the app, the widget and the share card, at any size.
//
//  Everything is deterministic: a plant's place, height and lean come from
//  its day's seed, so the garden looks the same every time it is drawn and
//  a new session grows that day's plant without moving the others.
//
//  Same look as the rest of NoFeed: always night, literal hex (widgets and
//  ImageRenderer resolve adaptive colours unreliably), one tone per plant, no
//  confetti.
//

import SwiftUI

struct MoonGardenView: View {
    /// `garden`: the week, one plant per day. `single`: today's plant alone,
    /// larger (the small widget, where seven are too many to read).
    enum Style { case garden, single }

    let garden: MoonGarden
    /// The moon's ring, normally the active profile's tone.
    var moonHex: String = "7C93E8"
    var style: Style = .garden
    /// Which day is today: its patch holds a seed until its first session.
    var today: Date = Date()

    private static let skyTop = Color(hex: "07080A")
    private static let skyBottom = Color(hex: "12151F")
    private static let hill = Color(hex: "0D1017")
    private static let hillEdge = Color(hex: "1C2130")
    private static let firefly = Color(hex: "F1E7AE")

    var body: some View {
        Canvas { context, size in
            drawSky(&context, size)
            drawMoon(&context, size)
            drawHill(&context, size)
            drawPlants(&context, size)
            drawFireflies(&context, size)
        }
        .background(Self.skyTop)
        .accessibilityElement()
        .accessibilityLabel(Text(accessibilityText))
    }

    private var starCount: Int {
        style == .single ? 6 : 12
    }

    private var todaysPlant: GardenPlant? { garden.plant(on: today) }

    /// Today's patch (0 to 6) when today falls in this garden's week.
    private var todayIndex: Int? {
        let calendar = Calendar.current
        guard calendar.isDate(today, equalTo: garden.weekStart, toGranularity: .weekOfYear) else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: garden.weekStart),
                                           to: calendar.startOfDay(for: today)).day ?? 0
        return min(max(days, 0), 6)
    }

    private var accessibilityText: String {
        if style == .single {
            guard let plant = todaysPlant else { return String(localized: "Moon garden: today\u{2019}s seed, waiting for a session") }
            return String(localized: "Moon garden: today\u{2019}s plant, grown by \(plant.sessions) sessions")
        }
        if garden.isEmpty { return String(localized: "Moon garden, nothing planted yet this week") }
        return String(localized: "Moon garden: \(garden.plants.count) plants, \(garden.flowerCount) in flower, \(garden.fireflies) fireflies")
    }

    // MARK: - Sky and moon

    private func drawSky(_ context: inout GraphicsContext, _ size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [Self.skyTop, Self.skyBottom]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // A few faint stars, the same ones all week.
        var random = GardenRandom(seed: UInt64(bitPattern: Int64(garden.weekStart.timeIntervalSinceReferenceDate)))
        for _ in 0..<starCount {
            let point = CGPoint(x: random.unit() * size.width, y: random.unit() * size.height * 0.55)
            let radius = 0.5 + random.unit() * 0.7
            context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                width: radius * 2, height: radius * 2)),
                         with: .color(.white.opacity(0.12 + random.unit() * 0.22)))
        }
    }

    private func drawMoon(_ context: inout GraphicsContext, _ size: CGSize) {
        let tone = GardenTone.color(moonHex)
        let radius = min(size.width, size.height) * (style == .single ? 0.08 : 0.11)
        let center = CGPoint(x: size.width * (style == .single ? 0.78 : 0.8), y: size.height * 0.2)
        func circle(_ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        context.fill(circle(radius * 2.4), with: .radialGradient(
            Gradient(stops: [.init(color: tone.opacity(0.35), location: 0.3),
                             .init(color: tone.opacity(0), location: 1)]),
            center: center, startRadius: 0, endRadius: radius * 2.4))
        context.fill(circle(radius), with: .color(tone))
        context.fill(circle(radius * 0.92), with: .color(Color(hex: "080A0E")))
    }

    // MARK: - Ground

    private func groundY(_ x: CGFloat, _ size: CGSize) -> CGFloat {
        // The same curve as the hill, so plants stand on it.
        // Split up: as one expression it is too much for the type checker.
        let t: CGFloat = x / max(size.width, 1)
        let start: CGFloat = size.height * 0.84
        let end: CGFloat = size.height * 0.82
        let control: CGFloat = size.height * 0.74
        let a: CGFloat = (1 - t) * (1 - t) * start
        let b: CGFloat = 2 * (1 - t) * t * control
        let c: CGFloat = t * t * end
        return a + b + c
    }

    private func drawHill(_ context: inout GraphicsContext, _ size: CGSize) {
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: size.height * 0.84))
        hill.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.82),
                          control: CGPoint(x: size.width / 2, y: size.height * 0.74))
        var body = hill
        body.addLine(to: CGPoint(x: size.width, y: size.height))
        body.addLine(to: CGPoint(x: 0, y: size.height))
        body.closeSubpath()
        context.fill(body, with: .color(Self.hill))
        context.stroke(hill, with: .color(Self.hillEdge), lineWidth: 1)
    }

    // MARK: - Plants

    private func drawPlants(_ context: inout GraphicsContext, _ size: CGSize) {
        if style == .single {
            drawSinglePlant(&context, size)
            return
        }
        // Seven patches, Monday (or the region's first day) on the left. A
        // day with no session is bare ground; today's waits as a seed.
        let left = size.width * 0.06, right = size.width * 0.94
        let slot = (right - left) / 7
        func x(_ index: Int, _ random: inout GardenRandom) -> CGFloat {
            left + slot * (CGFloat(index) + 0.5) + (random.unit() - 0.5) * slot * 0.3
        }

        if let index = todayIndex, todaysPlant == nil {
            var random = GardenRandom(seed: UInt64(index + 1))
            drawSeed(&context, size, x: x(index, &random), scale: 0.7)
        } else if garden.isEmpty {
            drawSeed(&context, size, x: size.width * 0.5, scale: 1)
        }

        for plant in garden.plants {
            var random = GardenRandom(seed: plant.seed)
            let px = x(plant.dayIndex, &random)
            let base = CGPoint(x: px, y: groundY(px, size) + 1)
            let height = size.height * stemHeight(plant.stage) * (0.9 + random.unit() * 0.2)
            let lean = (random.unit() - 0.5) * height * 0.3
            let top = CGPoint(x: base.x + lean, y: base.y - height)
            drawPlant(&context, plant.stage, base: base, top: top, height: height,
                      tone: GardenTone.color(plant.accentHex), random: &random)
        }
    }

    /// The small widget: today's plant alone, centred and larger. Before the
    /// day's first session, a seed.
    private func drawSinglePlant(_ context: inout GraphicsContext, _ size: CGSize) {
        let x = size.width * 0.46
        guard let plant = todaysPlant else {
            drawSeed(&context, size, x: x, scale: 1)
            return
        }
        var random = GardenRandom(seed: plant.seed)
        let base = CGPoint(x: x, y: groundY(x, size) + 1)
        let height = size.height * stemHeight(plant.stage) * 1.45
        let top = CGPoint(x: base.x + (random.unit() - 0.5) * height * 0.18, y: base.y - height)
        drawPlant(&context, plant.stage, base: base, top: top, height: height,
                  tone: GardenTone.color(plant.accentHex), random: &random)
    }

    /// A seed in a small mound of soil, faintly lit, waiting: an empty day
    /// looks ready to grow rather than bare.
    private func drawSeed(_ context: inout GraphicsContext, _ size: CGSize, x: CGFloat, scale: CGFloat) {
        let tone = GardenTone.color(moonHex)
        let ground = groundY(x, size)
        let unit = min(size.width, size.height) * scale

        // The mound.
        let moundWidth = unit * 0.22, moundHeight = unit * 0.05
        var mound = Path()
        mound.move(to: CGPoint(x: x - moundWidth / 2, y: ground + 1))
        mound.addQuadCurve(to: CGPoint(x: x + moundWidth / 2, y: ground + 1),
                           control: CGPoint(x: x, y: ground - moundHeight * 2))
        mound.closeSubpath()
        context.fill(mound, with: .color(Color(hex: "1A1E2A")))

        // The seed, and its glow.
        let seed = CGPoint(x: x, y: ground - moundHeight * 0.55)
        let glow = unit * 0.16
        context.fill(Path(ellipseIn: CGRect(x: seed.x - glow, y: seed.y - glow, width: glow * 2, height: glow * 2)),
                     with: .radialGradient(Gradient(colors: [tone.opacity(0.35), tone.opacity(0)]),
                                           center: seed, startRadius: 0, endRadius: glow))
        let r = unit * 0.022
        context.fill(Path(ellipseIn: CGRect(x: seed.x - r * 0.8, y: seed.y - r, width: r * 1.6, height: r * 2)),
                     with: .color(tone))
    }

    private func stemHeight(_ stage: GardenPlant.Stage) -> CGFloat {
        switch stage {
        case .sprout: return 0.07
        case .leaf: return 0.16
        case .bud: return 0.25
        case .flower: return 0.34
        }
    }

    private func drawPlant(_ context: inout GraphicsContext, _ stage: GardenPlant.Stage,
                           base: CGPoint, top: CGPoint, height: CGFloat, tone: Color,
                           random: inout GardenRandom) {
        let width = max(1, height * 0.035)

        // Stem: a gentle curve, bowed the way it leans.
        var stem = Path()
        stem.move(to: base)
        stem.addQuadCurve(to: top, control: CGPoint(x: (base.x + top.x) / 2 - (top.x - base.x) * 0.6,
                                                    y: (base.y + top.y) / 2))
        context.stroke(stem, with: .color(tone.opacity(0.5)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round))

        // Leaves from leaf stage on: two, then a third on taller plants.
        if stage >= .leaf {
            let leaves = stage >= .bud ? 3 : 2
            for leaf in 0..<leaves {
                let t = 0.3 + CGFloat(leaf) * 0.22
                let point = CGPoint(x: base.x + (top.x - base.x) * t, y: base.y + (top.y - base.y) * t)
                let side: CGFloat = leaf.isMultiple(of: 2) ? 1 : -1
                drawLeaf(&context, at: point, length: height * 0.22, side: side, tone: tone)
            }
        } else {
            // A sprout: two tiny leaves at the tip.
            drawLeaf(&context, at: top, length: height * 0.55, side: 1, tone: tone)
            drawLeaf(&context, at: top, length: height * 0.55, side: -1, tone: tone)
        }

        switch stage {
        case .bud:
            let r = height * 0.07
            context.fill(Path(ellipseIn: CGRect(x: top.x - r * 0.75, y: top.y - r * 1.4, width: r * 1.5, height: r * 2)),
                         with: .color(tone.opacity(0.9)))
        case .flower:
            drawFlower(&context, at: top, radius: height * 0.13, tone: tone, random: &random)
        default:
            break
        }
    }

    private func drawLeaf(_ context: inout GraphicsContext, at point: CGPoint, length: CGFloat,
                          side: CGFloat, tone: Color) {
        var leaf = Path()
        let tip = CGPoint(x: point.x + side * length, y: point.y - length * 0.45)
        leaf.move(to: point)
        leaf.addQuadCurve(to: tip, control: CGPoint(x: point.x + side * length * 0.45, y: point.y - length * 0.6))
        leaf.addQuadCurve(to: point, control: CGPoint(x: point.x + side * length * 0.6, y: point.y + length * 0.05))
        context.fill(leaf, with: .color(tone.opacity(0.62)))
    }

    /// A day's fifth session opens the bloom into the eclipse: NoFeed's mark,
    /// a ring of light with a dark disc over it, on a short crown of petals.
    /// Proportions follow `EclipseMark` (corona, ring, disc), with the disc
    /// a little smaller so the ring still reads at widget size.
    private func drawFlower(_ context: inout GraphicsContext, at center: CGPoint, radius: CGFloat,
                            tone: Color, random: inout GardenRandom) {
        func circle(_ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        // The corona: the one place the garden lights up.
        let corona = radius * 3.2
        context.fill(circle(corona), with: .radialGradient(
            Gradient(stops: [.init(color: tone.opacity(0.55), location: 0.34),
                             .init(color: tone.opacity(0.10), location: 0.62),
                             .init(color: tone.opacity(0), location: 0.76)]),
            center: center, startRadius: 0, endRadius: corona))

        // Petals, half hidden behind the ring, so it is still a flower.
        let turn = random.unit() * .pi
        for petal in 0..<6 {
            let angle = turn + CGFloat(petal) * 2 * .pi / 6
            let petalCenter = CGPoint(x: center.x + cos(angle) * radius * 1.05,
                                      y: center.y + sin(angle) * radius * 1.05)
            context.fill(Path(ellipseIn: CGRect(x: petalCenter.x - radius * 0.42, y: petalCenter.y - radius * 0.42,
                                                width: radius * 0.84, height: radius * 0.84)),
                         with: .color(tone.opacity(0.55)))
        }

        // The eclipse: the lit ring, and the disc that covers it.
        context.fill(circle(radius), with: .color(tone))
        context.fill(circle(radius * 0.84), with: .color(Color(hex: "080A0E")))
    }

    // MARK: - Fireflies

    private func drawFireflies(_ context: inout GraphicsContext, _ size: CGSize) {
        guard garden.fireflies > 0 else { return }
        // A few at most in the single style, or they crowd the one plant.
        let count = style == .single ? min(garden.fireflies, 3) : garden.fireflies
        var random = GardenRandom(seed: UInt64(bitPattern: Int64(garden.weekStart.timeIntervalSinceReferenceDate)) &+ 7)
        let dot = max(1.2, min(size.width, size.height) * 0.012)
        for _ in 0..<count {
            let point = CGPoint(x: size.width * (0.06 + random.unit() * 0.88),
                                y: size.height * (0.42 + random.unit() * 0.3))
            context.fill(Path(ellipseIn: CGRect(x: point.x - dot * 4, y: point.y - dot * 4, width: dot * 8, height: dot * 8)),
                         with: .radialGradient(Gradient(colors: [Self.firefly.opacity(0.35), Self.firefly.opacity(0)]),
                                               center: point, startRadius: 0, endRadius: dot * 4))
            context.fill(Path(ellipseIn: CGRect(x: point.x - dot, y: point.y - dot, width: dot * 2, height: dot * 2)),
                         with: .color(Self.firefly))
        }
    }
}

// MARK: - Helpers

/// Profile tones as the rest of NoFeed draws them, including the remap of the
/// old saturated defaults (see `ZTheme.tone(forHex:)`, which the widget cannot
/// see).
enum GardenTone {
    static func color(_ hex: String?) -> Color {
        switch (hex ?? "").uppercased() {
        case "1A3FA8", "5C6BFA", "244FC4", "": return Color(hex: "7C93E8")
        case "34C759", "30D158": return Color(hex: "7FBE9A")
        case "FF9F0A", "FF9F40", "FFB257": return Color(hex: "D6A85C")
        default: return Color(hex: hex!)
        }
    }
}

/// SplitMix64: the same numbers for the same seed on every draw.
struct GardenRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A number in 0..<1.
    mutating func unit() -> CGFloat { CGFloat(next() >> 11) / CGFloat(1 << 53) }
}
