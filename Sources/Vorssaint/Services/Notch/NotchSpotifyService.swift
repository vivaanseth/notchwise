// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Songs and playlists for the full-screen player, played in the Spotify app,
/// with no Spotify account setup: Spotify's Web API now needs a Premium
/// account to make an app at all.
///
/// Songs are found in Apple's public iTunes catalogue, which needs no key, and
/// the one chosen opens in Spotify on a search for it.
/// Playlists are the person's own, added once from Spotify's Share › Copy
/// link, named from Spotify's public link preview and kept on this Mac.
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
    }

    @Published private(set) var results: [Track] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var loading = false
    @Published private(set) var adding = false
    @Published private(set) var failure = false

    private static let playlistsKey = "notchSpotifyPlaylists"
    private var searchTask: Task<Void, Never>?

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
            var playlist = Playlist(id: id, name: "Playlist", image: nil)
            if var components = URLComponents(string: "https://open.spotify.com/oembed") {
                components.queryItems = [URLQueryItem(name: "url", value: "https://open.spotify.com/playlist/\(id)")]
                if let url = components.url, let (data, _) = try? await URLSession.shared.data(from: url),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    playlist.name = json["title"] as? String ?? playlist.name
                    playlist.image = (json["thumbnail_url"] as? String).flatMap(URL.init)
                }
            }
            await MainActor.run {
                self.adding = false
                self.playlists.append(playlist)
                self.save()
            }
        }
    }

    func remove(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        save()
    }

    func play(_ playlist: Playlist, shuffled: Bool = false) {
        run("""
        tell application id "com.spotify.client"
            set shuffling to \(shuffled)
            play track "\(playlist.uri)"
        end tell
        """)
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

    // MARK: The Spotify app

    private func playURI(_ uri: String) {
        run("tell application id \"com.spotify.client\" to play track \"\(uri)\"")
    }

    private func run(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
        }
    }
}
