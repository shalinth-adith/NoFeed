//
//  WatchModel.swift
//  NoFeedWatch
//
//  The Watch's end of the link. Holds the iPhone's latest state and sends it
//  "start" and "end early". The Watch blocks nothing itself: Screen Time only
//  exists on the iPhone.
//

import Foundation
import Observation
import WatchConnectivity

@Observable
@MainActor
final class WatchModel: NSObject {
    private(set) var state: WatchState = .empty
    /// Whether anything has ever arrived from the iPhone.
    private(set) var hasHeardFromPhone = false
    /// A command is on its way.
    private(set) var isSending = false
    private(set) var lastError: String?

    private static let cacheKey = "lastWatchState"

    override init() {
        super.init()
        // The last state seen, so the Watch has something to show at once.
        if let cached = WatchKeys.decode(WatchState.self, from: UserDefaults.standard.data(forKey: Self.cacheKey)) {
            state = cached
            hasHeardFromPhone = true
        }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func start(_ profile: WatchProfile?) { send(.start(profileID: profile?.id)) }
    func endEarly() { send(.endEarly) }

    private func send(_ command: WatchCommand) {
        let session = WCSession.default
        guard session.activationState == .activated, let data = WatchKeys.encode(command) else { return }
        guard session.isReachable else {
            lastError = String(localized: "Open NoFeed on your iPhone, then try again.")
            return
        }
        isSending = true
        lastError = nil
        session.sendMessage([WatchKeys.command: data], replyHandler: { reply in
            let state = WatchKeys.decode(WatchState.self, from: reply[WatchKeys.state])
            Task { @MainActor in
                self.isSending = false
                if let state { self.apply(state) }
            }
        }, errorHandler: { error in
            Task { @MainActor in
                self.isSending = false
                self.lastError = String(localized: "Couldn\u{2019}t reach your iPhone.")
                print("[NoFeedWatch] send failed: \(error)")
            }
        })
    }

    private func apply(_ new: WatchState) {
        state = new
        hasHeardFromPhone = true
        UserDefaults.standard.set(WatchKeys.encode(new), forKey: Self.cacheKey)
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let context = session.receivedApplicationContext
        let state = WatchKeys.decode(WatchState.self, from: context[WatchKeys.state])
        Task { @MainActor in if let state { self.apply(state) } }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let state = WatchKeys.decode(WatchState.self, from: context[WatchKeys.state])
        Task { @MainActor in if let state { self.apply(state) } }
    }
}
