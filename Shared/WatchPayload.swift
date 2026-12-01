//
//  WatchPayload.swift
//  NoFeed (shared: app + NoFeedWatch)
//
//  What the iPhone and the Watch say to each other over WatchConnectivity.
//  The only code both compile, so the two sides cannot drift apart.
//
//  The iPhone does all the work: Screen Time, the shields and the session
//  itself only exist there. The Watch shows the iPhone's state and asks it to
//  start or end a session; it never blocks anything on its own.
//

import Foundation

/// A profile the Watch can start.
struct WatchProfile: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let name: String
    let accentHex: String
    let minutes: Int
}

/// The iPhone's session, as the Watch draws it.
struct WatchState: Codable, Equatable {
    enum Phase: String, Codable {
        case idle
        case focus
        case held
        case breakTime
    }

    var phase: Phase
    var profileName: String?
    var accentHex: String?
    /// When the running phase ends. Nil while held.
    var endsAt: Date?
    /// Time left, for a held session (which has no end time).
    var remainingSeconds: Int?
    /// Strict or locked: the Watch's hold to end is a full minute, as on the
    /// iPhone.
    var isStrict: Bool
    var profiles: [WatchProfile]
    var activeProfileID: UUID?
    /// False until Screen Time access is granted on the iPhone.
    var canBlock: Bool
    /// The running phase's whole length, so the Watch can draw how far along
    /// it is. Optional, like everything added after the first release: a
    /// Watch with an older cached state still decodes it (missing reads nil).
    var totalSeconds: Int? = nil
    /// Today's Moon Garden plant: finished focus sessions so far today, and
    /// its tone. `todayDay` says which day they belong to, so a face that has
    /// not heard from the iPhone since yesterday shows a seed, not last
    /// night's flower.
    var todaySessions: Int? = nil
    var todayHex: String? = nil
    var todayDay: Date? = nil

    static let empty = WatchState(phase: .idle, isStrict: false, profiles: [], canBlock: false)

    /// When the running phase started, from its end and length.
    var startedAt: Date? {
        guard let endsAt, let totalSeconds, totalSeconds > 0 else { return nil }
        return endsAt.addingTimeInterval(-TimeInterval(totalSeconds))
    }

    /// Finished sessions on the day containing `now`: zero once that day has
    /// passed.
    func sessionsToday(now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let todayDay, calendar.isDate(todayDay, inSameDayAs: now) else { return 0 }
        return todaySessions ?? 0
    }

    /// How long the end-early hold lasts.
    var holdSeconds: Double { isStrict ? 60 : 3 }
}

/// What the Watch asks of the iPhone.
enum WatchCommand: Codable, Equatable {
    case start(profileID: UUID?)
    case endEarly
}

/// The dictionary keys WatchConnectivity carries them under.
enum WatchKeys {
    static let state = "state"
    static let command = "command"

    static func encode<T: Encodable>(_ value: T) -> Data? { try? JSONEncoder().encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, from data: Any?) -> T? {
        guard let data = data as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
