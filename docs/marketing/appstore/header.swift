// App Store product-page header art, at the two sizes App Store Connect takes
// (5244 × 2950 and 3840 × 1646), each with and without a tagline.
//
// The scene is the Moon Garden as the app draws it (Shared/MoonGardenView.swift):
// the same sky, hill, stems, leaves, eclipse flower and fireflies, at poster
// scale. A week grows left to right, seed to flower, under the eclipse that is
// NoFeed's mark. Everything that matters sits in the middle, because the App
// Store crops headers differently per device and orientation and lays the
// app's name over the lower part.
//
// Run from docs/marketing/appstore:  swift header.swift
import AppKit

// MARK: - Palette (MoonGardenView / compose.swift)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
let skyTop: UInt32 = 0x07080A, skyBottom: UInt32 = 0x12151F
let hillFill: UInt32 = 0x0D1017, hillEdge: UInt32 = 0x1C2130
let disc: UInt32 = 0x080A0E, firefly: UInt32 = 0xF1E7AE
let work: UInt32 = 0x7C93E8, gym: UInt32 = 0x7FBE9A, study: UInt32 = 0xD6A85C
let ink = NSColor(srgbRed: 0xE7 / 255, green: 0xE8 / 255, blue: 0xEC / 255, alpha: 1)

/// Same idea as `GardenRandom`: seeded, so every render is identical.
struct Random {
    var state: UInt64
    mutating func unit() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) % 1_000_000) / 1_000_000
    }
}

enum Stage: Int, Comparable {
    case seed, sprout, leaf, bud, flower
    static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
}

// MARK: - Drawing

func radial(_ ctx: CGContext, at c: CGPoint, radius: CGFloat, stops: [(CGFloat, CGColor)]) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
    ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
}

func circle(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ fill: CGColor) {
    ctx.setFillColor(fill)
    ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
}

/// The eclipse: corona, ring, and the disc over it (EclipseMark's proportions).
func eclipse(_ ctx: CGContext, at c: CGPoint, radius r: CGFloat, tone: UInt32, discRatio: CGFloat) {
    radial(ctx, at: c, radius: r * 6, stops: [(0, color(tone, 0.10)), (1, color(tone, 0))])
    radial(ctx, at: c, radius: r * 2.4, stops: [(0.3, color(tone, 0.35)), (1, color(tone, 0))])
    circle(ctx, c, r, color(tone))
    circle(ctx, c, r * discRatio, color(disc))
}

func leaf(_ ctx: CGContext, at p: CGPoint, length: CGFloat, side: CGFloat, tone: UInt32) {
    let tip = CGPoint(x: p.x + side * length, y: p.y - length * 0.45)
    ctx.beginPath()
    ctx.move(to: p)
    ctx.addQuadCurve(to: tip, control: CGPoint(x: p.x + side * length * 0.45, y: p.y - length * 0.6))
    ctx.addQuadCurve(to: p, control: CGPoint(x: p.x + side * length * 0.6, y: p.y + length * 0.05))
    ctx.setFillColor(color(tone, 0.62))
    ctx.fillPath()
}

func flower(_ ctx: CGContext, at c: CGPoint, radius r: CGFloat, tone: UInt32, turn: CGFloat) {
    radial(ctx, at: c, radius: r * 3.2, stops: [(0, color(tone, 0.55)), (0.34, color(tone, 0.55)),
                                                (0.62, color(tone, 0.10)), (0.76, color(tone, 0)), (1, color(tone, 0))])
    for petal in 0..<6 {
        let angle = turn + CGFloat(petal) * 2 * .pi / 6
        circle(ctx, CGPoint(x: c.x + cos(angle) * r * 1.05, y: c.y + sin(angle) * r * 1.05), r * 0.42, color(tone, 0.55))
    }
    circle(ctx, c, r, color(tone))
    circle(ctx, c, r * 0.84, color(disc))
}

func seed(_ ctx: CGContext, x: CGFloat, ground: CGFloat, unit: CGFloat, tone: UInt32) {
    let moundW = unit * 0.22, moundH = unit * 0.05
    ctx.setFillColor(color(0x1A1E2A))
    ctx.fillEllipse(in: CGRect(x: x - moundW / 2, y: ground - moundH / 2, width: moundW, height: moundH))
    let s = CGPoint(x: x, y: ground - moundH * 0.55)
    radial(ctx, at: s, radius: unit * 0.16, stops: [(0, color(tone, 0.35)), (1, color(tone, 0))])
    circle(ctx, s, unit * 0.022, color(tone))
}

func plant(_ ctx: CGContext, _ stage: Stage, base: CGPoint, height: CGFloat, lean: CGFloat,
           tone: UInt32, random: inout Random) {
    let top = CGPoint(x: base.x + lean, y: base.y - height)
    ctx.beginPath()
    ctx.move(to: base)
    ctx.addQuadCurve(to: top, control: CGPoint(x: (base.x + top.x) / 2 - (top.x - base.x) * 0.6, y: (base.y + top.y) / 2))
    ctx.setStrokeColor(color(tone, 0.5))
    ctx.setLineWidth(max(1, height * 0.035))
    ctx.setLineCap(.round)
    ctx.strokePath()

    if stage >= .leaf {
        for i in 0..<(stage >= .bud ? 3 : 2) {
            let t = 0.3 + CGFloat(i) * 0.22
            leaf(ctx, at: CGPoint(x: base.x + (top.x - base.x) * t, y: base.y + (top.y - base.y) * t),
                 length: height * 0.22, side: i.isMultiple(of: 2) ? 1 : -1, tone: tone)
        }
    } else {
        leaf(ctx, at: top, length: height * 0.55, side: 1, tone: tone)
        leaf(ctx, at: top, length: height * 0.55, side: -1, tone: tone)
    }
    switch stage {
    case .bud:
        let r = height * 0.07
        ctx.setFillColor(color(tone, 0.9))
        ctx.fillEllipse(in: CGRect(x: top.x - r * 0.75, y: top.y - r * 1.4, width: r * 1.5, height: r * 2))
    case .flower:
        flower(ctx, at: top, radius: height * 0.13, tone: tone, turn: random.unit() * .pi)
    default: break
    }
}

// MARK: - Scene

func render(width W: CGFloat, height H: CGFloat, tagline: Bool, to path: String) {
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.translateBy(x: 0, y: H)
    ctx.scaleBy(x: 1, y: -1)        // draw top-down, like SwiftUI
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)

    let cx = W / 2
    // Sizes scale with the height; positions are measured from the centre, so
    // the wider image simply shows more sky and hill at the sides.
    let u = H

    // Sky.
    let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                         colors: [color(skyTop), color(skyBottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: H * 0.85), options: [.drawsAfterEndLocation])

    // The eclipse, high and central. Smaller when the tagline sits under it.
    let moonCentre = CGPoint(x: cx, y: H * (tagline ? 0.24 : 0.33))
    let moonRadius = u * (tagline ? 0.075 : 0.10)
    radial(ctx, at: moonCentre, radius: u * 0.9, stops: [(0, color(work, 0.07)), (1, color(work, 0))])

    // Stars, kept off the moon.
    var random = Random(state: 0x4E6F46656564)   // "NoFeed"
    for _ in 0..<Int(W * H / 52_000) {
        let p = CGPoint(x: random.unit() * W, y: random.unit() * H * 0.62)
        let r = u * (0.0005 + random.unit() * 0.0011)
        let alpha = 0.12 + random.unit() * 0.24
        if hypot(p.x - moonCentre.x, p.y - moonCentre.y) < moonRadius * 2.6 { continue }
        circle(ctx, p, r, CGColor(gray: 1, alpha: alpha))
    }
    eclipse(ctx, at: moonCentre, radius: moonRadius, tone: work, discRatio: 0.92)

    // The hill: a gentle rise in the middle. With the control point centred,
    // x is linear in t, so this is exactly the curve drawn below.
    func groundY(_ x: CGFloat) -> CGFloat {
        let t = x / W
        return (1 - t) * (1 - t) * H * 0.90 + 2 * (1 - t) * t * H * 0.70 + t * t * H * 0.90
    }
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: groundY(0)))
    ctx.addQuadCurve(to: CGPoint(x: W, y: groundY(W)), control: CGPoint(x: W / 2, y: H * 0.70))
    ctx.addLine(to: CGPoint(x: W, y: H))
    ctx.addLine(to: CGPoint(x: 0, y: H))
    ctx.closePath()
    ctx.setFillColor(color(hillFill))
    ctx.fillPath()
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 0, y: groundY(0)))
    ctx.addQuadCurve(to: CGPoint(x: W, y: groundY(W)), control: CGPoint(x: W / 2, y: H * 0.70))
    ctx.setStrokeColor(color(hillEdge))
    ctx.setLineWidth(u * 0.0018)
    ctx.strokePath()

    // A week across the hill: every stage from seed to eclipse flower, with
    // the two flowers flanking the moon and the short growth under it, so
    // nothing crowds the eclipse and both sides carry weight.
    let week: [(Stage, UInt32)] = [(.seed, work), (.flower, work), (.leaf, study), (.sprout, work),
                                    (.bud, work), (.flower, gym), (.leaf, work)]
    let plantUnit = u * 0.80
    let heights: [Stage: CGFloat] = [.sprout: 0.07, .leaf: 0.16, .bud: 0.25, .flower: 0.34]
    let spacing = u * 0.205
    var tops: [CGPoint] = []
    for (i, (stage, tone)) in week.enumerated() {
        let x = cx + (CGFloat(i) - 3) * spacing + (random.unit() - 0.5) * u * 0.02
        let ground = groundY(x) + u * 0.004
        if stage == .seed {
            // The app sizes the seed for a widget; at poster scale it wants
            // to be a small thing on the ground.
            seed(ctx, x: x, ground: ground, unit: plantUnit * 0.45, tone: tone)
            tops.append(CGPoint(x: x, y: ground))
            continue
        }
        let height = plantUnit * heights[stage]! * (stage == .flower ? 1.0 : 0.95 + random.unit() * 0.1)
        let lean = (random.unit() - 0.5) * height * 0.24
        plant(ctx, stage, base: CGPoint(x: x, y: ground), height: height, lean: lean, tone: tone, random: &random)
        tops.append(CGPoint(x: x + lean, y: ground - height))
    }

    // Fireflies, in the band above the hill, kept clear of the moon's glow
    // and of every plant's head, so none lands in a flower's dark disc.
    var placed = 0, tries = 0
    while placed < 16 && tries < 500 {
        tries += 1
        let p = CGPoint(x: cx + (random.unit() - 0.5) * min(W, u * 2.1), y: H * (0.50 + random.unit() * 0.26))
        if hypot(p.x - moonCentre.x, p.y - moonCentre.y) < moonRadius * 2.2 { continue }
        if tops.contains(where: { hypot(p.x - $0.x, p.y - $0.y) < u * 0.085 }) { continue }
        if p.y > groundY(p.x) - u * 0.02 { continue }
        // Nor on the tagline (it spans about 0.37H to 0.56H, centred).
        if tagline && p.y < H * 0.59 && abs(p.x - cx) < min(W * 0.42, u * 0.75) { continue }
        placed += 1
        let dot = u * 0.0042
        radial(ctx, at: p, radius: dot * 4, stops: [(0, color(firefly, 0.35)), (1, color(firefly, 0))])
        circle(ctx, p, dot, color(firefly))
    }

    if tagline {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let lines: [(String, NSColor)] = [("Block the apps", ink), ("that eat your day.", ink.withAlphaComponent(0.55))]
        var size = u * 0.075
        func attrs(_ c: NSColor) -> [NSAttributedString.Key: Any] {
            [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: c, .kern: -size * 0.012]
        }
        while lines.map({ NSAttributedString(string: $0.0, attributes: attrs($0.1)).size().width }).max()! > W * 0.8 {
            size -= 4
        }
        var y = H * 0.37
        for (text, c) in lines {
            let s = NSAttributedString(string: text, attributes: attrs(c))
            let b = s.size()
            s.draw(at: CGPoint(x: cx - b.width / 2, y: y))
            y += size * 1.12
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    let image = ctx.makeImage()!
    let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                                      "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    print("wrote \(path)")
}

try? FileManager.default.createDirectory(atPath: "final/header", withIntermediateDirectories: true)
for (w, h) in [(5244.0, 2950.0), (3840.0, 1646.0)] {
    render(width: w, height: h, tagline: false, to: "final/header/garden-\(Int(w))x\(Int(h)).png")
    render(width: w, height: h, tagline: true, to: "final/header/garden-tagline-\(Int(w))x\(Int(h)).png")
}
