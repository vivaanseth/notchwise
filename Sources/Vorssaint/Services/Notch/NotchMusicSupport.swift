// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// A colour taken from the cover art, deepened so it reads as a halo over the
/// notch's black base. Artwork with no real colour of its own returns nothing,
/// which keeps a grey smudge from appearing behind neutral covers.
struct NotchArtworkTint: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    static func from(red: Double, green: Double, blue: Double) -> NotchArtworkTint? {
        let channels = [red, green, blue]
        guard channels.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
              let highest = channels.max(), let lowest = channels.min(),
              highest > 0.05 else { return nil }
        let range = highest - lowest
        guard range / highest >= 0.12 else { return nil }
        // Stretch the channels onto a fixed range so every cover glows with the
        // same strength instead of following its own exposure.
        let stretched = channels.map { min(1, max(0, ($0 - lowest) / range * 0.86 + 0.06)) }
        return NotchArtworkTint(red: stretched[0], green: stretched[1], blue: stretched[2])
    }
}

struct NotchPlayback: Equatable {
    /// How long a song stays shown after a reading finds nothing playing,
    /// which a player moving on to its next song can report for a moment.
    static let gapGracePeriod: TimeInterval = 1.5

    let track: RadialNowPlayingSnapshot
    let isPlaying: Bool
    let elapsed: TimeInterval
    let duration: TimeInterval
    let rate: Double
    let sampledAt: Date
    let canSeek: Bool
    var hasPosition: Bool = true
    var itemIdentifier: String? = nil
    var commandContext: NotchPlaybackContext? = nil
    var canSendCommandsDirectly = false
    /// Nil when the player's commands could not be read.
    var canSkipNext: Bool? = nil
    var canSkipPrevious: Bool? = nil

    /// The same recording from the same player. Readings without a name
    /// share no recording, so only their player tells them apart.
    static func sameRecording(_ first: NotchPlayback?, _ second: NotchPlayback?) -> Bool {
        first?.commandContext == second?.commandContext && first?.track.appPID == second?.track.appPID
    }

    func position(at date: Date) -> TimeInterval {
        min(duration, max(0, elapsed + (isPlaying ? max(0, date.timeIntervalSince(sampledAt)) * rate : 0)))
    }

    func seekPosition(_ proposed: Double, allowed: Bool? = nil) -> Double? {
        guard allowed ?? canSeek, duration > 0, proposed.isFinite else { return nil }
        return min(duration, max(0, proposed))
    }

    static func decode(_ data: Data, now: Date = Date(), previousArtwork: Data? = nil,
                       commandContext: NotchPlaybackContext? = nil,
                       canSendCommandsDirectly: Bool = false) -> NotchPlayback? {
        guard let reply = RadialNowPlayingSupport.adapterReply(from: data) else { return nil }
        var info = reply.info
        if info["artworkUnchanged"] as? Bool == true {
            info[RadialNowPlayingSupport.artworkDataKey] = previousArtwork
        }
        guard let track = RadialNowPlayingSupport.snapshot(
                info: info, isPlaying: true,
                appBundleIdentifier: reply.displayID, appPID: reply.pid) else { return nil }
        func seconds(_ key: String) -> Double {
            guard let value = (reply.info[key] as? NSNumber)?.doubleValue,
                  value.isFinite, value >= 0 else { return 0 }
            return min(value, 7 * 24 * 60 * 60)
        }
        // Where the helper read the song; a reply arriving later, as one
        // carrying a cover does, still counts from then.
        var sampledAt = now
        if let read = (reply.info["positionSampledAt"] as? NSNumber)?.doubleValue, read.isFinite {
            let date = Date(timeIntervalSince1970: read)
            if date <= now.addingTimeInterval(0.05), now.timeIntervalSince(date) < 10 { sampledAt = min(date, now) }
        }
        let rawRate = (reply.info[RadialNowPlayingSupport.playbackRateKey] as? NSNumber)?.doubleValue
        let rate: Double
        if let rawRate, rawRate.isFinite { rate = min(16, max(0, rawRate)) }
        else { rate = 1 }
        return NotchPlayback(track: track,
                             isPlaying: RadialNowPlayingSupport.playbackIsActive(
                                remoteIsPlaying: reply.isPlaying, info: reply.info),
                             elapsed: seconds("kMRMediaRemoteNowPlayingInfoElapsedTime"),
                             duration: seconds("kMRMediaRemoteNowPlayingInfoDuration"),
                             rate: rate, sampledAt: sampledAt,
                             canSeek: reply.info["canSeek"] as? Bool == true,
                             hasPosition: (reply.info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)
                                .map { $0.doubleValue.isFinite && $0.doubleValue >= 0 } == true,
                             itemIdentifier: reply.info["itemIdentifier"] as? String,
                             commandContext: commandContext?.pid == track.appPID ? commandContext : nil,
                             canSendCommandsDirectly: canSendCommandsDirectly,
                             canSkipNext: reply.info["canSkipNext"] as? Bool,
                             canSkipPrevious: reply.info["canSkipPrevious"] as? Bool)
    }
}

extension NotchPlayback {
    /// The same player, state and controls without the song: the island
    /// says something plays there, named by its app, and shows no title,
    /// cover or timeline that would belong to another recording.
    func withoutSong(appName: String?) -> NotchPlayback {
        NotchPlayback(track: RadialNowPlayingSnapshot(title: nil, artist: appName, album: nil, artworkData: nil,
                                                      appBundleIdentifier: track.appBundleIdentifier,
                                                      appPID: track.appPID),
                      isPlaying: isPlaying, elapsed: 0, duration: 0, rate: rate, sampledAt: sampledAt,
                      canSeek: false, hasPosition: false, itemIdentifier: nil, commandContext: commandContext,
                      canSendCommandsDirectly: canSendCommandsDirectly, canSkipNext: canSkipNext,
                      canSkipPrevious: canSkipPrevious)
    }
}

/// A page can leave a song's name behind for whatever it plays next.
/// Instagram keeps a note's song while the reels beneath it play, so the
/// island named a song no longer playing. A reel starts over every few
/// seconds, which a song never does partway through: two such restarts
/// under one name within a minute mark the name as left over, and it stays
/// so until the name changes.
struct NotchLeftoverTitle {
    static let window: TimeInterval = 60
    static let restartsToTell = 2
    private var song: String?
    private var last: NotchPlayback?
    /// The furthest the recording got since it last started.
    private var reached: TimeInterval = 0
    private var restarts: [Date] = []
    private(set) var isLeftover = false

    /// Reads the player's next report; true while its song is left over.
    mutating func observe(_ playback: NotchPlayback?) -> Bool {
        guard let playback, let title = playback.track.title, !title.isEmpty else {
            self = NotchLeftoverTitle()
            return false
        }
        let player = playback.track.appBundleIdentifier ?? playback.track.appPID.map(String.init) ?? ""
        let name = [title, playback.track.artist ?? "", player].joined(separator: "\u{1F}")
        guard name == song else {
            self = NotchLeftoverTitle()
            song = name
            last = playback
            reached = playback.hasPosition ? playback.elapsed : 0
            return false
        }
        // Where the last report puts the recording now: moving on while it
        // played, held where it paused. A reel changing pauses one video and
        // plays the next, so the step back comes after a pause as often as not.
        if let last, last.hasPosition {
            let moved = last.isPlaying ? max(0, playback.sampledAt.timeIntervalSince(last.sampledAt)) * last.rate : 0
            reached = max(reached, last.elapsed + moved)
        }
        if playback.isPlaying, playback.hasPosition, playback.elapsed < 1.5 {
            let end = max(playback.duration, last?.duration ?? 0)
            if Self.restarted(reached: reached, at: playback.elapsed, end: end) {
                restarts.append(playback.sampledAt)
            }
            reached = playback.elapsed
        } else if playback.hasPosition {
            reached = max(reached, playback.elapsed)
        }
        last = playback
        restarts.removeAll { playback.sampledAt.timeIntervalSince($0) > Self.window }
        if restarts.count >= Self.restartsToTell { isLeftover = true }
        return isLeftover
    }

    /// Back at the start from well inside the recording. A loop at its end
    /// or a short step back is not a restart.
    static func restarted(reached: TimeInterval, at position: TimeInterval, end: TimeInterval) -> Bool {
        position < 1.5 && reached - position > 2 && (end <= 0 || reached < end - 1.5)
    }
}

/// A developer trace of what the island hears from the player, written only
/// while `defaults write com.vorssaint.voiceos notchMusicTrace -bool true`
/// is set, to ~/Library/Logs/Vorssaint + VoiceOS/now-playing.log. It holds
/// the song's name and position, never audio, and starts over past 1 MB.
enum NotchMusicTrace {
    static let preferenceKey = "notchMusicTrace"
    private static let posix = Locale(identifier: "en_US_POSIX")

    static func record(_ playback: NotchPlayback?, leftover: Bool, defaults: UserDefaults = .standard) {
        guard defaults.bool(forKey: preferenceKey) else { return }
        let fields: [String]
        if let playback {
            fields = [playback.track.title ?? "-", playback.track.artist ?? "-",
                      playback.isPlaying ? "playing" : "paused",
                      String(format: "%.2f", locale: posix, playback.elapsed),
                      String(format: "%.2f", locale: posix, playback.rate),
                      String(format: "%.2f", locale: posix, playback.duration),
                      playback.hasPosition ? "position" : "no-position",
                      leftover ? "LEFTOVER" : "named"]
        } else {
            fields = ["nothing"]
        }
        let line = String(format: "%.2f", locale: posix, Date().timeIntervalSince1970) + "\t"
            + fields.joined(separator: "\t") + "\n"
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Vorssaint + VoiceOS", isDirectory: true)
        let file = folder.appendingPathComponent("now-playing.log")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int, size > 1_000_000 {
            try? FileManager.default.removeItem(at: file)
        }
        guard let handle = FileHandle(forWritingAtPath: file.path) else {
            try? Data(line.utf8).write(to: file)
            return
        }
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        try? handle.close()
    }
}

/// Keeps one decoded cover in memory. Metadata-only updates of the same song
/// retain it; a new song gets a short grace period while its artwork arrives.
/// The deadline never moves with repeated missing-artwork replies.
/// A player can report a new song before replacing the old cover. The same
/// bytes on a new song stay visible, but become its own cover only if no
/// missing-artwork reply follows within that song's grace period.
struct NotchArtworkCache<Artwork> {
    static var transitionDuration: TimeInterval { 1.5 }
    private struct Identity: Equatable {
        let pid: Int32?
        let bundle: String?
        let item: String?
        let title: String?
        let artist: String?
        let album: String?

        init(_ playback: NotchPlayback) {
            pid = playback.track.appPID
            bundle = playback.track.appBundleIdentifier
            item = playback.itemIdentifier
            title = playback.track.title
            artist = playback.track.artist
            album = playback.track.album
        }
    }

    private var identity: Identity?
    private var artworkData: Data?
    /// A cover the player went on sending for a recording it did not
    /// belong to, ignored until the player sends another.
    private var rejectedData: Data?
    private var inheritedUntil: Date?
    private(set) var artwork: Artwork?
    private(set) var expiresAt: Date?

    /// A page that changes what it plays changes its title, artist and cover
    /// one at a time, so its last song's cover can arrive with the next
    /// video's name: a song by an artist followed by a page's own name, with
    /// no artist (Instagram after a note's song), or by no name at all. Such
    /// a cover is not the new reading's, and no cover of its own is coming.
    private static func leftBehind(by first: Identity, for second: Identity) -> Bool {
        func named(_ text: String?) -> Bool { !(text?.trimmingCharacters(in: .whitespaces).isEmpty ?? true) }
        return (named(first.artist) && !named(second.artist)) || !named(second.title)
    }

    mutating func update(_ incoming: Artwork?, for playback: NotchPlayback?, now: Date = Date()) {
        guard let playback else { self = Self(); return }
        let next = Identity(playback)
        if identity?.pid != next.pid || identity?.bundle != next.bundle { self = Self() }
        var incoming = incoming
        if incoming != nil, let bytes = playback.track.artworkData {
            if bytes == rejectedData {
                incoming = nil
            } else if let identity, identity != next, bytes == artworkData, Self.leftBehind(by: identity, for: next) {
                rejectedData = bytes
                incoming = nil
            } else {
                rejectedData = nil
            }
        }
        if identity != next || inheritedUntil.map({ now >= $0 }) == true { inheritedUntil = nil }
        if let incoming {
            if artworkData == nil || playback.track.artworkData != artworkData {
                inheritedUntil = nil
            } else if identity != next {
                inheritedUntil = now.addingTimeInterval(Self.transitionDuration)
            }
            artwork = incoming
            identity = next
            artworkData = playback.track.artworkData
            expiresAt = nil
        } else if identity == next, inheritedUntil == nil, rejectedData == nil {
            expiresAt = nil
        } else if artwork != nil {
            // A song's cover can follow its name a moment later, so the last
            // one stays a moment. A video under a page's name has no song of
            // its own and no cover on the way: it goes at once.
            let waits = !(identity.map { Self.leftBehind(by: $0, for: next) } ?? false)
            guard waits, rejectedData == nil else {
                let rejected = rejectedData
                self = Self()
                rejectedData = rejected
                identity = next
                return
            }
            if expiresAt == nil { expiresAt = inheritedUntil ?? now.addingTimeInterval(Self.transitionDuration) }
            expire(at: now)
        }
    }

    mutating func expire(at now: Date = Date()) {
        guard let expiresAt, now >= expiresAt else { return }
        self = Self()
    }
}

/// Tells a new song from the updates a playing one keeps sending. A player
/// reports its song again for every pause, seek and cover, can fill in the
/// artist a moment after the title, and a reader that starts or changes source
/// first reports what was already on; none of that is a new song. Each player
/// keeps its own song, so another one standing in between tracks changes
/// nothing, and a song counts once it plays: some players report the next one
/// paused for a moment before it starts.
struct NotchTrackChange {
    private struct Song {
        let title: String
        let artist: String?

        /// A reading without the artist still names the same song.
        func matches(_ other: Song) -> Bool {
            title == other.title && (artist == nil || other.artist == nil || artist == other.artist)
        }
    }

    private var songs: [String: Song] = [:]

    /// Whether `playback` is a player moving on to another song. `first` marks
    /// the first reading since the reader started or changed source, which
    /// only sets where each player is.
    mutating func isNewSong(_ playback: NotchPlayback?, first: Bool) -> Bool {
        guard let playback, let player = Self.player(of: playback), let song = Self.song(of: playback) else { return false }
        guard !first else { songs[player] = song; return false }
        guard playback.isPlaying else { return false }
        guard let previous = songs.updateValue(song, forKey: player) else { return false }
        return !previous.matches(song)
    }

    /// Whether `next`, read after `current`, can be a player between songs:
    /// nothing playing, or a song that is not playing and is not the one that
    /// played, such as another player's paused song standing in or the next
    /// song reported before it starts. The same song paused is a pause. So is
    /// another player's song while the player that played still lists a song
    /// in `sources`, since that player was paused and automatic playback moved
    /// to the other.
    static func isBetweenSongs(_ next: NotchPlayback?, after current: NotchPlayback,
                               sources: [NotchPlaybackSource] = []) -> Bool {
        guard let next else { return true }
        guard current.isPlaying, !next.isPlaying else { return false }
        guard let player = Self.player(of: next), player == Self.player(of: current) else {
            return !sources.contains { $0.pid == current.track.appPID && $0.hasTrack }
        }
        guard let song = Self.song(of: next), let played = Self.song(of: current) else { return true }
        return !song.matches(played)
    }

    mutating func reset() { songs = [:] }

    private static func player(of playback: NotchPlayback) -> String? {
        playback.track.appBundleIdentifier ?? playback.track.appPID.map(String.init)
    }

    private static func song(of playback: NotchPlayback) -> Song? {
        cleaned(playback.track.title).map { Song(title: $0, artist: cleaned(playback.track.artist)) }
    }

    private static func cleaned(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
