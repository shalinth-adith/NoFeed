//
//  LockedSessionRow.swift
//  NoFeed
//
//  The profile editors' "Lock it" switch, a step past strict mode. Shown only
//  while strict is on, because a lock is strict and then some: no early end at
//  all, and no app can be deleted until the session is over. See
//  `LockedSession`.
//
//  Turning strict off leaves `isLocked` as it is but hides the row; the store
//  saves the lock only alongside strict, so a hidden lock is never applied.
//

import SwiftUI

struct LockedSessionRow: View {
    @Binding var isLocked: Bool
    var isStrict: Bool
    var tone: Color

    var body: some View {
        if isStrict {
            QuietToggleRow(title: "Lock it",
                           subtitle: "No early end, and apps can\u{2019}t be deleted. One emergency exit a week",
                           isOn: $isLocked,
                           tone: tone)
                .accessibilityIdentifier("profile-locked")
                .transition(.opacity)
        }
    }
}
