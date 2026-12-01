//
//  WatchFaceView.swift
//  NoFeedWatchWidget (+ NoFeedWatch, for its DEBUG preview)
//
//  The watch face complication's views: the countdown ring during a session,
//  today's Moon Garden plant otherwise. Lives in the shared folder so the
//  Watch app can draw it in a DEBUG preview: the Simulator's face editor
//  cannot place a complication to look at.
//

import SwiftUI
import WidgetKit

/// One moment on the face.
struct WatchFaceEntry: TimelineEntry {
    let date: Date
    let state: WatchState
    /// Whether the session is running at this entry's date. The entry at the
    /// phase's end shows the garden even before the iPhone says it ended.
    let isRunning: Bool
}

struct WatchFaceView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: WatchFaceEntry
    /// Set only by the Watch app's DEBUG preview; on the face the system's
    /// family is used.
    var previewFamily: WidgetFamily? = nil

    private var family: WidgetFamily { previewFamily ?? environmentFamily }

    private var state: WatchState { entry.state }
    private var sessions: Int { state.sessionsToday(now: entry.date) }
    private var tone: Color { Color(watchHex: entry.isRunning ? state.accentHex : state.todayHex) }

    var body: some View {
        Group {
            if entry.isRunning {
                running
            } else {
                garden
            }
        }
        .containerBackground(.clear, for: .widget)
    }

    // MARK: Running

    @ViewBuilder
    private var running: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: eyebrow)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tone)
                    .widgetAccentable()
                    .lineLimit(1)
                countdownText
                    .font(.system(size: 24, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                progressBar
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            // "Work · 12:34" — one line of text, the face's own font.
            if let end = state.endsAt, state.phase != .held {
                Text("\(state.profileName ?? "") · \(Text(timerInterval: entry.date...end, countsDown: true))")
            } else {
                Text(verbatim: eyebrow.capitalized)
            }
        case .accessoryCorner:
            countdownText
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .monospacedDigit()
                .widgetLabel { progressBar }
        default:
            ringProgress
        }
    }

    private var eyebrow: String {
        let name = (state.profileName ?? "").uppercased()
        switch state.phase {
        case .breakTime: return String(localized: "BREAK")
        case .held: return String(localized: "HELD · \(name)")
        default: return String(localized: "FOCUSING · \(name)")
        }
    }

    /// The countdown ring: fills by itself as the phase runs.
    @ViewBuilder
    private var ringProgress: some View {
        if let start = state.startedAt, let end = state.endsAt, state.phase != .held, end > entry.date {
            ProgressView(timerInterval: start...end, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                Text(timerInterval: entry.date...end, countsDown: true)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .monospacedDigit()
            }
            .progressViewStyle(.circular)
            .tint(tone)
        } else {
            // Held: a still ring at how far it got.
            Gauge(value: heldFraction) {
                EmptyView()
            } currentValueLabel: {
                Image(systemName: "pause.fill").font(.system(size: 12))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tone)
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if let start = state.startedAt, let end = state.endsAt, state.phase != .held, end > entry.date {
            ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear)
                .tint(tone)
        } else {
            ProgressView(value: heldFraction)
                .progressViewStyle(.linear)
                .tint(tone)
        }
    }

    private var countdownText: Text {
        if let end = state.endsAt, state.phase != .held, end > entry.date {
            return Text(timerInterval: entry.date...end, countsDown: true)
        }
        if let seconds = state.remainingSeconds {
            return Text(verbatim: String(format: "%d:%02d", seconds / 60, seconds % 60))
        }
        return Text(verbatim: "–")
    }

    private var heldFraction: Double {
        guard let total = state.totalSeconds, total > 0, let left = state.remainingSeconds else { return 0 }
        return min(1, max(0, 1 - Double(left) / Double(total)))
    }

    // MARK: Garden

    @ViewBuilder
    private var garden: some View {
        switch family {
        case .accessoryRectangular:
            HStack(spacing: 8) {
                PlantGlyph(sessions: sessions)
                    .foregroundStyle(tone)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Moon garden")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tone)
                        .widgetAccentable()
                    Text(verbatim: gardenLine)
                        .font(.system(size: 15))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
        case .accessoryInline:
            Text(verbatim: "NoFeed · " + gardenLine)
        case .accessoryCorner:
            PlantGlyph(sessions: sessions)
                .foregroundStyle(tone)
                .padding(4)
                .widgetLabel {
                    Gauge(value: Double(min(sessions, PlantGlyph.sessionsToFlower)),
                          in: 0...Double(PlantGlyph.sessionsToFlower)) { EmptyView() }
                        .tint(tone)
                }
        default:
            // The plant, ringed by today's progress toward its flower.
            Gauge(value: Double(min(sessions, PlantGlyph.sessionsToFlower)),
                  in: 0...Double(PlantGlyph.sessionsToFlower)) {
                EmptyView()
            } currentValueLabel: {
                PlantGlyph(sessions: sessions)
                    .foregroundStyle(tone)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tone)
        }
    }

    /// "Today's seed", "3 of 5 today", "In flower today".
    private var gardenLine: String {
        if sessions == 0 { return String(localized: "Today\u{2019}s seed") }
        if sessions >= PlantGlyph.sessionsToFlower { return String(localized: "In flower today") }
        return String(localized: "\(sessions) of \(PlantGlyph.sessionsToFlower) today")
    }
}

