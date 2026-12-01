//
//  PlantGlyph.swift
//  NoFeedWatch + NoFeedWatchWidget
//
//  Today's Moon Garden plant, drawn small enough for a watch face: a seed,
//  then a sprout, leaves and a bud as the day's sessions add up, and at the
//  fifth the bloom opens into the eclipse (a lit ring over a dark disc), the
//  same rule as the iPhone's garden (`GardenPlant.stage(forSessions:)`).
//
//  Plain shapes, not the iPhone's Canvas garden: a complication is often
//  tinted to one colour by the face, and shapes marked `widgetAccentable`
//  take that tint cleanly.
//

import SwiftUI
import WidgetKit

struct PlantGlyph: View {
    /// Sessions in a day to open the flower. Must match the iPhone's
    /// `GardenPlant.sessionsToFlower` (the Watch does not compile the garden,
    /// which would bring the iPhone's storage with it).
    static let sessionsToFlower = 5

    /// Finished sessions today. 0 is a seed.
    let sessions: Int

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                switch sessions {
                case ..<1: seed(size)
                case 1: stem(size, height: 0.42, tipLeaves: true)
                case 2: stem(size, height: 0.66, tipLeaves: false)
                case 3, 4: bud(size)
                default: flower(size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    // MARK: - Stages
    //
    // Offsets are fractions of the side, from the centre. The stem stands on
    // `base`, near the bottom, so every stage uses the whole height.

    private static let base: CGFloat = 0.44

    private func seed(_ s: CGFloat) -> some View {
        ZStack {
            // The mound, faint, and the seed in it.
            Capsule()
                .frame(width: s * 0.62, height: s * 0.16)
                .opacity(0.35)
                .offset(y: s * 0.36)
            Ellipse()
                .frame(width: s * 0.22, height: s * 0.27)
                .offset(y: s * 0.22)
                .widgetAccentable()
        }
    }

    private func stem(_ s: CGFloat, height: CGFloat, tipLeaves: Bool) -> some View {
        let base = Self.base
        let top = base - height
        return ZStack {
            StemShape(top: top, base: base)
                .stroke(style: StrokeStyle(lineWidth: max(1.5, s * 0.07), lineCap: .round))
                .opacity(0.8)
            if tipLeaves {
                LeafShape(at: CGPoint(x: 0.5, y: 0.5 + top), length: 0.28, side: -1).widgetAccentable()
                LeafShape(at: CGPoint(x: 0.5, y: 0.5 + top), length: 0.28, side: 1).widgetAccentable()
            } else {
                LeafShape(at: CGPoint(x: 0.5, y: 0.5 + base - height * 0.38), length: 0.3, side: -1).widgetAccentable()
                LeafShape(at: CGPoint(x: 0.5, y: 0.5 + base - height * 0.68), length: 0.3, side: 1).widgetAccentable()
            }
        }
        .frame(width: s, height: s)
    }

    private func bud(_ s: CGFloat) -> some View {
        let height: CGFloat = 0.66
        return ZStack {
            stem(s, height: height, tipLeaves: false)
            Ellipse()
                .frame(width: s * 0.24, height: s * 0.32)
                .offset(y: s * (Self.base - height - 0.08))
                .widgetAccentable()
        }
    }

    /// The eclipse: a lit ring with a dark disc over it, on its stem.
    private func flower(_ s: CGFloat) -> some View {
        let height: CGFloat = 0.5
        let center = s * (Self.base - height - 0.2)
        return ZStack {
            stem(s, height: height, tipLeaves: false)
            Circle()
                .frame(width: s * 0.5, height: s * 0.5)
                .offset(y: center)
                .widgetAccentable()
            Circle()
                .fill(.black)
                .frame(width: s * 0.32, height: s * 0.32)
                .offset(y: center)
        }
    }
}

/// A stem from the bottom middle up to `top`, bowed slightly.
private struct StemShape: Shape {
    /// Offsets from the centre, as fractions of the size.
    let top: CGFloat
    let base: CGFloat

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let bottom = CGPoint(x: rect.midX, y: rect.midY + base * s)
        let tip = CGPoint(x: rect.midX + s * 0.02, y: rect.midY + top * s)
        var path = Path()
        path.move(to: bottom)
        path.addQuadCurve(to: tip, control: CGPoint(x: rect.midX - s * 0.06, y: (bottom.y + tip.y) / 2))
        return path
    }
}

/// One leaf, from `at` (fractions of the rect) out to one side.
private struct LeafShape: Shape {
    let at: CGPoint
    let length: CGFloat
    let side: CGFloat

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.minX + at.x * rect.width, y: rect.minY + at.y * rect.height)
        let l = length * s
        let tip = CGPoint(x: origin.x + side * l, y: origin.y - l * 0.45)
        var path = Path()
        path.move(to: origin)
        path.addQuadCurve(to: tip, control: CGPoint(x: origin.x + side * l * 0.45, y: origin.y - l * 0.6))
        path.addQuadCurve(to: origin, control: CGPoint(x: origin.x + side * l * 0.6, y: origin.y + l * 0.05))
        path.closeSubpath()
        return path
    }
}
