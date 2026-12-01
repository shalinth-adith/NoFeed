//
//  CloudSync.swift
//  NoFeed
//
//  Opt-in iCloud sync: sessions, profiles, schedules, badges and tasks mirror
//  to the user's own iCloud (CloudKit private database) through
//  `NSPersistentCloudKitContainer`. Off unless turned on in Settings.
//
//  ## App choices stay on each device
//
//  Which apps a profile or schedule blocks is a set of Screen Time tokens,
//  and a token only means something on the device that made it. Synced to
//  another iPhone it would block nothing, or the wrong thing, while looking
//  set. So app choices never go to iCloud: they live in `DeviceSelections`,
//  on this device only, and the Core Data fields that used to hold them are
//  emptied before sync starts. A profile that arrives from another device
//  blocks everything (the default) or shows "blocks nothing yet" until apps
//  are chosen here.
//
//  ## Takes effect at the next launch
//
//  The store is opened once, at launch, with or without CloudKit. Swapping it
//  under a running app would invalidate every object the screens hold, so
//  turning sync on or off is recorded now and applied the next time NoFeed
//  opens. Turning it off keeps everything on this device.
//

import CloudKit
import CoreData
import FamilyControls
import Foundation
import Observation

@Observable
@MainActor
final class CloudSync {
    static let shared = CloudSync()

    nonisolated static let containerIdentifier = "iCloud.me.adithyan.shalinth.Zenly"
    private nonisolated static let requestedKey = "iCloudSyncRequested"

    /// What the user asked for. Read before the store opens, so `nonisolated`.
    nonisolated static var isRequested: Bool {
        AppGroup.defaults.bool(forKey: requestedKey)
    }

    /// Whether this launch opened the store with CloudKit.
    nonisolated(unsafe) static var isActiveThisLaunch = false

    enum Account: Equatable { case unknown, available, noAccount, restricted }

    private(set) var account: Account = .unknown
    private(set) var lastSync: Date?
    private(set) var lastError: String?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil, queue: .main) { note in
                guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                        as? NSPersistentCloudKitContainer.Event, event.endDate != nil else { return }
                MainActor.assumeIsolated {
                    if let error = event.error {
                        print("[NoFeed] CloudSync event failed: \(error)")
                        self.lastError = error.localizedDescription
                    } else {
                        self.lastSync = event.endDate
                        self.lastError = nil
                    }
                }
            }
    }

    /// Whether the switch shows a pending change (on/off at the next launch).
    var pendingRestart: Bool { Self.isRequested != Self.isActiveThisLaunch }

    func refreshAccount() async {
        let status = try? await CKContainer(identifier: Self.containerIdentifier).accountStatus()
        switch status {
        case .available?: account = .available
        case .noAccount?: account = .noAccount
        case .restricted?: account = .restricted
        default: account = .unknown
        }
    }

    /// Record the choice. Turning on first moves this device's app choices
    /// out of the database, so not a single token is ever uploaded.
    func setRequested(_ on: Bool,
                      context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        print("[NoFeed] CloudSync.setRequested \(on)")
        if on { Self.keepSelectionsOnDevice(context: context) }
        AppGroup.defaults.set(on, forKey: Self.requestedKey)
    }

    /// Copy every app choice from Core Data to `DeviceSelections` (keeping a
    /// choice already there), then empty the Core Data fields. Idempotent;
    /// also run at each synced launch to sweep up anything an older build
    /// wrote.
    nonisolated static func keepSelectionsOnDevice(context: NSManagedObjectContext) {
        context.performAndWait {
            var moved = 0
            for profile in (try? context.fetch(FocusProfile.fetchRequest())) ?? [] {
                guard let id = profile.id else { continue }
                moved += DeviceSelections.adopt(profile.blockSelectionData, for: .block, of: id) ? 1 : 0
                moved += DeviceSelections.adopt(profile.allowSelectionData, for: .allow, of: id) ? 1 : 0
                if profile.blockSelectionData != nil { profile.blockSelectionData = nil }
                if profile.allowSelectionData != nil { profile.allowSelectionData = nil }
            }
            for schedule in (try? context.fetch(FocusSchedule.fetchRequest())) ?? [] {
                guard let id = schedule.id else { continue }
                moved += DeviceSelections.adopt(schedule.blockSelectionData, for: .block, of: id) ? 1 : 0
                moved += DeviceSelections.adopt(schedule.allowSelectionData, for: .allow, of: id) ? 1 : 0
                if schedule.blockSelectionData != nil { schedule.blockSelectionData = nil }
                if schedule.allowSelectionData != nil { schedule.allowSelectionData = nil }
            }
            if context.hasChanges { try? context.save() }
            print("[NoFeed] CloudSync.keepSelectionsOnDevice: moved \(moved)")
        }
    }
}

// MARK: - App choices on this device

/// Screen Time selections, kept in the App Group by the owning object's id
/// and never synced. See `CloudSync`.
enum DeviceSelections {
    enum Kind: String { case block, allow }

    private static let key = "deviceSelections"

    private static var all: [String: Data] {
        AppGroup.defaults.dictionary(forKey: key) as? [String: Data] ?? [:]
    }

    private static func slot(_ kind: Kind, _ id: UUID) -> String { "\(id.uuidString).\(kind.rawValue)" }

    static func data(for kind: Kind, of id: UUID) -> Data? { all[slot(kind, id)] }

    static func set(_ data: Data?, for kind: Kind, of id: UUID) {
        var map = all
        map[slot(kind, id)] = data
        AppGroup.defaults.set(map, forKey: key)
    }

    /// Take `data` as this device's choice unless one is already kept.
    /// Returns whether anything was taken.
    @discardableResult
    static func adopt(_ data: Data?, for kind: Kind, of id: UUID) -> Bool {
        guard let data, Self.data(for: kind, of: id) == nil else { return false }
        set(data, for: kind, of: id)
        return true
    }

    static func remove(_ id: UUID) {
        var map = all
        map[slot(.block, id)] = nil
        map[slot(.allow, id)] = nil
        AppGroup.defaults.set(map, forKey: key)
    }
}

// MARK: - The one way to read and write app choices

/// Read this device's choice first, then the old Core Data field (installs
/// from before sync). Write this device's choice always, and the Core Data
/// field only while sync is off, so a token can never reach iCloud.
private func readSelection(_ kind: DeviceSelections.Kind, id: UUID?, legacy: Data?) -> FamilyActivitySelection {
    if let id, let data = DeviceSelections.data(for: kind, of: id) { return SelectionCodec.decode(data) }
    return SelectionCodec.decode(legacy)
}

extension FocusProfile {
    var blockSelection: FamilyActivitySelection {
        get { readSelection(.block, id: id, legacy: blockSelectionData) }
        set { store(newValue, .block) }
    }

    var allowSelection: FamilyActivitySelection {
        get { readSelection(.allow, id: id, legacy: allowSelectionData) }
        set { store(newValue, .allow) }
    }

    private func store(_ selection: FamilyActivitySelection, _ kind: DeviceSelections.Kind) {
        let data = SelectionCodec.encode(selection)
        if let id { DeviceSelections.set(data, for: kind, of: id) }
        let legacy = CloudSync.isRequested ? nil : data
        switch kind {
        case .block: blockSelectionData = legacy
        case .allow: allowSelectionData = legacy
        }
    }
}

extension FocusSchedule {
    var blockSelection: FamilyActivitySelection {
        get { readSelection(.block, id: id, legacy: blockSelectionData) }
        set { store(newValue, .block) }
    }

    var allowSelection: FamilyActivitySelection {
        get { readSelection(.allow, id: id, legacy: allowSelectionData) }
        set { store(newValue, .allow) }
    }

    private func store(_ selection: FamilyActivitySelection, _ kind: DeviceSelections.Kind) {
        let data = SelectionCodec.encode(selection)
        if let id { DeviceSelections.set(data, for: kind, of: id) }
        let legacy = CloudSync.isRequested ? nil : data
        switch kind {
        case .block: blockSelectionData = legacy
        case .allow: allowSelectionData = legacy
        }
    }
}
