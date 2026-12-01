//
//  FocusTogether.swift
//  NoFeed
//
//  Focus with a friend. Two ways in, both started from a running session:
//
//    · SharePlay (FaceTime or Messages): the friend's NoFeed starts a session
//      that ends at the same moment, and each side sees whether the other
//      held: still focusing, ended early, or finished.
//    · An invite link, for anyone not on SharePlay: opening it starts a
//      session ending at the same moment. Nothing comes back over a link.
//
//  ## What leaves the phone
//
//  Nothing, unless someone starts or joins. Then, over Apple's SharePlay and
//  only to the people in it: the session's end time, and one of four words
//  (focusing, ended early, finished, left). No name, no profile, no apps, and
//  nothing passes through any server of NoFeed's, because there is none. The
//  invite link carries the end time and the length, and nothing else.
//

import Foundation
import GroupActivities
import Observation
import CoreTransferable

// MARK: - The invite link

/// `https://…/together.html#m=25&end=<epoch>`. The web page turns it into
/// `nofeed://together?m=…&end=…` (a custom scheme is not a tappable link in
/// most apps), and offers the App Store to anyone without NoFeed.
struct TogetherInvite: Equatable {
    let minutes: Int
    let endsAt: Date

    static let page = URL(string: "https://shalinth-adith.github.io/NoFeed/together.html")!
    static let host = "together"

    var webURL: URL {
        var components = URLComponents(url: Self.page, resolvingAgainstBaseURL: false)!
        components.fragment = "m=\(minutes)&end=\(Int(endsAt.timeIntervalSince1970))"
        return components.url!
    }

    /// Reads `nofeed://together?m=25&end=…`.
    init?(url: URL) {
        guard url.scheme?.lowercased() == FocusLaunchRequest.scheme,
              url.host?.lowercased() == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let minutes = items.first(where: { $0.name == "m" })?.value.flatMap(Int.init),
              let end = items.first(where: { $0.name == "end" })?.value.flatMap(Double.init),
              (1...480).contains(minutes) else { return nil }
        self.init(minutes: minutes, endsAt: Date(timeIntervalSince1970: end))
    }

    init(minutes: Int, endsAt: Date) {
        self.minutes = minutes
        self.endsAt = endsAt
    }

    /// How long to focus to end alongside the friend: the time left to the
    /// nearest minute (so the two ends are within half a minute, rather than
    /// the joiner always stopping up to a minute early), or nil when under a
    /// minute is left.
    func minutesLeft(now: Date = Date()) -> Int? {
        let seconds = endsAt.timeIntervalSince(now)
        guard seconds >= 60 else { return nil }
        return min(Int((seconds / 60).rounded()), minutes)
    }
}

// MARK: - SharePlay

struct FocusTogetherActivity: GroupActivity, Transferable {
    static let activityIdentifier = "me.adithyan.shalinth.Zenly.focus-together"

    let minutes: Int
    let endsAt: Date

    var metadata: GroupActivityMetadata {
        var metadata = GroupActivityMetadata()
        metadata.title = String(localized: "Focus together")
        metadata.subtitle = String(localized: "\(minutes) minutes of quiet, ending at the same time")
        metadata.type = .generic
        return metadata
    }

    static var transferRepresentation: some TransferRepresentation {
        GroupActivityTransferRepresentation { activity in activity }
    }
}

/// The one thing each side tells the other.
enum PartnerState: String, Codable, Equatable {
    case focusing
    case endedEarly
    case finished
    case left
}

struct PartnerUpdate: Codable, Equatable {
    let state: PartnerState
}

@Observable
@MainActor
final class FocusTogether {
    static let shared = FocusTogether()

    /// The friend's last word, while a SharePlay session is live.
    private(set) var partner: PartnerState?
    private(set) var isConnected = false

    /// Starts a local session of this many minutes. Set by the app root,
    /// which owns the session controller and the profiles.
    var startLocalSession: ((Int) -> Void)?

    private var session: GroupSession<FocusTogetherActivity>?
    private var messenger: GroupSessionMessenger?
    private var tasks: [Task<Void, Never>] = []
    private var listening: Task<Void, Never>?
    private var lastSent: PartnerState?

    private init() {}

    /// Call once at launch: accepts SharePlay sessions as they arrive.
    func startListening() {
        guard listening == nil else { return }
        listening = Task { [weak self] in
            for await session in FocusTogetherActivity.sessions() {
                self?.configure(session)
            }
        }
    }

    /// The activity for the session running now, for SharePlay sharing.
    func activity(minutes: Int, endsAt: Date) -> FocusTogetherActivity {
        FocusTogetherActivity(minutes: minutes, endsAt: endsAt)
    }

    /// Start SharePlay directly when already in a FaceTime call.
    func activateInCall(minutes: Int, endsAt: Date) async {
        _ = try? await FocusTogetherActivity(minutes: minutes, endsAt: endsAt).activate()
    }

    // MARK: - Local session events

    func localSessionStarted() { send(.focusing) }

    func localSessionEnded(completed: Bool) {
        send(completed ? .finished : .endedEarly)
    }

    /// Leave SharePlay; the friend sees "left".
    func leave() {
        send(.left)
        session?.leave()
        reset()
    }

    // MARK: - Private

    private func configure(_ session: GroupSession<FocusTogetherActivity>) {
        print("[NoFeed] FocusTogether: session arrived, \(session.activity.minutes) min")
        reset()
        self.session = session
        let messenger = GroupSessionMessenger(session: session)
        self.messenger = messenger

        tasks.append(Task { [weak self] in
            for await (update, _) in messenger.messages(of: PartnerUpdate.self) {
                self?.partner = update.state
            }
        })
        tasks.append(Task { [weak self] in
            for await state in session.$state.values {
                guard let self else { return }
                switch state {
                case .joined:
                    self.isConnected = true
                    // Join a session ending at the same moment, if there is
                    // time left and nothing is running here yet.
                    let invite = TogetherInvite(minutes: session.activity.minutes,
                                                endsAt: session.activity.endsAt)
                    if let minutes = invite.minutesLeft() { self.startLocalSession?(minutes) }
                    // Re-announce, so someone joining late learns where we are.
                    if let lastSent = self.lastSent { self.send(lastSent, force: true) }
                case .invalidated:
                    self.reset()
                default:
                    break
                }
            }
        })
        session.join()
    }

    private func send(_ state: PartnerState, force: Bool = false) {
        guard force || state != lastSent else { return }
        lastSent = state
        guard let messenger else { return }
        Task { try? await messenger.send(PartnerUpdate(state: state)) }
    }

    private func reset() {
        tasks.forEach { $0.cancel() }
        tasks = []
        session = nil
        messenger = nil
        partner = nil
        isConnected = false
    }
}
