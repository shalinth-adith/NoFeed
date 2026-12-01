//
//  WatchFacePreview.swift
//  NoFeedWatch
//
//  DEBUG only: the watch face complication at its real sizes, in every plant
//  stage and while a session runs, so it can be looked at on a Simulator,
//  whose face editor cannot place a complication. Launch the Watch app with
//  `NoFeedPreviewFace`.
//

#if DEBUG
import SwiftUI
import WidgetKit

struct WatchFacePreview: View {
    private let now = Date()

    private func garden(_ sessions: Int) -> WatchFaceEntry {
        WatchFaceEntry(date: now,
                       state: WatchState(phase: .idle, isStrict: false, profiles: [], canBlock: true,
                                         todaySessions: sessions, todayHex: "7C93E8", todayDay: now),
                       isRunning: false)
    }

    private var running: WatchFaceEntry {
        WatchFaceEntry(date: now,
                       state: WatchState(phase: .focus, profileName: "Work", accentHex: "7C93E8",
                                         endsAt: now.addingTimeInterval(17 * 60), isStrict: false,
                                         profiles: [], canBlock: true, totalSeconds: 25 * 60,
                                         todaySessions: 2, todayHex: "7C93E8", todayDay: now),
                       isRunning: true)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: "Plant 0–5").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    ForEach(0...5, id: \.self) { n in
                        PlantGlyph(sessions: n)
                            .foregroundStyle(Color(watchHex: "7C93E8"))
                            .frame(width: 28, height: 28)
                    }
                }
                Text(verbatim: "Circular").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach([0, 3, 5], id: \.self) { n in
                        circular(garden(n))
                    }
                    circular(running)
                }
                Text(verbatim: "Rectangular").font(.caption2).foregroundStyle(.secondary)
                rectangular(garden(3))
                rectangular(garden(5))
                rectangular(running)
                Text(verbatim: "Inline").font(.caption2).foregroundStyle(.secondary)
                WatchFaceView(entry: garden(3), previewFamily: .accessoryInline)
                    .font(.system(size: 13))
                WatchFaceView(entry: running, previewFamily: .accessoryInline)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 4)
        }
    }

    private func circular(_ entry: WatchFaceEntry) -> some View {
        WatchFaceView(entry: entry, previewFamily: .accessoryCircular)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color.white.opacity(0.08)))
    }

    private func rectangular(_ entry: WatchFaceEntry) -> some View {
        WatchFaceView(entry: entry, previewFamily: .accessoryRectangular)
            .frame(width: 168, height: 56)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
    }
}
#endif
