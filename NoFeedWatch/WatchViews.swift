//
//  WatchViews.swift
//  NoFeedWatch
//
//  The two screens: pick a profile to start, and the running session with
//  its countdown and hold to end. Same quiet look as the iPhone: one tone,
//  no confetti.
//

import SwiftUI
import WatchKit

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

/// The running session: the countdown inside a ring that fills in the
/// profile's tone (as on the iPhone), and a capsule that fills while you
/// hold it to end early.
struct WatchSessionView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var holdProgress: Double = 0
    @State private var holdTask: Task<Void, Never>?

    private var state: WatchState { model.state }
    private var tone: Color { Color(watchHex: state.accentHex) }
    private var isHeld: Bool { state.phase == .held }

    var body: some View {
        GeometryReader { proxy in
            // Sized from the screen, so 41mm and 46mm both fit the ring and
            // the capsule without scrolling.
            let ring = min(proxy.size.width * 0.74, proxy.size.height * 0.56)
            VStack(spacing: 0) {
                Text(verbatim: eyebrow)
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(tone.opacity(isHeld ? 0.5 : 0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 10)

                ringView(diameter: ring)

                Spacer(minLength: 6)

                footer
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut(duration: 0.3), value: state.phase)
    }

    private var eyebrow: String {
        let name = (state.profileName ?? "").uppercased()
        switch state.phase {
        case .breakTime: return String(localized: "BREAK")
        case .held: return String(localized: "HELD · \(name)")
        default: return String(localized: "FOCUSING · \(name)")
        }
    }

    // MARK: Ring

    private func ringView(diameter: CGFloat) -> some View {
        // Once a second while the wrist is up; once a minute in Always On,
        // where the screen barely redraws anyway.
        TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 60 : 1)) { context in
            let progress = fraction(at: context.date)
            ZStack {
                Circle()
                    .stroke(tone.opacity(0.18), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tone.opacity(isHeld ? 0.45 : 1),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.9), value: progress)
                VStack(spacing: 2) {
                    countdown
                        .font(.system(size: diameter * 0.26, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isHeld ? .secondary : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(isHeld ? "HELD" : "LEFT")
                        .font(.system(size: 9, weight: .medium))
                        .tracking(1.6)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: diameter, height: diameter)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: eyebrow.capitalized))
        .accessibilityValue(countdown)
    }

    /// How much of the phase has gone, 0 to 1.
    private func fraction(at now: Date) -> Double {
        guard let total = state.totalSeconds, total > 0 else { return 0 }
        if isHeld, let left = state.remainingSeconds {
            return min(1, max(0, 1 - Double(left) / Double(total)))
        }
        guard let start = state.startedAt else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / Double(total)))
    }

    /// Counts itself down: watchOS redraws a timer text without waking the app.
    private var countdown: Text {
        if let end = state.endsAt, end > Date() {
            return Text(timerInterval: Date()...end, countsDown: true)
        }
        if let seconds = state.remainingSeconds {
            return Text(verbatim: String(format: "%d:%02d", seconds / 60, seconds % 60))
        }
        return Text("Done")
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 4) {
            switch state.phase {
            case .focus:
                holdToEnd
            case .held:
                Text("Held on your iPhone")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(height: 34)
            default:
                EmptyView()
            }
            if let error = model.lastError {
                Text(verbatim: error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: Hold to end

    /// A capsule that fills with the tone while the finger stays down: three
    /// seconds, or a full minute for a strict or locked session, as on the
    /// iPhone. Letting go early drains it.
    private var holdToEnd: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(tone.opacity(0.18))
            GeometryReader { proxy in
                Capsule()
                    .fill(tone)
                    .frame(width: max(proxy.size.height, proxy.size.width * holdProgress))
                    .opacity(holdProgress > 0 ? 1 : 0)
            }
            Text(state.isStrict ? "Hold 1 min to end" : "Hold to end")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(holdProgress > 0.5 ? Color.black : Color.white)
                .frame(maxWidth: .infinity)
        }
        .frame(height: 34)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: state.holdSeconds, maximumDistance: 30) {
            holdTask?.cancel()
            holdProgress = 1
            WKInterfaceDevice.current().play(.click)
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
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private func cancelHold() {
        holdTask?.cancel()
        if holdProgress < 1 {
            withAnimation(.easeOut(duration: 0.25)) { holdProgress = 0 }
        }
    }
}
