//
//  WatchTone.swift
//  NoFeedWatch + NoFeedWatchWidget
//
//  Profile tones as the iPhone draws them, including its remap of the old
//  saturated defaults (see `ZTheme.tone(forHex:)` and `GardenTone`), so a
//  profile is the same colour on the wrist as in the hand.
//

import SwiftUI

extension Color {
    /// "7C93E8" → Color. Kept here: the iPhone's helper drags in UIKit.
    init(watchHex hex: String?) {
        let remapped: String
        switch (hex ?? "").uppercased() {
        case "1A3FA8", "5C6BFA", "244FC4", "": remapped = "7C93E8"
        case "34C759", "30D158": remapped = "7FBE9A"
        case "FF9F0A", "FF9F40", "FFB257": remapped = "D6A85C"
        default: remapped = hex ?? "7C93E8"
        }
        let value = UInt64(remapped.trimmingCharacters(in: .alphanumerics.inverted), radix: 16) ?? 0x7C93E8
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
