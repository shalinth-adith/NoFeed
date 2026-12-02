//
//  ScheduleCenter.swift
//  NoFeed
//
//  Wraps DeviceActivityCenter. Starting monitoring with a DeviceActivitySchedule
//  hands enforcement to the system: NoFeedMonitor.intervalDidStart/End applies and
//  clears the shields for that activity — even if the app is killed.
//
//  Note: DeviceActivitySchedule requires intervals of at least 15 minutes. A
//  shorter session is registered with an interval that *ends* at the session's
//  end and starts far enough before now to meet the minimum (see
//  `startOneOff`), so the system still lifts its shields on time.
//

import Foundation
import DeviceActivity
import FamilyControls

extension DeviceActivityName {
    static let focusSession = Self("zenly.focus.session")
}

@MainActor
final class ScheduleCenter {
    static let shared = ScheduleCenter()

    private let center = DeviceActivityCenter()

    /// One-off timed session (e.g. a Pomodoro focus block). Recorded and handed
    /// to the system at any length, so its end is enforced even if the app is
    /// suspended or killed. See below.
    func startOneOff(activity: DeviceActivityName,
                     block: FamilyActivitySelection,
                     allow: FamilyActivitySelection,
                     blockAll: Bool,
                     allowedWebDomains: [String] = [],
                     durationMinutes: Int,
                     isStrict: Bool = false,
                     isMindful: Bool = false) {
        let calendar = Calendar.current
        let now = Date()
        let end = now.addingTimeInterval(TimeInterval(durationMinutes * 60))
        let startMin = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let endMin = calendar.component(.hour, from: end) * 60 + calendar.component(.minute, from: end)

        // ALWAYS record the session, whatever its length.
        //
        // This used to sit behind the 15-minute guard below, and that was the
        // bug: `ShieldReconciler` derives the whole shield state from this store,
        // so a session too short to monitor registered nothing and read back as
        // "nothing is enforcing". The next reconcile — the five-minute door on
        // the block screen is the easy one to hit — then called
        // `clearAllSettings()` and silently unblocked the phone for the rest of
        // the session, while the countdown carried on as if it were working.
        //
        // Home offers five minutes as its shortest session, so this was reachable
        // in two taps.
        ActivityShieldStore.set(block: block, allow: allow, blockAll: blockAll,
                                allowedWebDomains: allowedWebDomains,
                                startMinutes: startMin, endMinutes: endMin,
                                absoluteWindow: (now, end),
                                isStrict: isStrict,
                                isMindful: isMindful,
                                for: activity.rawValue)

        // Hand the session to the system whatever its length, so its END is
        // enforced even when iOS has suspended or killed NoFeed.
        //
        // Sessions under 15 minutes used to skip this, keeping only in-app
        // blocking: the app cleared the shields when its timer ended. But iOS
        // suspends NoFeed seconds after the user leaves it, so nothing ran at
        // the end, and every app stayed blocked until NoFeed was next opened.
        // Five minutes is the shortest session Home offers, so that was the
        // common case, not an edge.
        //
        // The 15-minute floor applies to the interval, not to the session. So
        // the interval ENDS at the session's end and STARTS early enough to
        // meet the floor; for a short session that start is in the past. That
        // is safe because the system's start time is not what blocks anything:
        // `ShieldReconciler` decides from the absolute window recorded above
        // (`now ..< end`), so the pre-session part of the interval shields
        // nothing. `intervalDidEnd` then arrives at `end`, the reconciler sees
        // the window has closed, and the shields come down. A start already
        // passed is also how long sessions have always been registered: by the
        // time `startMonitoring` runs, `now` is behind us.
        let interval = Self.oneOffInterval(now: now, end: end, calendar: calendar)
        let schedule = DeviceActivitySchedule(
            intervalStart: interval.start,
            intervalEnd: interval.end,
            repeats: false
        )
        do {
            try center.startMonitoring(activity, during: schedule)
        } catch {
            MonitoringCapacity.shared.report(error)
            print("[NoFeed] startMonitoring (one-off) failed for \(activity.rawValue): \(error)")
        }
    }

    /// The interval a one-off session is registered with: it ends at `end` and
    /// lasts at least the system's minimum, starting in the past if it must.
    /// Pure, so it can be tested without DeviceActivity.
    nonisolated static func oneOffInterval(now: Date, end: Date,
                                           calendar: Calendar = .current)
        -> (start: DateComponents, end: DateComponents) {
        // One extra minute over the 15-minute floor, so second-level rounding
        // can never produce a 14:59 interval that `startMonitoring` would
        // reject.
        let minimumInterval: TimeInterval = 16 * 60
        let intervalStart = min(now, end.addingTimeInterval(-minimumInterval))

        // Times of day are enough while start and end share a date. A short
        // session begun just after midnight is the exception: back-dating
        // would give "23:51 to 00:07", which reads as starting TONIGHT. Pin
        // full dates for that case only. Should the system refuse them, the
        // caller's catch leaves the session exactly as it was before short
        // sessions were registered: blocked in-app, cleared when NoFeed next
        // runs.
        //
        // (A long session started at 23:50 also spans midnight, but its start
        // is now, and wrapping past midnight is what times of day already
        // mean. Only a back-dated start that lands on the previous day is
        // ambiguous.)
        let backDatedAcrossMidnight = intervalStart < now
            && !calendar.isDate(intervalStart, inSameDayAs: now)
        let fields: Set<Calendar.Component> = backDatedAcrossMidnight
            ? [.year, .month, .day, .hour, .minute, .second]
            : [.hour, .minute, .second]
        return (calendar.dateComponents(fields, from: intervalStart),
                calendar.dateComponents(fields, from: end))
    }

    /// Recurring schedule: monitors daily within the time-of-day window; the
    /// extension applies shields only on the weekdays in `weekdaysMask`.
    func startRecurring(activity: DeviceActivityName,
                        block: FamilyActivitySelection,
                        allow: FamilyActivitySelection,
                        blockAll: Bool,
                        start: DateComponents,
                        end: DateComponents,
                        weekdaysMask: Int,
                        isStrict: Bool = false,
                        isMindful: Bool = false) {
        let startMin = (start.hour ?? 0) * 60 + (start.minute ?? 0)
        let endMin = (end.hour ?? 0) * 60 + (end.minute ?? 0)
        ActivityShieldStore.set(block: block, allow: allow, blockAll: blockAll,
                                weekdaysMask: weekdaysMask,
                                startMinutes: startMin, endMinutes: endMin,
                                isStrict: isStrict,
                                isMindful: isMindful,
                                for: activity.rawValue)
        let schedule = DeviceActivitySchedule(intervalStart: start, intervalEnd: end, repeats: true)
        do {
            try center.startMonitoring(activity, during: schedule)
        } catch {
            MonitoringCapacity.shared.report(error)
            print("[NoFeed] startMonitoring (recurring) failed for \(activity.rawValue): \(error). " +
                  "Screen Time access is likely not granted.")
        }
    }

    /// Hand a locked session's end to the system, so the lock is released even
    /// if the app is killed. Registers no enforcer: the interval's only job is
    /// its end, where the monitor releases the lock. See `LockedSession`.
    func startLockGuard(until end: Date) {
        let window = LockedSession.guardInterval(until: end)
        let calendar = Calendar.current
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents([.hour, .minute, .second], from: window.start),
            intervalEnd: calendar.dateComponents([.hour, .minute, .second], from: window.end),
            repeats: false
        )
        center.stopMonitoring([.sessionLock])
        do {
            try center.startMonitoring(.sessionLock, during: schedule)
        } catch {
            print("[NoFeed] startMonitoring (lock guard) failed: \(error)")
        }
    }

    func stopLockGuard() {
        center.stopMonitoring([.sessionLock])
    }

    func stop(_ activity: DeviceActivityName) {
        center.stopMonitoring([activity])
        ActivityShieldStore.remove(for: activity.rawValue)
    }

    func stopAll() {
        center.stopMonitoring()
    }

    /// Every activity this device is monitoring or holds shields for whose
    /// name starts with `prefix`, whether or not anything still owns it.
    func knownActivities(withPrefix prefix: String) -> Set<String> {
        Set(center.activities.map(\.rawValue).filter { $0.hasPrefix(prefix) })
            .union(ActivityShieldStore.activities(withPrefix: prefix))
    }
}
