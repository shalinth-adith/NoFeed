//
//  NoFeedWatchWidget.swift
//  NoFeedWatchWidget
//
//  NoFeed on the watch face. During a session: the countdown, in a ring that
//  fills in the profile's tone. Otherwise: today's Moon Garden plant, ringed
//  by how far today is toward the fifth session that opens it into the
//  eclipse.
//
//  It reads the state the Watch app keeps (`WatchFaceStore`). The iPhone
//  wakes the Watch app with a complication update whenever what this shows
//  changes, and the timeline carries the rest: the countdown ticks by itself
//  (`Text(timerInterval:)`), the face turns to the garden when the phase
//  ends, and back to a seed at midnight.
//

import SwiftUI
import WidgetKit

struct WatchFaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchFaceEntry {
        WatchFaceEntry(date: .now, state: Self.sample, isRunning: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchFaceEntry) -> Void) {
        let state = WatchFaceStore.load()
        completion(WatchFaceEntry(date: .now, state: context.isPreview && state.profiles.isEmpty ? Self.sample : state,
                                  isRunning: Self.isRunning(state, at: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchFaceEntry>) -> Void) {
        let now = Date()
        let state = WatchFaceStore.load()
        var entries = [WatchFaceEntry(date: now, state: state, isRunning: Self.isRunning(state, at: now))]
        // When the phase ends, the face goes back to the garden by itself.
        if let end = state.endsAt, end > now, state.phase != .held {
            entries.append(WatchFaceEntry(date: end, state: state, isRunning: false))
        }
        // At midnight today's plant is a seed again.
        let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86_400)
        if !entries.contains(where: { $0.date >= midnight }) {
            entries.append(WatchFaceEntry(date: midnight, state: state, isRunning: false))
        }
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(60))))
    }

    static func isRunning(_ state: WatchState, at date: Date) -> Bool {
        switch state.phase {
        case .idle: return false
        case .held: return true
        case .focus, .breakTime: return (state.endsAt ?? .distantPast) > date
        }
    }

    /// A morning in progress, for the face gallery.
    static let sample = WatchState(phase: .idle, isStrict: false, profiles: [], canBlock: true,
                                   todaySessions: 3, todayHex: "7C93E8", todayDay: Date())
}

// MARK: - Widget

struct NoFeedWatchFace: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NoFeedWatchFace", provider: WatchFaceProvider()) { entry in
            WatchFaceView(entry: entry)
        }
        .configurationDisplayName("NoFeed")
        .description("Your session's countdown, and today's Moon garden plant.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

@main
struct NoFeedWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        NoFeedWatchFace()
    }
}
