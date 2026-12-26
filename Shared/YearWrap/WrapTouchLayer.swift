//
//  WrapTouchLayer.swift
//  NoFeed (shared: app + NoFeedReport)
//
//  Where every touch on the Story lands: a plain UIKit view over the cards.
//
//  Not a SwiftUI gesture. Cards 2–9 are a Screen Time view drawn by another
//  process, and on an iPhone that view cancels a SwiftUI gesture partway
//  through: the press began (so the Story paused and the bar stopped) but the
//  finger lifting was never reported, so no tap went forward or back and the
//  Story stayed paused. A UIKit view in front is handed the touch by UIKit
//  itself, before the Screen Time view ever sees it.
//
//  It lives in `WrapControlWindow`, with the sound, close and Share buttons
//  above it; the strip at the top is left to those buttons.
//

import SwiftUI
import UIKit

struct WrapTouchLayer: UIViewRepresentable {
    let onPress: () -> Void
    let onDrag: (CGSize) -> Void
    /// Where the finger lifted, how far it moved, how long it was down, and how
    /// fast it was moving down at the end (points per second).
    let onRelease: (_ location: CGPoint, _ moved: CGSize, _ held: TimeInterval, _ downSpeed: CGFloat) -> Void
    let onCancel: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = UIColor(white: 0, alpha: 0.02) // see `WrapControlWindow`
        view.isMultipleTouchEnabled = false
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onPress = onPress
        view.onDrag = onDrag
        view.onRelease = onRelease
        view.onCancel = onCancel
    }

    final class TouchView: UIView {
        var onPress: () -> Void = {}
        var onDrag: (CGSize) -> Void = { _ in }
        var onRelease: (CGPoint, CGSize, TimeInterval, CGFloat) -> Void = { _, _, _, _ in }
        var onCancel: () -> Void = {}

        private var start: CGPoint = .zero
        private var startedAt: TimeInterval = 0
        private var last: (point: CGPoint, time: TimeInterval) = (.zero, 0)
        private var downSpeed: CGFloat = 0

        /// The bars and the sound/close buttons sit in the top strip.
        #if DEBUG
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            if event?.type == .touches, WrapTrace.on {
                wrapLog("[touch] hitTest \(Int(point.x)),\(Int(point.y)) -> \(hit === self ? "layer" : String(describing: hit.map { type(of: $0) }))\n")
            }
            return hit
        }
        #endif

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            if point.y < safeAreaInsets.top + 72 { return false }
            return super.point(inside: point, with: event)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            start = touch.location(in: self)
            startedAt = touch.timestamp
            last = (start, touch.timestamp)
            downSpeed = 0
            onPress()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            let point = touch.location(in: self)
            let elapsed = touch.timestamp - last.time
            if elapsed > 0 { downSpeed = (point.y - last.point.y) / elapsed }
            last = (point, touch.timestamp)
            onDrag(CGSize(width: point.x - start.x, height: point.y - start.y))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            let point = touch.location(in: self)
            onRelease(point, CGSize(width: point.x - start.x, height: point.y - start.y),
                      touch.timestamp - startedAt, downSpeed)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            #if DEBUG
            if WrapTrace.on { wrapLog("[touch] cancelled\n") }
            #endif
            onCancel()
        }
    }
}

#if DEBUG
/// Debug-only trace of what the Story received, for testing on a device:
/// Documents/wrap-touch.log, started afresh each time the Wrap opens. Copy it
/// off with `devicectl device copy from`.
enum WrapTrace {
    static let on = true
    private static let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("wrap-touch.log")
    private static let queue = DispatchQueue(label: "wrap.trace")
    private static var watchdog: DispatchSourceTimer?

    static func reset() { queue.async { try? Data().write(to: url) } }

    static func log(_ line: String) {
        let stamped = String(format: "%.2f ", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000)) + line
        queue.async {
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile(); handle.write(Data(stamped.utf8)); try? handle.close()
            } else {
                try? Data(stamped.utf8).write(to: url)
            }
        }
    }

    /// Notes every time the main thread fails to answer within 0.25 s.
    static func watchMainThread(_ run: Bool) {
        watchdog?.cancel(); watchdog = nil
        guard run else { return }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "wrap.watchdog"))
        timer.schedule(deadline: .now(), repeating: 0.1)
        var waiting = false
        timer.setEventHandler {
            guard !waiting else { return }
            waiting = true
            let asked = Date()
            DispatchQueue.main.async {
                let took = Date().timeIntervalSince(asked)
                if took > 0.25 { log(String(format: "[main] STALLED %.2f s\n", took)) }
                DispatchQueue(label: "wrap.watchdog.done").async { waiting = false }
            }
        }
        timer.resume()
        watchdog = timer
    }
}

func wrapLog(_ line: String) { WrapTrace.log(line) }

/// The control window, noting every touch iOS delivers to it.
final class WrapTraceWindow: UIWindow {
    override func sendEvent(_ event: UIEvent) {
        if event.type == .touches, let touch = event.allTouches?.first,
           touch.phase == .began || touch.phase == .ended || touch.phase == .cancelled {
            let point = touch.location(in: self)
            let phase = touch.phase == .began ? "began" : touch.phase == .ended ? "ended" : "cancelled"
            wrapLog("[window] \(phase) \(Int(point.x)),\(Int(point.y)) view=\(touch.view.map { String(describing: type(of: $0)) } ?? "nil")\n")
        }
        super.sendEvent(event)
    }
}
#endif

/// Shows `content` in a window of its own, above everything in this scene,
/// for as long as this view is on screen.
///
/// Why a window: on an iPhone, iOS hands a touch straight to the Screen Time
/// view (it belongs to another process) whenever that view is the top thing
/// in the window at that point, before this app's own views, its buttons
/// included, are asked. Nothing inside the same window can sit in front of it
/// for touches. A second window above is a separate layer that iOS asks first,
/// so every tap, the X and Share land in the app again.
struct WrapControlWindow<Content: View>: UIViewRepresentable {
    /// False hides the window at once (the Story is closing).
    var visible = true
    @ViewBuilder let content: () -> Content

    func makeUIView(context: Context) -> Anchor { Anchor() }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.show(AnyView(content()))
        anchor.setVisible(visible)
    }

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { anchor.remove() }

    final class Anchor: UIView {
        private var controlWindow: UIWindow?
        private var pending: AnyView?
        private var host: Host?

        final class Host: UIHostingController<AnyView> {
            override var prefersStatusBarHidden: Bool { true }
            override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
        }

        private var wanted = true

        private var link: CADisplayLink?

        /// The window is not part of the Story's own view, so nothing moves it
        /// when the Story moves: as the Story slid up on opening, the sound and
        /// close buttons were already sitting on the screen alone. So the
        /// window follows this view (which is in the Story) frame by frame,
        /// reading where it is drawn right now: sliding in as the Story opens,
        /// down with a pull, and away as it closes.
        @objc private func follow() {
            guard let controlWindow, let home = window else { return }
            let drawn = layer.presentation() ?? layer
            let top = drawn.convert(CGPoint.zero, to: home.layer.presentation() ?? home.layer).y
            let shift = top - rest
            if abs(controlWindow.transform.ty - shift) > 0.25 {
                controlWindow.transform = CGAffineTransform(translationX: 0, y: shift)
            }
        }

        /// Where this view's top is when the Story is at rest, in its window.
        private var rest: CGFloat { bounds.height >= (window?.bounds.height ?? 0) - 1 ? 0 : (window?.safeAreaInsets.top ?? 0) }

        /// False once the Story is closing: a quick fade, in case the Story
        /// leaves in a way this view does not travel with.
        func setVisible(_ visible: Bool) {
            wanted = visible
            guard let controlWindow else { return }
            controlWindow.isUserInteractionEnabled = visible
            UIView.animate(withDuration: visible ? 0 : 0.15) { controlWindow.alpha = visible ? 1 : 0 }
        }

        func show(_ view: AnyView) {
            if let host { host.rootView = view } else { pending = view; install() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { remove() } else { install() }
        }

        private func install() {
            guard host == nil, let scene = window?.windowScene, let view = pending else { return }
            let host = Host(rootView: view)
            // Not quite clear, on purpose. iOS decides which process gets a
            // touch by what is drawn at that point, and a layer with nothing
            // drawn does not count: over the Screen Time cards a fully clear
            // window let every touch fall through to the extension (taps and
            // the X only worked over card 1, which the app draws). 2% black
            // on a dark Story cannot be seen, and it makes the window real.
            host.view.backgroundColor = UIColor(white: 0, alpha: 0.02)
            #if DEBUG
            let window: UIWindow = WrapTraceWindow(windowScene: scene)
            #else
            let window = UIWindow(windowScene: scene)
            #endif
            window.windowLevel = .normal + 1
            window.backgroundColor = .clear
            window.rootViewController = host
            window.isHidden = false
            self.host = host
            controlWindow = window
            pending = nil
            setVisible(wanted)
            let link = CADisplayLink(target: self, selector: #selector(follow))
            link.add(to: .main, forMode: .common)
            self.link = link
            follow()
            #if DEBUG
            wrapLog("[window] installed frame=\(window.frame) level=\(window.windowLevel.rawValue) windows=\(scene.windows.count)\n")
            WrapTrace.watchMainThread(true)
            #endif
        }

        func remove() {
            #if DEBUG
            if controlWindow != nil { wrapLog("[window] removed\n"); WrapTrace.watchMainThread(false) }
            #endif
            link?.invalidate()
            link = nil
            controlWindow?.isHidden = true
            controlWindow = nil
            host = nil
        }
    }
}
