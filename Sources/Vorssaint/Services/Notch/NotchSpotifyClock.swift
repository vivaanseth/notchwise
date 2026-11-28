// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreServices
import Foundation

/// Spotify's own reading of where the song is, asked over Apple Events
/// while lyrics show, which the system's Now Playing estimate is corrected
/// by. Spotify tells the system where it is only now and then; the lyrics
/// follow the song as Spotify plays it. Only with the permission to control
/// Spotify already given: it never asks for it here.
final class NotchSpotifyClock {
    static let shared = NotchSpotifyClock()
    static let bundleIdentifier = "com.spotify.client"
    /// How often it asks while lyrics show.
    static let interval: TimeInterval = 3

    /// Seconds to add to the Now Playing position of `track`.
    private var correction: (track: NotchMusicIdentity, seconds: Double)?
    private var users = 0
    private var timer: Timer?
    private var asking = false
    private let queue = DispatchQueue(label: "notch.spotifyClock", qos: .userInitiated)
    private lazy var script = NSAppleScript(source: """
    tell application id "com.spotify.client" to player position
    """)

    /// Where the song is at `date`: the Now Playing estimate, corrected by
    /// Spotify's own reading when it is Spotify's song.
    func position(of playback: NotchPlayback, at date: Date) -> Double {
        playback.position(at: date) + seconds(for: playback)
    }

    /// The correction for `playback`, none for another song or player.
    func seconds(for playback: NotchPlayback) -> Double {
        guard let correction, playback.isPlaying, correction.track == NotchMusicIdentity(playback) else { return 0 }
        return correction.seconds
    }

    /// Each view showing lyrics says so while it does; it asks only then.
    func setNeeded(_ needed: Bool) {
        users = max(0, users + (needed ? 1 : -1))
        if users > 0, timer == nil {
            let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in self?.ask() }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            ask()
        } else if users == 0 {
            timer?.invalidate()
            timer = nil
        }
    }

    private func ask() {
        guard !asking, let playback = NotchMusicService.shared.playback, playback.isPlaying, playback.hasPosition,
              playback.track.appBundleIdentifier == Self.bundleIdentifier,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).first
        else { return }
        asking = true
        let track = NotchMusicIdentity(playback)
        queue.async { [weak self] in
            guard let self else { return }
            let reading = self.read(app)
            DispatchQueue.main.async {
                self.asking = false
                guard let reading, let current = NotchMusicService.shared.playback,
                      NotchMusicIdentity(current) == track, current.isPlaying else { return }
                self.settle(track: track, difference: reading.position - current.position(at: reading.at))
            }
        }
    }

    /// Spotify's position and when it held, halfway through the question.
    private func read(_ app: NSRunningApplication) -> (position: Double, at: Date)? {
        let address = NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
        guard AEDeterminePermissionToAutomateTarget(address.aeDesc, typeWildCard, typeWildCard, false) == noErr,
              let script else { return nil }
        let sent = Date()
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        let answered = Date()
        guard error == nil, answered.timeIntervalSince(sent) < 0.5 else { return nil }
        let position = result.doubleValue
        guard position.isFinite, position >= 0 else { return nil }
        return (position, sent.addingTimeInterval(answered.timeIntervalSince(sent) / 2))
    }

    /// A first reading or a jump, as after a seek, is taken as it is; small
    /// differences after it are eased in, so one late answer does not jolt
    /// the lyrics.
    private func settle(track: NotchMusicIdentity, difference: Double) {
        guard difference.isFinite, abs(difference) < 8 else { return }
        guard let previous = correction, previous.track == track, abs(difference - previous.seconds) < 0.4 else {
            correction = (track, difference)
            return
        }
        correction = (track, previous.seconds + (difference - previous.seconds) * 0.5)
    }
}
