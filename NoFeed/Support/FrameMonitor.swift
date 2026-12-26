#if DEBUG
import QuartzCore
import UIKit

/// DEBUG only, behind `NoFeedFrameMonitor`: counts frames that arrive late on
/// the display's own clock and prints a line a second, so animation smoothness
/// is measured rather than judged by eye. A frame is late ("a hitch") when it
/// lands more than half a frame after it was due.
final class FrameMonitor: NSObject {
    static let shared = FrameMonitor()

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var frames = 0, hitches = 0, worst: CFTimeInterval = 0, windowStart: CFTimeInterval = 0
    private var totalFrames = 0, totalHitches = 0

    static var wanted: Bool { ProcessInfo.processInfo.arguments.contains("NoFeedFrameMonitor") }

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let budget = link.targetTimestamp - link.timestamp
        defer { last = now }
        guard last > 0 else { windowStart = now; return }
        let gap = now - last
        frames += 1; totalFrames += 1
        if gap > budget * 1.5 {
            hitches += 1; totalHitches += 1
            print(String(format: "[late] %.1f ms at %.2f", gap * 1000, now))
        }
        worst = max(worst, gap)
        if now - windowStart >= 1 {
            print(String(format: "[frames] %3d fps  late %2d  worst %.1f ms  (total %d / %d late)",
                         frames, hitches, worst * 1000, totalFrames, totalHitches))
            frames = 0; hitches = 0; worst = 0; windowStart = now
        }
    }
}
#endif
