//
//  NoFeedReport.swift
//  NoFeedReport (DeviceActivityReport extension)
//
//  Draws cards 2–9 of the Year End Wrap, one per context: the app's Story player
//  asks for "card 4", shows it, and owns everything else (timing, taps, music,
//  closing), because nothing can travel back from here to the app. This is the only place NoFeed can see
//  how long each app was used: iOS gives Screen Time to this extension, runs it
//  in a sandbox with no network and no way to write anything out, and shows what
//  it draws inside the app's window. The app hosts the view but never receives
//  the numbers, which is how the Wrap shows app minutes and NoFeed still keeps
//  its "no tracking" promise.
//
//  It reads one thing from the App Group: card 1's figures and the profile tone,
//  left there by the app just before it opens the Wrap.
//

import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

@main
struct NoFeedReport: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        YearWrapStoryScene()
    }
}

/// Cards 2–9 in one view for the whole Story (see `.yearWrapStory`). The year
/// is added up once, here, when the view first appears behind card 1.
struct YearWrapStoryScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .yearWrapStory
    let content: (WrapScreenTime) -> YearWrapStoryView = { YearWrapStoryView(data: $0) }

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> WrapScreenTime {
        await Self.tally(data)
    }

    private static func tally(_ data: DeviceActivityResults<DeviceActivityData>) async -> WrapScreenTime {
        struct Tally { var name: String; var token: ApplicationToken?; var seconds: TimeInterval; var pickups = 0 }
        var apps: [String: Tally] = [:]
        var days = Set<Date>()
        var year = WrapSeason.year(for: Date())

        for await device in data {
            for await segment in device.activitySegments {
                year = Calendar.current.component(.year, from: segment.dateInterval.start)
                if segment.totalActivityDuration >= 60 { days.insert(segment.dateInterval.start) }
                for await category in segment.categories {
                    for await activity in category.applications {
                        let app = activity.application
                        // NoFeed itself is not one of the apps it is here to talk about.
                        if app.bundleIdentifier?.hasPrefix("me.adithyan.shalinth.Zenly") == true { continue }
                        let key = app.bundleIdentifier ?? app.localizedDisplayName ?? "?"
                        var tally = apps[key] ?? Tally(name: app.localizedDisplayName ?? key, token: app.token, seconds: 0)
                        tally.seconds += activity.totalActivityDuration
                        tally.pickups += activity.numberOfPickups
                        apps[key] = tally
                    }
                }
            }
        }

        let top = apps.sorted { $0.value.seconds > $1.value.seconds }.prefix(5).map { key, tally in
            WrapApp(id: key, name: tally.name,
                    tokenData: tally.token.flatMap { try? JSONEncoder().encode($0) },
                    measuredMinutes: tally.seconds / 60,
                    measuredPickups: tally.pickups)
        }
        return WrapScreenTime(year: year, topApps: Array(top), measuredDays: days.count,
                              daysInYear: WrapSeason.daysIn(year))
    }
}

/// Shows whichever card the app's Story is on. Nothing can travel from the app
/// to here except what it leaves in the App Group, so the app writes the card
/// it is on and this view looks 30 times a second.
///
/// A change cuts straight to the new card, as Stories do, and the card's own
/// entrance does the moving. A cross-fade kept two full cards (and their
/// animations) drawing at once in this small process, and every change
/// stuttered.
struct YearWrapStoryView: View {
    let data: WrapScreenTime
    @State private var shown = Page(card: 0, page: 0)
    private let tick = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    private struct Page: Equatable {
        let card: Int
        let page: Int
    }

    var body: some View {
        ZStack {
            WrapPalette.ground.ignoresSafeArea()
            // Card 1 is the app's own, drawn over this; nothing to show under it.
            if shown.card >= 1 {
                YearWrapReportView(card: shown.card, data: data).id(shown.page)
            }
        }
        .onAppear(perform: follow)
        .onReceive(tick) { _ in follow() }
    }

    private func follow() {
        let now = WrapNowPlaying.read(AppGroup.defaults)
        let next = Page(card: min(max(now.card, 0), 8), page: now.page)
        if next != shown { shown = next }
    }
}

struct YearWrapReportView: View {
    let card: Int
    let data: WrapScreenTime

    var body: some View {
        let focus = WrapHandoff.load(year: data.year, defaults: AppGroup.defaults)
        WrapScreenTimeCard(index: card, data: data, focus: focus,
                           tone: Color(hex: focus?.accentHex ?? WrapPalette.defaultTone),
                           icon: Self.icon)
    }

    /// The app's real icon, drawn by Screen Time from its token.
    static let icon: WrapIcon = { app, size in
        if let data = app.tokenData, let token = try? JSONDecoder().decode(ApplicationToken.self, from: data) {
            return AnyView(Label(token)
                .labelStyle(.iconOnly)
                .scaleEffect(size / 30)
                .frame(width: size, height: size))
        }
        return AnyView(WrapInitialIcon(app: app, size: size))
    }
}
