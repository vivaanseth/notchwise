// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreServices
import Foundation

/// Songs and playlists for the full-screen player, played in the Spotify app,
/// with no Spotify account setup: Spotify's Web API now needs a Premium
/// account to make an app at all.
///
/// Songs are found in Apple's public iTunes catalogue, which needs no key, and
/// the one chosen opens in Spotify on a search for it.
/// Playlists are the person's own, added once from Spotify's Share › Copy
/// link and kept on this Mac. Spotify's public link preview names them, and
/// it names only public ones: a private playlist keeps no name until the
/// person gives it one. They play in the Spotify app through Apple Events,
/// as other players' remotes do, which macOS lets through once the person
/// allows it under Automation.
final class NotchSpotifyService: ObservableObject {
    static let shared = NotchSpotifyService()

    struct Track: Identifiable, Equatable {
        let id: String
        let name: String
        let artists: String
        let album: String
        let image: URL?
        let link: URL?
    }

    struct Playlist: Identifiable, Equatable, Codable {
        let id: String
        var name: String
        var image: URL?
        var uri: String { "spotify:playlist:\(id)" }
        /// Spotify's preview gave no name, as for a private playlist, and none
        /// was given here. Earlier versions kept "Playlist" for it.
        var unnamed: Bool { name.isEmpty || name == "Playlist" }
    }

    /// A song in a playlist, as Spotify's public embed lists it.
    struct PlaylistTrack: Identifiable, Equatable {
        /// Its spotify:track: URI.
        let id: String
        let title: String
        let artists: String
        let duration: TimeInterval
        let explicit: Bool
        let playable: Bool
    }

    /// What a playlist's page shows: its songs once read, or that Spotify
    /// would not share them, as for a private playlist.
    enum PlaylistPage: Equatable {
        case loading
        case loaded([PlaylistTrack])
        case unavailable
    }

    @Published private(set) var results: [Track] = []
    @Published private(set) var pages: [String: PlaylistPage] = [:]
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var loading = false
    @Published private(set) var adding = false
    @Published private(set) var failure = false
    /// macOS refused to let Notchwise play in Spotify: the person can allow it
    /// under Privacy & Security › Automation.
    @Published private(set) var controlDenied = false

    private static let playlistsKey = "notchSpotifyPlaylists"
    private static let spotifyID = "com.spotify.client"
    private var searchTask: Task<Void, Never>?
    /// Apple Events to Spotify, one at a time.
    private let control = DispatchQueue(label: "notch.spotify.control", qos: .userInitiated)

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.playlistsKey),
           let stored = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = stored
        }
    }

    // MARK: Songs

    /// Searches songs as the person types, the last query winning.
    func search(_ query: String) {
        searchTask?.cancel()
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { results = []; loading = false; return }
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled,
                  var components = URLComponents(string: "https://itunes.apple.com/search") else { return }
            components.queryItems = [URLQueryItem(name: "term", value: query), URLQueryItem(name: "media", value: "music"),
                                     URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: "25")]
            guard let url = components.url else { return }
            await MainActor.run { self.loading = true }
            let items = (try? await URLSession.shared.data(from: url)).flatMap { data, _ in
                (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["results"] as? [[String: Any]]
            } ?? []
            let tracks: [Track] = items.compactMap { item in
                guard let id = (item["trackId"] as? NSNumber)?.stringValue, let name = item["trackName"] as? String else { return nil }
                let art = (item["artworkUrl100"] as? String).flatMap(URL.init)
                return Track(id: id, name: name, artists: item["artistName"] as? String ?? "",
                             album: item["collectionName"] as? String ?? "", image: art,
                             link: (item["trackViewUrl"] as? String).flatMap(URL.init))
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.loading = false
                self.results = tracks
            }
        }
    }

    /// Opens the song in Spotify: with no Spotify API to match it (song.link
    /// closed its free one), Spotify opens on a search for its title and
    /// artist, where it leads the results, and the full-screen player steps
    /// aside so the search shows.
    func play(_ track: Track) {
        NotchLockScreenService.shared.endPreview()
        openSearch("\(track.name) \(track.artists)")
    }

    private func openSearch(_ text: String) {
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? text
        if let url = URL(string: "spotify:search:\(encoded)") { NSWorkspace.shared.open(url) }
    }

    // MARK: Playlists

    /// Adds a playlist from a Spotify link or URI, named from Spotify's public
    /// link preview.
    func addPlaylist(_ text: String) {
        guard let id = Self.playlistID(in: text) else { failure = true; return }
        failure = false
        guard !playlists.contains(where: { $0.id == id }) else { return }
        adding = true
        Task { [weak self] in
            guard let self else { return }
            let preview = await Self.preview(id)
            let playlist = Playlist(id: id, name: preview?.name ?? "", image: preview?.image)
            await MainActor.run {
                self.adding = false
                self.playlists.append(playlist)
                self.save()
            }
        }
    }

    /// Asks Spotify's preview again for playlists that have no name, as one
    /// added offline or made public since.
    func refreshNames() {
        let unnamed = playlists.filter(\.unnamed).map(\.id)
        guard !unnamed.isEmpty else { return }
        Task { [weak self] in
            for id in unnamed {
                guard let preview = await Self.preview(id) else { continue }
                await MainActor.run {
                    guard let self, let index = self.playlists.firstIndex(where: { $0.id == id }),
                          self.playlists[index].unnamed else { return }
                    self.playlists[index].name = preview.name
                    self.playlists[index].image = preview.image ?? self.playlists[index].image
                    self.save()
                }
            }
        }
    }

    /// Reads the playlist's songs, name and cover from Spotify's public embed,
    /// the player other sites show; a private playlist has none there.
    func load(_ playlist: Playlist) {
        if case .loaded = pages[playlist.id] { return }
        pages[playlist.id] = .loading
        let id = playlist.id
        Task { [weak self] in
            let embed = await Self.embed(id)
            await MainActor.run {
                guard let self else { return }
                guard let embed else { self.pages[id] = .unavailable; return }
                self.pages[id] = .loaded(embed.tracks)
                if let index = self.playlists.firstIndex(where: { $0.id == id }) {
                    if self.playlists[index].unnamed, !embed.name.isEmpty { self.playlists[index].name = embed.name }
                    if self.playlists[index].image == nil { self.playlists[index].image = embed.image }
                    self.save()
                }
            }
        }
    }

    private static func embed(_ id: String) async -> (name: String, image: URL?, tracks: [PlaylistTrack])? {
        guard let url = URL(string: "https://open.spotify.com/embed/playlist/\(id)") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) "
                         + "Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8),
              let start = html.range(of: "<script id=\"__NEXT_DATA__\" type=\"application/json\">"),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex),
              let json = try? JSONSerialization.jsonObject(with: Data(html[start.upperBound..<end.lowerBound].utf8)) as? [String: Any],
              let props = json["props"] as? [String: Any], let pageProps = props["pageProps"] as? [String: Any],
              let state = pageProps["state"] as? [String: Any], let stateData = state["data"] as? [String: Any],
              let entity = stateData["entity"] as? [String: Any],
              let list = entity["trackList"] as? [[String: Any]] else { return nil }
        let tracks: [PlaylistTrack] = list.compactMap { item in
            guard let uri = item["uri"] as? String, uri.hasPrefix("spotify:track:"),
                  let title = item["title"] as? String else { return nil }
            return PlaylistTrack(id: uri, title: title,
                                 artists: (item["subtitle"] as? String ?? "").replacingOccurrences(of: "\u{00A0}", with: " "),
                                 duration: (item["duration"] as? Double ?? 0) / 1000,
                                 explicit: item["isExplicit"] as? Bool ?? false,
                                 playable: item["isPlayable"] as? Bool ?? true)
        }
        let cover = ((entity["coverArt"] as? [String: Any])?["sources"] as? [[String: Any]])?.first?["url"] as? String
        return (entity["name"] as? String ?? "", cover.flatMap(URL.init), tracks)
    }

    func rename(_ playlist: Playlist, to name: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        playlists[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    /// Spotify's public link preview: a public playlist's name and cover.
    private static func preview(_ id: String) async -> (name: String, image: URL?)? {
        guard var components = URLComponents(string: "https://open.spotify.com/oembed") else { return nil }
        components.queryItems = [URLQueryItem(name: "url", value: "https://open.spotify.com/playlist/\(id)")]
        guard let url = components.url, let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = json["title"] as? String, !name.isEmpty else { return nil }
        return (name, (json["thumbnail_url"] as? String).flatMap(URL.init))
    }

    func remove(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        save()
    }

    /// Plays the playlist in Spotify, starting Spotify on it first if it is
    /// closed. macOS asks once whether Notchwise may control Spotify: the
    /// full-screen player steps aside so the question is seen. Refused, or
    /// should the event fail, the playlist still opens in Spotify, to start
    /// there.
    func play(_ playlist: Playlist, shuffled: Bool = false) {
        send("""
        tell application id "com.spotify.client"
            set shuffling to \(shuffled)
            play track "\(playlist.uri)"
        end tell
        """, opening: playlist.uri)
    }

    /// Plays one song of the playlist, the playlist going on after it.
    func play(_ track: PlaylistTrack, in playlist: Playlist) {
        send("""
        tell application id "com.spotify.client"
            play track "\(track.id)" in context "\(playlist.uri)"
        end tell
        """, opening: playlist.uri)
    }

    /// Opens the playlist in the Spotify app, as it is there.
    func openInSpotify(_ playlist: Playlist) {
        NotchLockScreenService.shared.endPreview()
        Self.open(playlist.uri)
    }

    private func send(_ script: String, opening uri: String) {
        control.async { [weak self] in
            guard let self else { return }
            if !Self.spotifyRunning {
                DispatchQueue.main.async { Self.open(uri) }
                for _ in 0..<40 where !Self.spotifyRunning { Thread.sleep(forTimeInterval: 0.25) }
                // Running is not ready: the app takes a moment to take events.
                Thread.sleep(forTimeInterval: 1.5)
            }
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.spotifyID).first else { return }
            let address = NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
            var status = AEDeterminePermissionToAutomateTarget(address.aeDesc, typeWildCard, typeWildCard, false)
            if status == OSStatus(errAEEventWouldRequireUserConsent) {
                DispatchQueue.main.sync { NotchLockScreenService.shared.endPreview() }
                status = AEDeterminePermissionToAutomateTarget(address.aeDesc, typeWildCard, typeWildCard, true)
            }
            var error: NSDictionary?
            if status == noErr { NSAppleScript(source: script)?.executeAndReturnError(&error) }
            let played = status == noErr && error == nil
            DispatchQueue.main.async {
                self.controlDenied = status == OSStatus(errAEEventNotPermitted)
                guard !played else { return }
                Self.open(uri)
                NotchLockScreenService.shared.endPreview()
            }
        }
    }

    private static var spotifyRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).isEmpty
    }

    private static func open(_ uri: String) {
        if let url = URL(string: uri) { NSWorkspace.shared.open(url) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(playlists) { UserDefaults.standard.set(data, forKey: Self.playlistsKey) }
    }

    /// The playlist's id in an open.spotify.com link or a spotify: URI.
    static func playlistID(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("spotify:playlist:") {
            let id = String(trimmed.dropFirst("spotify:playlist:".count))
            return id.isEmpty ? nil : id
        }
        guard let url = URL(string: trimmed), url.host?.hasSuffix("spotify.com") == true else { return nil }
        let parts = url.pathComponents
        guard let index = parts.firstIndex(of: "playlist"), index + 1 < parts.count else { return nil }
        return parts[index + 1]
    }

}
