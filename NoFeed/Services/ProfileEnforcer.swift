//
//  ProfileEnforcer.swift
//  NoFeed
//
//  Blocks a profile's apps for as long as something outside the app says so,
//  for at most a fixed number of hours. Shared by the iOS Focus link
//  (`FocusModeLink`) and saved places (`PlaceTriggers`).
//
//  Both start on one event ("the Focus came on", "you arrived") and end on
//  another that iOS does not promise to deliver. So the block is an ordinary
//  timed enforcer whose window closes on its own after the cap, handed to the
//  system monitor, which clears it even if the app never runs again. The "off"
//  event, when it arrives, ends it sooner.
//
//  It is one more enforcer in `ActivityShieldStore`, under the caller's name,
//  so it composes with sessions, schedules and limits in `ShieldReconciler`.
//

import CoreData
import DeviceActivity
import Foundation
import ManagedSettings

@MainActor
enum ProfileEnforcer {

    /// Block `profileID`'s apps under `activity` for up to `capHours`.
    ///
    /// - Returns: the profile's name, or nil when there is no such profile
    ///   (deleted since it was chosen), in which case any earlier block under
    ///   `activity` is ended rather than left in place.
    @discardableResult
    static func start(profileID: UUID,
                      activity: DeviceActivityName,
                      capHours: Int,
                      context: NSManagedObjectContext = PersistenceController.shared.container.viewContext,
                      reconcile: Bool = true) -> String? {
        guard let profile = profile(profileID, in: context) else {
            print("[NoFeed] ProfileEnforcer.start: no profile \(profileID); ending \(activity.rawValue)")
            stop(activity: activity, reconcile: reconcile)
            return nil
        }
        let name = profile.name ?? ""
        print("[NoFeed] ProfileEnforcer.start: \(name) as \(activity.rawValue), up to \(capHours)h")

        // Restart rather than extend: a fresh start gets a fresh window, and the
        // old monitor would otherwise end it early.
        ScheduleCenter.shared.stop(activity)
        ScheduleCenter.shared.startOneOff(
            activity: activity,
            block: SelectionCodec.decode(profile.blockSelectionData),
            allow: SelectionCodec.decode(profile.allowSelectionData),
            blockAll: profile.blockAllApps,
            allowedWebDomains: WebDomainList.parse(profile.allowedWebDomains ?? ""),
            durationMinutes: capHours * 60,
            isStrict: profile.isStrict,
            isMindful: MindfulPause.isOn(forProfile: name) && !profile.isStrict)

        // A pass granted before must not keep a strict block open, the same
        // rule a strict schedule follows when it starts.
        if profile.isStrict { UnlockWindow.clear() }
        if reconcile { ShieldReconciler.reconcile(ManagedSettingsStore(named: .noFeed)) }
        return name
    }

    /// End the block under `activity`.
    static func stop(activity: DeviceActivityName, reconcile: Bool = true) {
        print("[NoFeed] ProfileEnforcer.stop: \(activity.rawValue)")
        ScheduleCenter.shared.stop(activity)
        if reconcile { ShieldReconciler.reconcile(ManagedSettingsStore(named: .noFeed)) }
    }

    /// Whether `activity` is blocking right now.
    ///
    /// Asked of the registered enforcers, as `ShieldReconciler` asks it.
    /// `ActivityShieldStore.isActive` on its own answers yes for a name that
    /// was never registered (no window, every weekday), so it cannot tell
    /// "removed" from "always on".
    static func isBlocking(activity: DeviceActivityName, now: Date = Date()) -> Bool {
        ActivityShieldStore.activeActivitiesNow(now).contains(activity.rawValue)
    }

    static func profile(_ id: UUID, in context: NSManagedObjectContext) -> FocusProfile? {
        let request = FocusProfile.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try? context.fetch(request).first
    }
}
