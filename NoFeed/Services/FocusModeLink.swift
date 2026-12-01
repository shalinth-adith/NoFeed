//
//  FocusModeLink.swift
//  NoFeed
//
//  Ties an iOS Focus to a NoFeed profile: while that Focus is on, the profile's
//  apps are blocked, and the profile becomes the one Home starts.
//
//  Set up in iOS Settings › Focus › (a Focus) › Focus Filters › NoFeed. iOS
//  runs `ApplyFocusProfileIntent` when the Focus turns on, and again, with no
//  profile, when it turns off. Both land here.
//
//  ## Why the block runs out on its own after twelve hours
//
//  iOS does not promise to deliver the "off". The app can be killed, the call
//  can be dropped, and then a block tied to "until the Focus ends" would never
//  end. So the link registers an ordinary timed enforcer whose window closes
//  twelve hours after the Focus came on, and hands that window to the system
//  monitor, which clears it even if the app never runs again. The "off" ends it
//  sooner when it arrives. Twelve hours covers a work day or a night's sleep.
//
//  ## One shield state
//
//  This is one more enforcer in `ActivityShieldStore`, under its own name, and
//  `ShieldReconciler` decides what is shielded from all of them together. A
//  session or schedule running at the same time keeps its own block when the
//  Focus ends, and the Focus keeps its block when a session ends.
//

import CoreData
import DeviceActivity
import Foundation
import ManagedSettings

extension DeviceActivityName {
    static let focusModeLink = Self("zenly.focusmode")
}

@MainActor
enum FocusModeLink {
    /// How long a Focus can hold a block without the "off" arriving.
    static let capHours = 12

    /// The profile the active Focus asked for. Read on the next foreground to
    /// switch Home to it; kept under its original key so existing installs
    /// carry on working.
    static let profileKey = "focusFilterProfile"

    /// The Focus came on with `profile` chosen.
    ///
    /// - Parameter blocks: false keeps the old behaviour, switching the profile
    ///   without blocking anything.
    static func activate(profileID: UUID,
                         blocks: Bool,
                         activity: DeviceActivityName = .focusModeLink,
                         context: NSManagedObjectContext = PersistenceController.shared.container.viewContext,
                         reconcile: Bool = true) {
        let request = FocusProfile.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", profileID as CVarArg)
        request.fetchLimit = 1
        guard let profile = try? context.fetch(request).first else {
            // Deleted since the filter was set up. Nothing to block with, and
            // a block left over from before must not linger.
            print("[NoFeed] FocusModeLink.activate: no profile \(profileID); ending any link")
            deactivate(activity: activity, reconcile: reconcile)
            return
        }

        let name = profile.name ?? ""
        AppGroup.defaults.set(name, forKey: profileKey)

        guard blocks else {
            print("[NoFeed] FocusModeLink.activate: \(name), switch only")
            ScheduleCenter.shared.stop(activity)
            if reconcile { ShieldReconciler.reconcile(ManagedSettingsStore(named: .noFeed)) }
            return
        }

        print("[NoFeed] FocusModeLink.activate: \(name), blocking for up to \(capHours)h")
        // Restart rather than extend: a Focus turned on again starts a fresh
        // twelve hours, and the old monitor would otherwise end it early.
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

        // A pass granted before the Focus came on must not keep a strict
        // Focus open, the same rule a strict schedule follows on start.
        if profile.isStrict { UnlockWindow.clear() }
        if reconcile { ShieldReconciler.reconcile(ManagedSettingsStore(named: .noFeed)) }
    }

    /// The Focus turned off.
    static func deactivate(activity: DeviceActivityName = .focusModeLink,
                           reconcile: Bool = true) {
        print("[NoFeed] FocusModeLink.deactivate")
        AppGroup.defaults.removeObject(forKey: profileKey)
        ScheduleCenter.shared.stop(activity)
        if reconcile { ShieldReconciler.reconcile(ManagedSettingsStore(named: .noFeed)) }
    }

    /// Whether a Focus is holding a block right now.
    ///
    /// Asked of the registered enforcers, as `ShieldReconciler` asks it.
    /// `ActivityShieldStore.isActive` on its own answers yes for a name that
    /// was never registered (no window, every weekday), so it cannot tell
    /// "removed" from "always on".
    static func isBlocking(activity: DeviceActivityName = .focusModeLink, now: Date = Date()) -> Bool {
        ActivityShieldStore.activeActivitiesNow(now).contains(activity.rawValue)
    }
}
