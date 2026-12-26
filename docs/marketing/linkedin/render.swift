// Renders the LinkedIn video (1080×1350) or the Instagram Story (1080×1920), both
// 30 fps, as raw RGBA frames on stdout.
// build.sh turns the recordings in takes/ into frame folders and pipes this
// into ffmpeg. Usage: render <frames-dir> <icon.png> [story]
//
// Every app screen is a real Simulator recording. Only the device bodies, the
// tap rings and the type are drawn here.
import AppKit

let story = CommandLine.arguments.count > 3 && CommandLine.arguments[3] == "story"
let W: CGFloat = 1080, H: CGFloat = story ? 1920 : 1350, FPS = 30.0
/// Picks a measurement for the feed post or the Story. Instagram's own controls
/// cover about the top 250 and bottom 340 px of a Story, so type stays in 250…1580.
func at(_ feed: CGFloat, _ inStory: CGFloat) -> CGFloat { story ? inStory : feed }
let framesDir = CommandLine.arguments[1]
let icon = NSImage(contentsOfFile: CommandLine.arguments[2])!

func rgb(_ h: Int, _ a: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
let ground = rgb(0x07080A), lift = rgb(0x1A2038), ink = rgb(0xE7E8EC), accent = rgb(0x8FA3F0), body = rgb(0x1B1D22)

// MARK: Motion

func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
/// 0…1 between two times, eased in and out.
func ease(_ t: Double, _ a: Double, _ b: Double) -> CGFloat {
  let x = clamp((t - a) / (b - a)); return CGFloat(x * x * x * (x * (x * 6 - 15) + 10))
}
func mix(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }

// MARK: Footage

var cache: [String: CGImage] = [:], counts: [String: Int] = [:]
/// Frame `n` of a take, holding its last frame once it runs out.
func footage(_ take: String, _ n: Int) -> CGImage {
  if counts[take] == nil {
    counts[take] = try! FileManager.default.contentsOfDirectory(atPath: "\(framesDir)/\(take)").filter { $0.hasSuffix(".jpg") }.count
  }
  let path = "\(framesDir)/\(take)/\(String(format: "%04d", min(max(n, 1), counts[take]!))).jpg"
  if let hit = cache[path] { return hit }
  if cache.count > 12 { cache.removeAll() }
  let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
  let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
  cache[path] = img
  return img
}

// MARK: Drawing. Positions are measured from the top-left.

var ctx: CGContext { NSGraphicsContext.current!.cgContext }
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x, y: H - y - h, width: w, height: h) }
func layer(_ alpha: CGFloat, _ draw: () -> Void) {
  guard alpha > 0.001 else { return }
  ctx.saveGState(); ctx.setAlpha(alpha); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
  draw()
  ctx.endTransparencyLayer(); ctx.restoreGState()
}

func drawGround(_ liftY: CGFloat) {
  ground.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
  NSGradient(colors: [lift, ground])!.draw(fromCenter: NSPoint(x: W / 2, y: H - liftY), radius: 0,
                                            toCenter: NSPoint(x: W / 2, y: H - liftY), radius: at(820, 1000), options: [])
}

func drawBody(_ r: NSRect, _ radius: CGFloat) {
  NSGraphicsContext.saveGraphicsState()
  let s = NSShadow(); s.shadowColor = NSColor.black.withAlphaComponent(0.65); s.shadowBlurRadius = 60
  s.shadowOffset = NSSize(width: 0, height: -22); s.set()
  body.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
  NSGraphicsContext.restoreGraphicsState()
  NSColor.white.withAlphaComponent(0.14).setStroke()
  let e = NSBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), xRadius: radius, yRadius: radius); e.lineWidth = 1.5; e.stroke()
}

struct Tap { let at: Double, x: CGFloat, y: CGFloat }   // take seconds, and points on a 440×956 screen

/// The iPhone, with its screen `w` wide and the screen's top-left at (x, y).
func drawPhone(_ img: CGImage, x: CGFloat, y: CGFloat, w: CGFloat, taps: [Tap] = [], at now: Double = 0) {
  let h = w * 2868 / 1320, b = w * 0.0245, rs = w * 0.125
  let screen = box(x, y, w, h)
  drawBody(screen.insetBy(dx: -b, dy: -b), rs + b)
  ctx.saveGState()
  NSBezierPath(roundedRect: screen, xRadius: rs, yRadius: rs).addClip()
  ctx.interpolationQuality = .high
  ctx.draw(img, in: screen)
  for t in taps {
    let k = (now - t.at + 0.12) / 0.42
    guard k > 0, k < 1 else { continue }
    let r = w * (0.035 + 0.045 * CGFloat(k)), a = CGFloat(1 - k)
    let c = NSPoint(x: screen.minX + t.x / 440 * w, y: screen.maxY - t.y / 956 * h)
    let dot = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    NSColor.white.withAlphaComponent(0.30 * a).setFill(); dot.fill()
    NSColor.white.withAlphaComponent(0.85 * a).setStroke(); dot.lineWidth = 3; dot.stroke()
  }
  ctx.restoreGState()
}

/// The Watch. The Simulator's clock and "disconnected" icon are blacked out:
/// the clock can't be set, and no paired Watch would show the icon.
func drawWatch(_ img: CGImage, x: CGFloat, y: CGFloat, w: CGFloat) {
  let h = w * CGFloat(img.height) / CGFloat(img.width), b = w * 0.085, rs = w * 0.21
  let screen = box(x, y, w, h), outer = screen.insetBy(dx: -b, dy: -b)
  let crown = NSRect(x: outer.maxX - w * 0.02, y: outer.midY + h * 0.10, width: w * 0.065, height: h * 0.19)
  let side = NSRect(x: outer.maxX - w * 0.02, y: outer.midY - h * 0.27, width: w * 0.040, height: h * 0.24)
  for r in [crown, side] { rgb(0x34373F).setFill(); NSBezierPath(roundedRect: r, xRadius: w * 0.02, yRadius: w * 0.02).fill() }
  drawBody(outer, rs + b)
  ctx.saveGState()
  NSBezierPath(roundedRect: screen.insetBy(dx: -b * 0.45, dy: -b * 0.45), xRadius: rs + b * 0.45, yRadius: rs + b * 0.45).addClip()
  NSColor.black.setFill(); screen.insetBy(dx: -b, dy: -b).fill()
  ctx.interpolationQuality = .high
  ctx.draw(img, in: screen)
  NSRect(x: screen.minX + w * 0.55, y: screen.maxY - h * 0.145, width: w * 0.46, height: h * 0.15).fill()
  ctx.restoreGState()
}

/// Centred lines, shrunk together until the widest fits.
func drawText(_ lines: [(String, NSColor)], top: CGFloat, size: CGFloat, weight: NSFont.Weight = .semibold, alpha: CGFloat = 1) {
  var s = size
  func str(_ l: (String, NSColor)) -> NSAttributedString {
    NSAttributedString(string: l.0, attributes: [.font: NSFont.systemFont(ofSize: s, weight: weight), .foregroundColor: l.1, .kern: -s * 0.016])
  }
  while lines.map({ str($0).size().width }).max()! > 960 { s -= 1 }
  layer(alpha) {
    for (i, l) in lines.enumerated() {
      let a = str(l), z = a.size()
      a.draw(at: NSPoint(x: (W - z.width) / 2, y: H - top - CGFloat(i) * s * 1.16 - z.height))
    }
  }
}
/// A two-line caption that rises into place, and fades out at `out` if given.
func caption(_ a: String, _ b: String, top: CGFloat, t: Double, from: Double = 0.1, out: Double = 99) {
  let k = ease(t, from, from + 0.5)
  drawText([(a, ink), (b, ink)], top: top + 20 * (1 - k), size: 78, alpha: k * (1 - ease(t, out, out + 0.3)))
}

// MARK: Shots. `t` is seconds into the shot.

func hook(_ t: Double) {
  drawGround(at(640, 900))
  // Readable on the very first frame: that frame is the feed's thumbnail.
  drawText([("You opened your phone", ink), ("to check one thing.", ink)], top: at(480, 720), size: 88)
  let k = ease(t, 1.1, 1.6)
  drawText([("That was 40 minutes ago.", accent)], top: at(740, 980) + 18 * (1 - k), size: 78, alpha: k)
}

func door(_ t: Double) {
  drawGround(at(500, 700))
  let w = mix(at(684, 730), at(712, 758), ease(t, 0, 4))
  drawPhone(footage("t4-phone", 10 + Int(t * FPS)), x: (W - w) / 2, y: at(1010, 1300) - w * 2868 / 1320, w: w)
  caption("NoFeed puts a door", "in front of the feed.", top: at(1084, 1376), t: t)
}

func start(_ t: Double) {
  drawGround(at(760, 1050))
  let n = 116 + Int(t * FPS), now = Double(n) / FPS
  let taps = [Tap(at: 4.23, x: 171, y: 127), Tap(at: 5.03, x: 270, y: 127), Tap(at: 5.83, x: 69, y: 127), Tap(at: 7.24, x: 220, y: 790)]
  let k = ease(t, 3.75, 4.6)              // the phone steps aside, the Watch comes in
  let w = at(446, 510)
  drawPhone(footage("t2-phone", n), x: mix((W - w) / 2, at(74, 46), k), y: at(318, 506), w: w, taps: taps, at: now)
  // Its recording began 16 frames after the phone's.
  if k > 0 { drawWatch(footage("t2-watch", n - 16), x: mix(W + 60, at(618, 646), k), y: at(570, 800), w: at(350, 344)) }
  caption("Pick a profile.", "Begin with one tap.", top: at(78, 262), t: t, out: 3.7)
  caption("Your Apple Watch", "joins in.", top: at(78, 262), t: t, from: 4.1)
}

func garden(_ t: Double) {
  drawGround(at(700, 1000))
  let w = mix(at(640, 720), at(700, 780), ease(t, 0, 4))
  drawPhone(footage("t3-phone", 158 + Int(t * FPS)), x: (W - w) / 2, y: at(326, 514), w: w)
  caption("Every session", "grows your garden.", top: at(78, 262), t: t)
}

func score(_ t: Double) {
  drawGround(at(500, 700))
  let w = at(640, 700)
  drawPhone(footage("t3-phone", 282 + Int(t * FPS)), x: (W - w) / 2, y: at(1010, 1300) - w * 2868 / 1320, w: w)
  caption("Know your focus.", "Beat your week.", top: at(1084, 1376), t: t)
}

func widgets(_ t: Double) {
  drawGround(at(700, 1000))
  let w = mix(at(630, 720), at(660, 750), ease(t, 0, 4))
  drawPhone(footage("t5-phone", 100 + Int(t * FPS)), x: (W - w) / 2, y: at(326, 514), w: w)
  caption("Right there on", "your Home Screen.", top: at(78, 262), t: t)
}

/// The Story's stays clear from 1180 to 1580, for Instagram's link sticker.
func end(_ t: Double) {
  drawGround(at(470, 640))
  let a = ease(t, 0.0, 0.5), b = ease(t, 0.25, 0.75), c = ease(t, 0.55, 1.05), d = ease(t, 0.85, 1.35)
  let s = mix(250, 270, ease(t, 0, 3.5))
  layer(a) { icon.draw(in: box((W - s) / 2, at(440, 600) - s / 2, s, s), from: .zero, operation: .sourceOver, fraction: 1) }
  drawText([("NoFeed", ink)], top: at(610, 770) + 14 * (1 - b), size: 124, alpha: b)
  drawText([("Free. No account. No tracking.", ink)], top: at(800, 960) + 14 * (1 - c), size: 58, weight: .medium, alpha: c)
  drawText([("On the App Store", accent)], top: at(900, 1060) + 14 * (1 - d), size: 50, weight: .medium, alpha: d)
}

// MARK: Timeline

let cut = 0.44     // shots overlap by this much: one dips out, then the next comes in,
                   // so two captions are never on screen together
let shots: [(Double, (Double) -> Void)] = [(2.9, hook), (3.4, door), (7.9, start), (3.5, garden), (4.2, score), (3.4, widgets), (3.8, end)]
var starts: [Double] = []; var clock = 0.0
for s in shots { starts.append(clock); clock += s.0 - cut }
let total = clock + cut

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: Int(W) * 4, bitsPerPixel: 32)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
for f in 0..<Int((total * FPS).rounded()) {
  autoreleasepool {
    let t = Double(f) / FPS
    drawGround(at(640, 900))
    for (i, s) in shots.enumerated() where t >= starts[i] && t < starts[i] + s.0 {
      let fadeIn = i == 0 ? 1 : ease(t, starts[i] + cut * 0.4, starts[i] + cut)
      let out = starts[i] + s.0 - cut
      let fadeOut = i == shots.count - 1 ? 1 : 1 - ease(t, out, out + cut * 0.6)
      layer(min(fadeIn, fadeOut)) { s.1(t - starts[i]) }
    }
    NSGraphicsContext.current!.flushGraphics()
    FileHandle.standardOutput.write(Data(bytes: rep.bitmapData!, count: Int(W * H) * 4))
  }
}
FileHandle.standardError.write("rendered \(String(format: "%.1f", total)) s\n".data(using: .utf8)!)
