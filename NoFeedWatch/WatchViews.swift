//
//  WatchViews.swift
//  NoFeedWatch
//
//  The two screens: pick a profile to start, and the running session with
//  its countdown and hold to end. Same quiet look as the iPhone: one tone,
//  no confetti.
//

import SwiftUI

extension Color {
    /// "7C93E8" → Color. Kept here: the iPhone's helper drags in UIKit.
    init(watchHex hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: .alphanumerics.inverted), radix: 16) ?? 0x7C93E8
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

// MARK: - Start

struct WatchStartView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        List {
            if !model.state.canBlock {
                Text("Allow Screen Time in NoFeed on your iPhone first.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.state.profiles) { profile in
                Button {
                    model.start(profile)
                } label: {
                    HStack {
                        Circle()
                            .fill(Color(watchHex: profile.accentHex))
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: profile.name)
                                .font(.headline)
                            Text("\(profile.minutes) min")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(model.isSending || !model.state.canBlock)
                .accessibilityHint(Text("Starts this profile on your iPhone"))
            }
            if let error = model.lastError {
                Text(verbatim: error)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .navigationTitle("NoFeed")
    }
}

// MARK: - Running

struct WatchSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var holdProgress: Double = 0
    @State private var holdTask: Task<Void, Never>?

    private var state: WatchState { model.state }
    private var tone: Color { Color(watchHex: state.accentHex ?? "7C93E8") }

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: eyebrow)
                .font(.caption2)
                .tracking(1.5)
                .foregroundStyle(.secondary)

            countdown
                .font(.system(size: 40, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            if state.phase == .focus {
                holdToEnd
            } else if state.phase == .held {
                Text("Held on your iPhone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let error = model.lastError {
                Text(verbatim: error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 6)
    }

    private var eyebrow: String {
        let name = (state.profileName ?? "").uppercased()
        switch state.phase {
        case .breakTime: return String(localized: "BREAK")
        case .held: return String(localized: "HELD · \(name)")
        default: return String(localized: "FOCUSING · \(name)")
        }
    }

    /// Counts itself down: watchOS redraws a timer text without waking the app.
    @ViewBuilder
    private var countdown: some View {
        if let end = state.endsAt, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
        } else if let seconds = state.remainingSeconds {
            Text(verbatim: String(format: "%02d:%02d", seconds / 60, seconds % 60))
        } else {
            Text("Done")
        }
    }

    // MARK: Hold to end

    /// A ring that fills while the finger stays down: three seconds, or a full
    /// minute for a strict or locked session, as on the iPhone.
    private var holdToEnd: some View {
        ZStack {
            Circle()
                .stroke(tone.opacity(0.25), lineWidth: 4)
            Circle()
                .trim(from: 0, to: holdProgress)
                .stroke(tone, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(state.isStrict ? "Hold 1 min to end" : "Hold to end")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .padding(8)
        }
        .frame(width: 74, height: 74)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: state.holdSeconds, maximumDistance: 30) {
            holdTask?.cancel()
            holdProgress = 1
            model.endEarly()
        } onPressingChanged: { pressing in
            pressing ? beginHold() : cancelHold()
        }
        .accessibilityLabel(Text(state.isStrict ? "Hold for a minute to end early" : "Hold to end early"))
    }

    private func beginHold() {
        holdTask?.cancel()
        let duration = state.holdSeconds
        let start = Date()
        holdTask = Task {
            while !Task.isCancelled {
                holdProgress = min(1, Date().timeIntervalSince(start) / duration)
                if holdProgress >= 1 { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func cancelHold() {
        holdTask?.cancel()
        if holdProgress < 1 {
            withAnimation(.easeOut(duration: 0.2)) { holdProgress = 0 }
        }
    }
}
