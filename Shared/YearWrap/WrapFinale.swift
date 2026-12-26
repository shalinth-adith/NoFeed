//
//  WrapFinale.swift
//  NoFeed (shared: app + NoFeedReport)
//
//  The summary card's sunrise: the light the whole Story has been rising towards.
//

import SwiftUI

// MARK: - The finale

/// The NoFeed mark as the sun coming up: it lights from dim to full as the
/// summary arrives, and one ring of light leaves it, once. No confetti: the
/// Story has been quiet, and its peak should be warm, not loud.
struct WrapSunrise: View {
    let tone: Color
    var size: CGFloat = 56
    @State private var lit = false
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WrapEclipse(tone: tone, size: size, light: lit ? 1 : 0.3)
            .background {
                Circle()
                    .stroke(WrapPalette.dawn.opacity(ring ? 0 : 0.8), lineWidth: 2)
                    .frame(width: size * 0.5, height: size * 0.5)
                    .scaleEffect(ring ? 3.2 : 1)
            }
            .onAppear {
                if reduceMotion { lit = true; return }
                withAnimation(.easeOut(duration: 1.6).delay(0.2)) { lit = true }
                withAnimation(.easeOut(duration: 1.8).delay(0.9)) { ring = true }
            }
    }
}

/// Specks of warm light drifting up from the horizon behind the summary. One
/// Canvas, one batched fill per colour, redrawn by a TimelineView that only
/// runs while the card is on screen.
struct WrapRisingLight: View {
    let tone: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private struct Speck {
        let across: Double, speed: Double, size: Double, phase: Double, warm: Bool
    }

    private static let specks: [Speck] = (0..<34).map { index in
        // A fixed scatter (golden-ratio steps), so the field looks the same each time.
        let step = Double(index) * 0.618_033_988_75
        return Speck(across: step.truncatingRemainder(dividingBy: 1),
                     speed: 0.05 + (step * 7).truncatingRemainder(dividingBy: 1) * 0.07,
                     size: 1.5 + (step * 13).truncatingRemainder(dividingBy: 1) * 2.5,
                     phase: (step * 3).truncatingRemainder(dividingBy: 1),
                     warm: index % 3 != 0)
    }

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(start)
                // Drawn in step, not asynchronously: inside the Screen Time
                // view an async Canvas held back the summary's first frame,
                // which showed as a black second as card 9 arrived. 34 dots
                // cost nothing to draw on the spot.
                Canvas { context, size in
                    var warm = Path(), cool = Path()
                    for speck in Self.specks {
                        let rise = (speck.phase + elapsed * speck.speed).truncatingRemainder(dividingBy: 1)
                        let top = size.height * (1 - rise)
                        let left = size.width * speck.across + sin((elapsed + speck.phase * 6) * 0.8) * 8
                        let radius = speck.size * (0.6 + 0.4 * sin(rise * .pi))
                        let dot = CGRect(x: left - radius, y: top - radius, width: radius * 2, height: radius * 2)
                        if speck.warm { warm.addEllipse(in: dot) } else { cool.addEllipse(in: dot) }
                    }
                    // Fade the field in from the horizon and out towards the text.
                    context.opacity = min(1, elapsed / 1.5) * 0.7
                    context.fill(warm, with: .color(WrapPalette.dawn))
                    context.fill(cool, with: .color(tone))
                }
                .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
