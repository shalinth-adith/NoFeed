//
//  WrapMusic.swift
//  NoFeed
//
//  The Year End Wrap's soundtrack: one short track per card (Resources/WrapMusic,
//  composed by scripts/wrap-music), cross-faded as the Story moves on, paused
//  while a card is held, faded out when the Wrap closes.
//
//  It is background music, so it behaves like it: the `.ambient` category
//  respects the silent switch and plays under whatever the person is already
//  listening to; if something else is playing when the Wrap opens, it starts
//  muted rather than talking over it. The mute choice is remembered.
//

import AVFoundation
import Observation
import OSLog

@MainActor
@Observable
final class WrapMusic {
    private(set) var muted: Bool

    @ObservationIgnored private var players: [Int: AVAudioPlayer] = [:]
    @ObservationIgnored private var current: Int?
    @ObservationIgnored private let log = Logger(subsystem: "me.adithyan.shalinth.Zenly", category: "WrapMusic")

    private static let mutedKey = "wrap.music.muted"
    private static let level: Float = 0.85
    private static let crossfade: TimeInterval = 0.6

    init() {
        muted = UserDefaults.standard.bool(forKey: Self.mutedKey)
    }

    /// Loads the nine tracks and sets the session up. Cheap: 1.5 MB of AAC.
    func prepare(cards: Int) {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default)
            try session.setActive(true)
        } catch {
            log.error("audio session: \(error.localizedDescription, privacy: .public)")
        }
        if session.isOtherAudioPlaying { muted = true }
        for card in 0..<cards where players[card] == nil {
            guard let url = Bundle.main.url(forResource: "wrap-\(card + 1)", withExtension: "m4a"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                log.error("missing track for card \(card + 1, privacy: .public)")
                continue
            }
            player.volume = 0
            player.prepareToPlay()
            players[card] = player
        }
    }

    /// Card `card` started from its beginning: fade the last track out and this
    /// one in from the top.
    func play(card: Int) {
        if let current, current != card { fadeOut(current) }
        current = card
        guard let player = players[card] else { return }
        player.currentTime = 0
        player.volume = 0
        player.play()
        player.setVolume(muted ? 0 : Self.level, fadeDuration: 0.25)
    }

    /// The card was held (or VoiceOver stopped the clock), or let go.
    func setRunning(_ running: Bool) {
        guard let current, let player = players[current] else { return }
        if running {
            player.play()
            player.setVolume(muted ? 0 : Self.level, fadeDuration: 0.2)
        } else {
            player.pause()
        }
    }

    func toggleMute() {
        muted.toggle()
        UserDefaults.standard.set(muted, forKey: Self.mutedKey)
        if let current, let player = players[current] {
            player.setVolume(muted ? 0 : Self.level, fadeDuration: 0.3)
        }
    }

    /// The Wrap is closing.
    func stop() {
        if let current { fadeOut(current) }
        current = nil
    }

    private func fadeOut(_ card: Int) {
        guard let player = players[card], player.isPlaying else { return }
        player.setVolume(0, fadeDuration: Self.crossfade)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.crossfade + 0.05))
            // Unless this same track was started again in the meantime.
            guard let self, self.current != card else { return }
            player.stop()
        }
    }
}
