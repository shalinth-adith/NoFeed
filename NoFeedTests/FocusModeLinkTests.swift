//
//  FocusModeLinkTests.swift
//  NoFeedTests
//
//  The Focus filter: a Focus turning on registers the profile as an enforcer
//  that ends on its own after twelve hours; turning off ends it at once.
//  Checked on the store, since `ManagedSettingsStore` does nothing outside an
//  authorised device (see `ShortSessionShieldTests`).
//

import Testing
import CoreData
import DeviceActivity
import Foundation
@testable import NoFeed

@MainActor
@Suite(.serialized)
struct FocusModeLinkTests {

    /// One activity per test, so nothing here touches the real link's entry.
    private let activity = DeviceActivityName("test.zenly.focusmode.\(UUID().uuidString)")
    private let context = PersistenceController(inMemory: true).container.viewContext

    private func makeProfile(name: String = "Focus link test", strict: Bool = false) -> FocusProfile {
        let profile = FocusProfile(context: context)
        profile.id = UUID()
        profile.name = name
        profile.focusMinutes = 25
        profile.blockAllApps = true
        profile.isStrict = strict
        try? context.save()
        return profile
    }

    private func activate(_ id: UUID, blocks: Bool = true) {
        FocusModeLink.activate(profileID: id, blocks: blocks, activity: activity,
                               context: context, reconcile: false)
    }

    private func cleanUp() {
        FocusModeLink.deactivate(activity: activity, reconcile: false)
    }

    @Test func turningTheFocusOnBlocksForTwelveHoursAtMost() throws {
        defer { cleanUp() }
        let profile = makeProfile()
        let before = Date()
        activate(profile.id!)

        #expect(FocusModeLink.isBlocking(activity: activity))
        #expect(AppGroup.defaults.string(forKey: FocusModeLink.profileKey) == profile.name)

        let window = try #require(ActivityShieldStore.absoluteWindow(for: activity.rawValue))
        let hours = window.end.timeIntervalSince(window.start) / 3600
        #expect(abs(hours - 12) < 0.01)
        #expect(window.start >= before.addingTimeInterval(-1))

        // A lost "off" cannot keep it up past the cap.
        #expect(!FocusModeLink.isBlocking(activity: activity, now: window.end.addingTimeInterval(60)))
    }

    @Test func turningTheFocusOffEndsTheBlock() {
        defer { cleanUp() }
        let profile = makeProfile()
        activate(profile.id!)
        FocusModeLink.deactivate(activity: activity, reconcile: false)

        #expect(!FocusModeLink.isBlocking(activity: activity))
        #expect(AppGroup.defaults.string(forKey: FocusModeLink.profileKey) == nil)
    }

    @Test func switchOnlyBlocksNothing() {
        defer { cleanUp() }
        let profile = makeProfile()
        activate(profile.id!, blocks: false)

        #expect(!FocusModeLink.isBlocking(activity: activity))
        #expect(AppGroup.defaults.string(forKey: FocusModeLink.profileKey) == profile.name)
    }

    /// Changing the filter from blocking to switch-only, with the Focus on,
    /// drops the block that was already up.
    @Test func switchingToSwitchOnlyDropsAnEarlierBlock() {
        defer { cleanUp() }
        let profile = makeProfile()
        activate(profile.id!)
        activate(profile.id!, blocks: false)
        #expect(!FocusModeLink.isBlocking(activity: activity))
    }

    @Test func aDeletedProfileLeavesNoBlock() {
        defer { cleanUp() }
        let profile = makeProfile()
        activate(profile.id!)
        activate(UUID())
        #expect(!FocusModeLink.isBlocking(activity: activity))
    }

    @Test func aStrictProfileStaysStrictUnderTheFocus() {
        defer { cleanUp() }
        let profile = makeProfile(strict: true)
        activate(profile.id!)
        #expect(ActivityShieldStore.isStrict(for: activity.rawValue))
        #expect(!ActivityShieldStore.isMindful(for: activity.rawValue))
    }

    @Test func aPausedProfilePausesUnderTheFocus() {
        defer { cleanUp(); MindfulPause.set(false, forProfile: "Focus link pause test") }
        let profile = makeProfile(name: "Focus link pause test")
        MindfulPause.set(true, forProfile: "Focus link pause test")
        activate(profile.id!)
        #expect(ActivityShieldStore.isMindful(for: activity.rawValue))
    }
}
