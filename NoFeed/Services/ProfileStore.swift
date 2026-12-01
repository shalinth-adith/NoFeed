//
//  ProfileStore.swift
//  NoFeed
//
//  Owns FocusProfiles (Core Data) and the active-profile selection. Seeds the
//  three default profiles (Work / Study / Gym) on first launch. A profile
//  bundles a block/allow selection, strict mode, and focus/break lengths — the
//  unit a focus session is started from.
//

import Foundation
import CoreData
import FamilyControls
import Observation

/// Editable representation of a profile, used by the edit screen.
struct ProfileDraft {
    var name: String = ""
    var iconName: String = "brain.head.profile"
    var accentHex: String = "7C93E8"
    var focusMinutes: Int = 25
    var breakMinutes: Int = 5
    var isStrict: Bool = false
    /// "Pause, don't block". Kept in the App Group by name, not on the entity;
    /// see `MindfulPause` for why.
    var isMindful: Bool = false
    /// "Lock it" (see `LockedSession`). Only honoured with strict on; kept in
    /// the App Group by name for the same reason as `isMindful`.
    var isLocked: Bool = false
    var blockAllApps: Bool = true
    var allowedWebDomains: String = ""
    var block = FamilyActivitySelection()
    var allow = FamilyActivitySelection()
}

@Observable
@MainActor
final class ProfileStore {
    private(set) var profiles: [FocusProfile] = []

    var activeProfileID: UUID? {
        didSet { AppGroup.defaults.set(activeProfileID?.uuidString, forKey: activeKey) }
    }

    private let context: NSManagedObjectContext
    private let activeKey = "activeProfileID"

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.context = context
        if let stored = AppGroup.defaults.string(forKey: activeKey) {
            activeProfileID = UUID(uuidString: stored)
        }
        seedDefaultsIfNeeded()
        fetch()
        ensureSleepProfileOnce()
        if CloudSync.isActiveThisLaunch {
            mergeDuplicateProfiles()
            NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil,
                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.remoteChanged() }
            }
        }
    }

    // MARK: - iCloud sync

    private var remoteChangeTask: Task<Void, Never>?

    private func remoteChanged() {
        remoteChangeTask?.cancel()
        remoteChangeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.context.refreshAllObjects()
            self.fetch()
            self.mergeDuplicateProfiles()
        }
    }

    /// Two devices each make Work, Study, Gym and Sleep on first launch, and
    /// once they sync both sets meet. Profiles are matched by name (sessions
    /// and schedules refer to them by name too), and the oldest of each name
    /// is kept, with ties broken by id, so every device keeps the same one.
    /// This device's app choices move to the one kept if it has none here.
    func mergeDuplicateProfiles() {
        let groups = Dictionary(grouping: profiles) { ($0.name ?? "").lowercased() }
        var merged = 0
        for (_, group) in groups where group.count > 1 {
            let sorted = group.sorted { a, b in
                let da = a.createdAt ?? .distantFuture, db = b.createdAt ?? .distantFuture
                if da != db { return da < db }
                return (a.id?.uuidString ?? "") < (b.id?.uuidString ?? "")
            }
            let keep = sorted[0]
            for duplicate in sorted.dropFirst() {
                if let keepID = keep.id, let dupID = duplicate.id {
                    DeviceSelections.adopt(DeviceSelections.data(for: .block, of: dupID), for: .block, of: keepID)
                    DeviceSelections.adopt(DeviceSelections.data(for: .allow, of: dupID), for: .allow, of: keepID)
                    DeviceSelections.remove(dupID)
                }
                if activeProfileID == duplicate.id { activeProfileID = keep.id }
                // The relationship cascades on delete. Nothing links sessions
                // to a profile object today (they use the name), but history
                // must never go with a duplicate if something starts to.
                for case let session as FocusSession in duplicate.sessions ?? [] {
                    session.profile = keep
                }
                context.delete(duplicate)
                merged += 1
            }
        }
        guard merged > 0 else { return }
        print("[NoFeed] ProfileStore.mergeDuplicateProfiles: merged \(merged)")
        save()
        fetch()
    }

    var activeProfile: FocusProfile? {
        profiles.first { $0.id == activeProfileID } ?? profiles.first
    }

    func fetch() {
        let request = FocusProfile.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \FocusProfile.sortIndex, ascending: true)]
        profiles = (try? context.fetch(request)) ?? []
        if activeProfileID == nil { activeProfileID = profiles.first?.id }
        // The widget's copy. Every mutation ends in `fetch()`, so this is the
        // one place it needs writing.
        ProfileDirectory.save(profiles.compactMap { profile in
            guard let id = profile.id else { return nil }
            return ProfileSummary(id: id,
                                  name: profile.name ?? "Focus",
                                  accentHex: profile.accentHex ?? "7C93E8",
                                  focusMinutes: Int(profile.focusMinutes))
        })
    }

    func setActive(_ profile: FocusProfile) {
        activeProfileID = profile.id
    }

    func block(for profile: FocusProfile) -> FamilyActivitySelection {
        profile.blockSelection
    }

    func allow(for profile: FocusProfile) -> FamilyActivitySelection {
        profile.allowSelection
    }

    func draft(from profile: FocusProfile) -> ProfileDraft {
        ProfileDraft(
            name: profile.name ?? "",
            iconName: profile.iconName ?? "brain.head.profile",
            accentHex: profile.accentHex ?? "1A3FA8",
            focusMinutes: Int(profile.focusMinutes),
            breakMinutes: Int(profile.breakMinutes),
            isStrict: profile.isStrict,
            isMindful: MindfulPause.isOn(forProfile: profile.name),
            isLocked: LockedSession.isOn(forProfile: profile.name),
            blockAllApps: profile.blockAllApps,
            allowedWebDomains: profile.allowedWebDomains ?? "",
            block: profile.blockSelection,
            allow: profile.allowSelection
        )
    }

    @discardableResult
    func create(from draft: ProfileDraft) -> FocusProfile {
        let profile = FocusProfile(context: context)
        profile.id = UUID()
        profile.createdAt = Date()
        profile.sortIndex = Int16(profiles.count)
        apply(draft, to: profile)
        save()
        fetch()
        return profile
    }

    func update(_ profile: FocusProfile, with draft: ProfileDraft) {
        let oldName = profile.name ?? ""
        // The setting is keyed by name, so a rename takes it along before
        // `apply` writes the new value under the new name.
        if !oldName.isEmpty, oldName != draft.name {
            MindfulPause.set(false, forProfile: oldName)
            LockedSession.set(false, forProfile: oldName)
        }
        apply(draft, to: profile)
        let newName = profile.name ?? ""
        if !oldName.isEmpty, !newName.isEmpty, oldName != newName {
            renameReferences(from: oldName, to: newName)
        }
        save()
        fetch()
        if oldName != newName {
            NotificationCenter.default.post(name: .noFeedProfileRenamed, object: nil)
        }
    }

    /// Sessions and schedules refer to a profile by name. Renaming only the
    /// profile split its history in two and left its schedules pointing at a
    /// name nothing answers to, so a scheduled session stopped starting
    /// itself. Done here, in the same save, so every editor gets it.
    private func renameReferences(from oldName: String, to newName: String) {
        let sessions = FocusSession.fetchRequest()
        sessions.predicate = NSPredicate(format: "profileName == %@", oldName)
        for session in (try? context.fetch(sessions)) ?? [] {
            session.profileName = newName
        }

        let schedules = FocusSchedule.fetchRequest()
        schedules.predicate = NSPredicate(format: "profileName == %@", oldName)
        for schedule in (try? context.fetch(schedules)) ?? [] {
            schedule.profileName = newName
            // A title that was just the old name follows it too.
            if (schedule.title ?? "") == oldName { schedule.title = newName }
        }
    }

    func delete(_ profile: FocusProfile) {
        let wasActive = profile.id == activeProfileID
        MindfulPause.set(false, forProfile: profile.name ?? "")
        LockedSession.set(false, forProfile: profile.name ?? "")
        if let id = profile.id { DeviceSelections.remove(id) }
        context.delete(profile)
        save()
        fetch()
        if wasActive { activeProfileID = profiles.first?.id }
    }

    // MARK: - Reordering

    /// Reorder profiles and persist the new order via `sortIndex`. Both the Home
    /// pill row and the Profiles list read profiles in `sortIndex` order, so they
    /// update together after `fetch()`.
    func move(fromOffsets: IndexSet, toOffset: Int) {
        var reordered = profiles
        reordered.move(fromOffsets: fromOffsets, toOffset: toOffset)
        for (index, profile) in reordered.enumerated() {
            profile.sortIndex = Int16(index)
        }
        save()
        fetch()
    }

    /// Drag-to-reorder helper for the Home pills: move `id` to sit just before
    /// the profile currently at `targetID`.
    func move(id: UUID, before targetID: UUID) {
        guard id != targetID,
              let from = profiles.firstIndex(where: { $0.id == id }),
              let target = profiles.firstIndex(where: { $0.id == targetID }) else { return }
        let destination = target > from ? target + 1 : target
        move(fromOffsets: IndexSet(integer: from), toOffset: destination)
    }

    // MARK: - Private

    private func apply(_ draft: ProfileDraft, to profile: FocusProfile) {
        profile.name = draft.name
        profile.iconName = draft.iconName
        profile.accentHex = draft.accentHex
        profile.focusMinutes = Int16(draft.focusMinutes)
        profile.breakMinutes = Int16(draft.breakMinutes)
        profile.isStrict = draft.isStrict
        MindfulPause.set(draft.isMindful && !draft.isStrict, forProfile: draft.name)
        LockedSession.set(draft.isLocked && draft.isStrict, forProfile: draft.name)
        profile.blockAllApps = draft.blockAllApps
        profile.allowedWebDomains = draft.allowedWebDomains
        profile.blockSelection = draft.block
        profile.allowSelection = draft.allow
    }

    private func save() {
        guard context.hasChanges else { return }
        do { try context.save() }
        catch { StoreHealth.shared.saveFailed(error, in: "ProfileStore") }
    }

    #if DEBUG
    /// Back to the four shipped profiles. UI tests that rename or add profiles
    /// ask for this on launch, so a leftover from an earlier run can never
    /// trip the duplicate-name rule or hide the profile a test expects.
    func resetToDefaultsForUITests() {
        for profile in profiles {
            // Kept outside Core Data, so deleting the entity does not clear it.
            MindfulPause.set(false, forProfile: profile.name ?? "")
            LockedSession.set(false, forProfile: profile.name ?? "")
            context.delete(profile)
        }
        save()
        seedDefaultsIfNeeded()
        fetch()
        activeProfileID = profiles.first?.id
    }
    #endif

    private func seedDefaultsIfNeeded() {
        let request = FocusProfile.fetchRequest()
        let count = (try? context.count(for: request)) ?? 0
        guard count == 0 else { return }

        for (index, draft) in Self.defaultProfiles.enumerated() {
            let profile = FocusProfile(context: context)
            profile.id = UUID()
            profile.createdAt = Date()
            profile.sortIndex = Int16(index)
            apply(draft, to: profile)
        }
        save()
    }

    /// The four Quiet-spec default profiles (Work periwinkle, Study amber, Gym
    /// green, Sleep purple) — the profile row on the Focus screen.
    /// Named in the user's language when they are first created; after that
    /// they are the user's own data and never change with the language.
    private static var defaultProfiles: [ProfileDraft] { [
        ProfileDraft(name: String(localized: "Work", comment: "Default profile name."), iconName: "briefcase.fill", accentHex: "7C93E8",
                     focusMinutes: 25, breakMinutes: 5),
        ProfileDraft(name: String(localized: "Study", comment: "Default profile name."), iconName: "book.fill", accentHex: "D6A85C",
                     focusMinutes: 50, breakMinutes: 10),
        ProfileDraft(name: String(localized: "Gym", comment: "Default profile name."), iconName: "dumbbell.fill", accentHex: "7FBE9A",
                     focusMinutes: 60, breakMinutes: 0),
        ProfileDraft(name: String(localized: "Sleep", comment: "Default profile name."), iconName: "moon.fill", accentHex: "9B8AD6",
                     focusMinutes: 480, breakMinutes: 0)
    ] }

    /// One-time migration for installs seeded before "Sleep" existed: append it
    /// once (guarded by a flag so it never re-adds if the user deletes it).
    private func ensureSleepProfileOnce() {
        let flag = "didAddSleepProfileV3"
        guard !AppGroup.defaults.bool(forKey: flag) else { return }
        AppGroup.defaults.set(true, forKey: flag)

        let request = FocusProfile.fetchRequest()
        let count = (try? context.count(for: request)) ?? 0
        guard count > 0 else { return }   // fresh installs already seed Sleep
        if profiles.contains(where: { ($0.name ?? "").caseInsensitiveCompare("Sleep") == .orderedSame }) {
            return
        }
        let sleep = FocusProfile(context: context)
        sleep.id = UUID()
        sleep.createdAt = Date()
        sleep.sortIndex = Int16(profiles.count)
        apply(Self.defaultProfiles[3], to: sleep)
        save()
        fetch()
    }

}
