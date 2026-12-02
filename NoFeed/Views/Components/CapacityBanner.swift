//
//  CapacityBanner.swift
//  NoFeed
//
//  Shown when iOS refused to run a schedule, limit or place because NoFeed
//  already runs the most it allows. Styled like `StoreProblemBanner`; says
//  what isn't running and the one thing that fixes it.
//

import SwiftUI

struct CapacityBanner: View {
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ZTheme.Palette.alert.readable)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Too many schedules and limits")
                    .font(ZTheme.Font.body(14, weight: .semibold))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Text("iOS runs up to 20 schedules, limits and places at once, so the last one you turned on isn\u{2019}t running. Turn another off, then turn this one off and on again.")
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ZTheme.Palette.text(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ZTheme.Palette.text(0.72))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: ZTheme.Radius.chip, style: .continuous)
                .fill(ZTheme.Palette.matte)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ZTheme.Radius.chip, style: .continuous)
                .strokeBorder(ZTheme.Palette.alert.opacity(0.5), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capacity-banner")
    }
}
