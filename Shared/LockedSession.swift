//
//  LockedSession.swift
//  NoFeed (shared: app + NoFeedMonitor)
//
//  "Lock it": a stronger strict mode, set per profile. A locked session has no
//  early end at all, and while it runs no app can be deleted from the phone,
//  NoFeed included, so deleting the app is not a way out either.
//
//  The one way out is the emergency exit: once a calendar week, behind a
//  five-minute hold. A week because a real emergency is rare and a lock that
//  gives way every day is not a lock; five minutes because it is far longer
//  than any urge lasts, and a real emergency can spare it.
//
//  ## App deletion lives in its own store
//
//  `denyAppRemoval` is set on a ManagedSettingsStore of its own, never on the
//  shield store. `ShieldReconciler` calls `clearAllSettings()` on the shield
//  store whenever nothing is enforcing, or a pass is open, and a deny written
//  there would be wiped by the first such reconcile. Here only this file ever
//  touches it.
//
//  ## A lock cannot outlive its session
//
//  "No app can be deleted" stuck on for good would be a real harm, so the lock
//  is released by whichever of these comes first:
//
//    · the session ending in the app (finished, or the emergency exit);
//    · the app's next launch, once the end time has passed;
//    · the monitor extension, at the end of a guard interval the app hands to
//      the system when the lock starts. It runs at least fifteen minutes (the
//      DeviceActivity floor) and past the session's end, and fires even if the
//      app has been killed;
//    · any other monitor callback after the end time.
//

import DeviceActivity
import Foundation
import ManagedSettings

extension ManagedSettingsStore.Name {
    /// Holds only `denyAppRemoval`. See above for why it is not `.noFeed`.
    static let noFeedLock = Self("zenly.lock")
}

extension DeviceActivityName {
    /// The guard interval that releases a lock the app could not.
    static let sessionLock = Self("zenly.session.lock")
}

enum LockedSession {
    /// How long the emergency exit's hold is.
    static let exitHoldSeconds = 300

    private static let profilesKey = "lockedSessionProfiles"
    private static let endsAtKey = "lockedSessionEndsAt"
    private static let lastExitKey = "lockedSessionLastExit"

    // MARK: - The setting

    static var profileNames: Set<String> {
        Set(AppGroup.defaults.stringArray(forKey: profilesKey) ?? [])
    }

    static func isOn(forProfile name: String?) -> Bool {
        guard let name, !name.isEmpty else { return false }
        return profileNames.contains(name)
    }

    static func set(_ on: Bool, forProfile name: String) {
        guard !name.isEmpty else { return }
        var names = profileNames
        if on { names.insert(name) } else { names.remove(name) }
        AppGroup.defaults.set(names.sorted(), forKey: profilesKey)
    }

    // MARK: - The running lock

    /// When the current lock ends, if one is on.
    static var endsAt: Date? {
        let raw = AppGroup.defaults.double(forKey: endsAtKey)
        return raw > 0 ? Date(timeIntervalSinceReferenceDate: raw) : nil
    }

    static func isLocked(now: Date = Date()) -> Bool {
        guard let endsAt else { return false }
        return now < endsAt
    }

    /// Lock until `end`: record it and stop apps being deleted.
    static func engage(until end: Date, store: ManagedSettingsStore = ManagedSettingsStore(named: .noFeedLock)) {
        print("[NoFeed] LockedSession.engage until \(end)")
        AppGroup.defaults.set(end.timeIntervalSinceReferenceDate, forKey: endsAtKey)
        store.application.denyAppRemoval = true
    }

    /// End the lock now.
    static func release(store: ManagedSettingsStore = ManagedSettingsStore(named: .noFeedLock)) {
        print("[NoFeed] LockedSession.release")
        AppGroup.defaults.removeObject(forKey: endsAtKey)
        store.clearAllSettings()
    }

    /// Release a lock whose time is up. Safe to call from anywhere, any time.
    static func releaseIfExpired(now: Date = Date(),
                                 store: ManagedSettingsStore = ManagedSettingsStore(named: .noFeedLock)) {
        guard let endsAt, now >= endsAt else { return }
        release(store: store)
    }

    /// The guard interval for a lock ending at `end`: from now until a minute
    /// past the end, and never shorter than the fifteen minutes iOS requires.
    static func guardInterval(until end: Date, now: Date = Date()) -> (start: Date, end: Date) {
        let floor = now.addingTimeInterval(15 * 60)
        return (now, max(end.addingTimeInterval(60), floor))
    }

    // MARK: - The emergency exit

    static var lastExit: Date? {
        let raw = AppGroup.defaults.double(forKey: lastExitKey)
        return raw > 0 ? Date(timeIntervalSinceReferenceDate: raw) : nil
    }

    /// Whether this calendar week's exit is still unused. The week follows the
    /// phone's region, as Insights does.
    static func exitAvailable(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let lastExit, let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return true }
        return !week.contains(lastExit)
    }

    /// When the exit comes back: the start of next week.
    static func nextExit(now: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: now)?.end ?? now
    }

    static func recordExit(now: Date = Date()) {
        AppGroup.defaults.set(now.timeIntervalSinceReferenceDate, forKey: lastExitKey)
    }

    /// Forget the setting for one profile and the exit record. Tests only.
    static func resetForTests() {
        AppGroup.defaults.removeObject(forKey: lastExitKey)
        AppGroup.defaults.removeObject(forKey: endsAtKey)
    }
}
