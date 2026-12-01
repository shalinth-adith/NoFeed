//
//  TogetherSheet.swift
//  NoFeed
//
//  "Focus with a friend", from the session screen. Two ways to invite, and
//  one plain sentence about what is shared. See `FocusTogether`.
//

import GroupActivities
import SwiftUI

struct TogetherSheet: View {
    @Environment(FocusTogether.self) private var together
    @Environment(\.dismiss) private var dismiss
    @StateObject private var groupState = GroupStateObserver()

    let minutes: Int
    let endsAt: Date

    private var tone: Color { ZTheme.Palette.tone }
    private var invite: TogetherInvite { TogetherInvite(minutes: minutes, endsAt: endsAt) }
    private var endTime: String { endsAt.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        ZStack {
            NoFeedBackground()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Focus with a friend")
                        .font(ZTheme.Font.display(22, weight: .semibold))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(ZTheme.Font.body(15))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .frame(minHeight: 44)
                }
                .padding(.bottom, 8)

                Text("They focus until \(endTime) too. With SharePlay, you each see whether the other held.")
                    .font(ZTheme.Font.body(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 22)

                if together.isConnected {
                    connected
                } else {
                    inviteButtons
                }

                Spacer(minLength: 12)

                Text("Shared only with them, through SharePlay: when you end and whether you held. Never your name, profile or apps.")
                    .font(ZTheme.Font.body(12.5))
                    .foregroundStyle(ZTheme.Palette.text(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Inviting

    @ViewBuilder
    private var inviteButtons: some View {
        VStack(spacing: 12) {
            // In a FaceTime call SharePlay starts straight away; otherwise the
            // share sheet offers it through Messages.
            if groupState.isEligibleForGroupSession {
                Button {
                    Task { await together.activateInCall(minutes: minutes, endsAt: endsAt) }
                } label: {
                    Text("Start SharePlay")
                }
                .buttonStyle(QuietCTAStyle(tone: tone, isReady: true))
                .accessibilityIdentifier("together-shareplay")
            } else {
                ShareLink(item: together.activity(minutes: minutes, endsAt: endsAt),
                          preview: SharePreview(Text("Focus together"))) {
                    Text("Invite with SharePlay")
                }
                .buttonStyle(QuietCTAStyle(tone: tone, isReady: true))
                .accessibilityIdentifier("together-shareplay")
            }

            ShareLink(item: invite.webURL,
                      message: Text("Focus with me until \(endTime)?")) {
                Text("Send an invite link")
                    .font(ZTheme.Font.body(15, weight: .medium))
                    .foregroundStyle(tone.readable)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("together-link")

            Text("A link works without SharePlay: they focus until the same time, but neither of you sees the other.")
                .font(ZTheme.Font.body(12.5))
                .foregroundStyle(ZTheme.Palette.text(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Connected

    private var connected: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Circle().fill(tone).frame(width: 8, height: 8)
                Text("Connected on SharePlay")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
            }
            Button {
                together.leave()
                dismiss()
            } label: {
                Text("Leave SharePlay")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.alert)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("together-leave")
        }
    }
}
