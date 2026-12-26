//
//  NoFeedReport.swift
//  NoFeedReport (DeviceActivityReport extension)
//
//  Draws cards 2–9 of the Year End Wrap. This is the only place NoFeed can see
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
        YearWrapScene { data in
            YearWrapReportView(data: data)
        }
    }
}

struct YearWrapScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .yearWrap
    let content: (WrapScreenTime) -> YearWrapReportView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> WrapScreenTime {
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

struct YearWrapReportView: View {
    let data: WrapScreenTime

    var body: some View {
        let focus = WrapHandoff.load(year: data.year, defaults: AppGroup.defaults)
        WrapScreenTimeStory(data: data, focus: focus,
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
