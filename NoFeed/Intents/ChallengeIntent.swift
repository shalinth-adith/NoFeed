//
//  ChallengeIntent.swift
//  NoFeed
//
//  Exposes the weekly challenge to Siri / Shortcuts via AppIntents.
//

import AppIntents

/// The type name is kept from the daily version so Shortcuts users already
/// have don't break; it now answers with the week's challenge.
struct TodaysChallengeIntent: AppIntent {
    static var title: LocalizedStringResource = "This Week's Focus Challenge"
    static var description = IntentDescription("Check this week's NoFeed challenge and your progress.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let service = ChallengeService(notify: false)
        let challenge = service.challenge
        let progress = challenge.progressText(service.progress)
        if service.isComplete {
            return .result(dialog: "Done: \(challenge.doneLine).")
        } else {
            return .result(dialog: "This week: \(challenge.title). You're at \(progress).")
        }
    }
}

struct NoFeedShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: [
                "Start a focus session in \(.applicationName)",
                "Start \(.applicationName) focus"
            ],
            shortTitle: "Start Focus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: TodaysChallengeIntent(),
            phrases: [
                "Check my \(.applicationName) challenge",
                "What's my \(.applicationName) focus challenge"
            ],
            shortTitle: "Weekly Challenge",
            systemImageName: "checklist"
        )
    }
}
