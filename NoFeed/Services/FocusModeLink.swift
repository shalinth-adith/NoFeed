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
//  The block itself is a `ProfileEnforcer`: it runs out on its own after
//  twelve hours, because iOS does not promise to deliver the "off", and
//  twelve hours covers a work day or a night's sleep.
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
        guard let profile = ProfileEnforcer.profile(profileID, in: context) else {
            // Deleted since the filter was set up. Nothing to block with, and
            // a block left over from before must not linger.
            print("[NoFeed] FocusModeLink.activate: no profile \(profileID); ending any link")
            deactivate(activity: activity, reconcile: reconcile)
            return
        }
        AppGroup.defaults.set(profile.name ?? "", forKey: profileKey)

        if blocks {
            ProfileEnforcer.start(profileID: profileID, activity: activity, capHours: capHours,
                                  context: context, reconcile: reconcile)
        } else {
            print("[NoFeed] FocusModeLink.activate: \(profile.name ?? ""), switch only")
            ProfileEnforcer.stop(activity: activity, reconcile: reconcile)
        }
    }

    /// The Focus turned off.
    static func deactivate(activity: DeviceActivityName = .focusModeLink,
                           reconcile: Bool = true) {
        print("[NoFeed] FocusModeLink.deactivate")
        AppGroup.defaults.removeObject(forKey: profileKey)
        ProfileEnforcer.stop(activity: activity, reconcile: reconcile)
    }

    /// Whether a Focus is holding a block right now.
    static func isBlocking(activity: DeviceActivityName = .focusModeLink, now: Date = Date()) -> Bool {
        ProfileEnforcer.isBlocking(activity: activity, now: now)
    }
}
