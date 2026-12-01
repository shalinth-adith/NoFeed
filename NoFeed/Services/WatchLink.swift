//
//  WatchLink.swift
//  NoFeed
//
//  The iPhone's end of the Apple Watch link (WatchConnectivity).
//
//  The iPhone keeps the Watch up to date with `updateApplicationContext`,
//  which always holds the latest state and is delivered whenever the Watch
//  app next runs, so a missed update just means the next one. The Watch's
//  "start" and "end early" arrive as messages; iOS wakes NoFeed in the
//  background to handle them, and the reply carries the new state back.
//
//  Nothing here runs without a paired Watch with NoFeed installed.
//

import Foundation
import WatchConnectivity

@MainActor
final class WatchLink: NSObject {
    static let shared = WatchLink()

    /// Builds the current state. Set by the app root, which owns the session
    /// and the profiles.
    var currentState: (() -> WatchState)?
    /// Carries out a command. Set by the app root.
    var perform: ((WatchCommand) -> Void)?

    private var lastSent: WatchState?

    private override init() { super.init() }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Send the latest state, if it changed and a Watch app is there to see it.
    func push() {
        guard WCSession.isSupported(), let state = currentState?() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              state != lastSent, let data = WatchKeys.encode(state) else { return }
        let faceChanged = lastSent?.phase != state.phase || lastSent?.endsAt != state.endsAt
            || lastSent?.todaySessions != state.todaySessions
        do {
            try session.updateApplicationContext([WatchKeys.state: data])
            lastSent = state
            print("[NoFeed] WatchLink.push: \(state.phase.rawValue)")
        } catch {
            print("[NoFeed] WatchLink.push failed: \(error)")
        }
        // The application context waits until the Watch app next runs. A
        // complication on the face should change now, so when what it shows
        // changed (a session started, paused, ended, or today grew a step),
        // also send the one transfer that wakes the Watch app in the
        // background. iOS allows about 50 a day; only face changes spend one.
        if faceChanged, session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0 {
            session.transferCurrentComplicationUserInfo([WatchKeys.state: data])
            print("[NoFeed] WatchLink: complication update, \(session.remainingComplicationUserInfoTransfers) left today")
        }
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Switching to another Watch: activate again for the new one.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.lastSent = nil
            self.push()
        }
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let command = WatchKeys.decode(WatchCommand.self, from: message[WatchKeys.command])
        Task { @MainActor in
            if let command {
                print("[NoFeed] WatchLink received \(command)")
                self.perform?(command)
            }
            // The reply carries the state the command produced, so the Watch
            // does not wait for the context update to see it.
            var reply: [String: Any] = [:]
            if let state = self.currentState?(), let data = WatchKeys.encode(state) {
                reply[WatchKeys.state] = data
                self.lastSent = nil
                self.push()
            }
            replyHandler(reply)
        }
    }
}
