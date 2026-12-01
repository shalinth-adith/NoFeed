//
//  WatchFaceStore.swift
//  NoFeedWatch + NoFeedWatchWidget
//
//  The iPhone's latest state, kept where the watch face complication can
//  read it. The Watch app writes it whenever a state arrives (in the
//  foreground, or woken in the background by a complication update) and asks
//  the face to redraw; the complication only ever reads.
//

import Foundation
import WidgetKit

enum WatchFaceStore {
    /// The same App Group id as the iPhone's; on the Watch it is a separate
    /// container shared by the Watch app and its complication only.
    static let group = "group.me.adithyan.shalinth.Zenly"
    private static let key = "watchFaceState"

    private static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func save(_ state: WatchState) {
        guard let data = WatchKeys.encode(state) else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func load() -> WatchState {
        WatchKeys.decode(WatchState.self, from: defaults.data(forKey: key)) ?? .empty
    }
}
