//
//  FocusFilterIntent.swift
//  NoFeed
//
//  The NoFeed Focus filter, set up in iOS Settings › Focus › (a Focus) ›
//  Focus Filters. When that Focus turns on, the chosen profile's apps are
//  blocked and Home switches to it; when it turns off, the block ends.
//
//  iOS calls `perform()` on both edges: with the configured values when the
//  Focus turns on, and with the parameters back at their defaults (no profile)
//  when it turns off. The work is in `FocusModeLink`, including why a block
//  started here ends on its own after twelve hours even if the "off" is lost.
//

import AppIntents

struct ApplyFocusProfileIntent: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "NoFeed Focus Profile"
    static var description: IntentDescription? =
        "Block a profile’s apps while this Focus is on."

    @Parameter(title: "Profile")
    var profile: FocusProfileEntity?

    /// Off keeps the filter's original behaviour: switch Home to the profile,
    /// block nothing.
    @Parameter(title: "Block its apps", default: true)
    var blocksApps: Bool

    var displayRepresentation: DisplayRepresentation {
        guard let profile else { return DisplayRepresentation(title: "NoFeed profile") }
        return blocksApps
            ? DisplayRepresentation(title: "Block \(profile.name)",
                                    subtitle: "Until this Focus ends, 12 hours at most")
            : DisplayRepresentation(title: "Switch to \(profile.name)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let profile {
            FocusModeLink.activate(profileID: profile.id, blocks: blocksApps)
        } else {
            FocusModeLink.deactivate()
        }
        return .result()
    }
}
