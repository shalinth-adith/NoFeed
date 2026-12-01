//
//  CloudSyncTests.swift
//  NoFeedTests
//
//  iCloud sync's one hard rule: Screen Time app choices never reach the
//  synced database. They live on the device, the Core Data fields are emptied
//  when sync is turned on, and are never written again while it is on. Also
//  that two devices' default profiles merge into one set.
//

import Testing
import CoreData
import FamilyControls
import Foundation
@testable import NoFeed

@MainActor
@Suite(.serialized)
struct CloudSyncTests {

    private let context = PersistenceController(inMemory: true).container.viewContext
    private let requestedKey = "iCloudSyncRequested"

    /// Bytes standing in for an encoded selection. `FamilyActivitySelection`
    /// cannot be filled outside an authorised device, so the stored bytes are
    /// what is checked.
    private let tokens = Data("device-specific tokens".utf8)

    private func makeProfile(_ name: String, createdAt: Date = Date()) -> FocusProfile {
        let profile = FocusProfile(context: context)
        profile.id = UUID()
        profile.name = name
        profile.createdAt = createdAt
        return profile
    }

    private func cleanUp(_ ids: [UUID?]) {
        AppGroup.defaults.removeObject(forKey: requestedKey)
        ids.compactMap { $0 }.forEach(DeviceSelections.remove)
    }

    @Test func turningSyncOnMovesAppChoicesOffTheDatabase() throws {
        let profile = makeProfile("Sync test \(UUID().uuidString)")
        profile.blockSelectionData = tokens
        let schedule = FocusSchedule(context: context)
        schedule.id = UUID()
        schedule.allowSelectionData = tokens
        try context.save()
        defer { cleanUp([profile.id, schedule.id]) }

        CloudSync.keepSelectionsOnDevice(context: context)

        #expect(profile.blockSelectionData == nil)
        #expect(schedule.allowSelectionData == nil)
        #expect(DeviceSelections.data(for: .block, of: profile.id!) == tokens)
        #expect(DeviceSelections.data(for: .allow, of: schedule.id!) == tokens)
    }

    /// A choice already kept on this device wins over an old database value.
    @Test func aDeviceChoiceIsNotOverwritten() throws {
        let id = UUID()
        defer { cleanUp([id]) }
        let mine = Data("mine".utf8)
        DeviceSelections.set(mine, for: .block, of: id)
        #expect(!DeviceSelections.adopt(tokens, for: .block, of: id))
        #expect(DeviceSelections.data(for: .block, of: id) == mine)
    }

    @Test func whileSyncIsOnChoicesAreWrittenOnlyToTheDevice() throws {
        let profile = makeProfile("Sync write \(UUID().uuidString)")
        defer { cleanUp([profile.id]) }
        AppGroup.defaults.set(true, forKey: requestedKey)

        profile.blockSelection = FamilyActivitySelection()
        #expect(profile.blockSelectionData == nil)
        #expect(DeviceSelections.data(for: .block, of: profile.id!) != nil)
    }

    @Test func whileSyncIsOffTheDatabaseKeepsACopy() throws {
        let profile = makeProfile("Local write \(UUID().uuidString)")
        defer { cleanUp([profile.id]) }
        AppGroup.defaults.set(false, forKey: requestedKey)

        profile.blockSelection = FamilyActivitySelection()
        #expect(profile.blockSelectionData != nil)
    }

    /// Two devices each seeded Work; once synced, one Work is left, the
    /// oldest, so every device keeps the same one.
    @Test func duplicateDefaultProfilesMergeToTheOldest() throws {
        let store = ProfileStore(context: context)   // seeds the four defaults
        let seeded = try #require(store.profiles.first { $0.name == "Work" })
        let fromOtherDevice = makeProfile("Work", createdAt: (seeded.createdAt ?? Date()).addingTimeInterval(60))
        try context.save()
        store.fetch()
        #expect(store.profiles.filter { $0.name == "Work" }.count == 2)

        store.mergeDuplicateProfiles()

        let works = store.profiles.filter { $0.name == "Work" }
        #expect(works.count == 1)
        #expect(works.first?.id == seeded.id)
        #expect(fromOtherDevice.isDeleted || fromOtherDevice.managedObjectContext == nil)
    }
}
