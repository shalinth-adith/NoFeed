//
//  MonitoringCapacity.swift
//  NoFeed
//
//  DeviceActivity runs at most 20 activities per app. Every schedule, daily
//  limit and saved place takes at least one, alongside the session's own.
//  Past the cap `startMonitoring` throws, and that used to be printed and
//  nothing else: the schedule showed as on and simply never blocked. This
//  turns that failure into something the user can see and act on.
//

import Foundation
import DeviceActivity
import Observation

@MainActor
@Observable
final class MonitoringCapacity {
    static let shared = MonitoringCapacity()
    private init() {}

    /// The last registration was refused because the cap was reached.
    private(set) var isFull = false

    /// Record a `startMonitoring` failure. Only running out of room is the
    /// user's to fix; other failures (no Screen Time access) surface elsewhere.
    func report(_ error: Error) {
        guard Self.isCapacityError(error) else { return }
        isFull = true
    }

    /// The banner's dismiss. A later refusal raises it again.
    func acknowledge() { isFull = false }

    nonisolated static func isCapacityError(_ error: Error) -> Bool {
        if let monitoring = error as? DeviceActivityCenter.MonitoringError {
            return monitoring == .excessiveActivities
        }
        return false
    }
}
