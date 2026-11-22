// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CryptoKit
import Foundation
import Network
import Security

/// Spotify's catalogue and the person's playlists for the full-screen player:
/// searched and listed through Spotify's Web API after a one-time sign-in in
/// the browser, and played in the Spotify app the Mac already has.
///
/// The sign-in is Spotify's own, with PKCE and no secret: the person makes an
/// app on Spotify's developer site once and gives Notchwise its Client ID.
/// The refresh token stays in the Keychain; nothing else is kept.
final class NotchSpotifyService: ObservableObject {
    static let shared = NotchSpotifyService()

    struct Track: Identifiable, Equatable {
        let id: String
        let uri: String
        let name: String
        let artists: String
        let album: String
        let image: URL?
        let duration: TimeInterval
    }

    struct Playlist: Identifiable, Equatable {
        let id: String
        let uri: String
        let name: String
        let image: URL?
        let count: Int
    }

    @Published private(set) var connected = false
    @Published private(set) var connecting = false
    @Published private(set) var results: [Track] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var playlistTracks: [Track] = []
    @Published private(set) var loading = false
    @Published private(set) var failure: String?

    static let port: UInt16 = 43821
    static let redirectURI = "http://127.0.0.1:43821/callback"
    static let dashboardURL = URL(string: "https://developer.spotify.com/dashboard")!
    private static let clientIDKey = "notchSpotifyClientID"
    private static let keychainService = "com.vorssaint.voiceos.spotify"
    private static let scopes = "playlist-read-private playlist-read-collaborative user-library-read"

    private var accessToken: String?
    private var accessExpiry = Date.distantPast
    private var verifier: String?
    private var state: String?
    private var listener: NWListener?
    private var searchTask: Task<Void, Never>?

    var clientID: String {
        get { UserDefaults.standard.string(forKey: Self.clientIDKey) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.clientIDKey) }
    }

    private init() {
        connected = Self.readRefreshToken() != nil && !clientID.isEmpty
    }

    // MARK: Sign-in

    /// Opens Spotify's sign-in in the browser and waits for it on this Mac.
    func connect() {
        guard !clientID.isEmpty else { failure = "clientID"; return }
        failure = nil
        let verifier = Self.randomString(64)
        let state = Self.randomString(16)
        self.verifier = verifier
        self.state = state
        guard startListener() else { failure = "port"; return }
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: Self.challenge(for: verifier)),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: state),
        ]
        guard let url = components.url else { return }
        connecting = true
        NSWorkspace.shared.open(url)
    }

    func disconnect() {
        Self.deleteRefreshToken()
        accessToken = nil
        accessExpiry = .distantPast
        connected = false
        results = []
        playlists = []
        playlistTracks = []
    }

    /// Listens on the loopback address for the browser's one redirect.
    private func startListener() -> Bool {
        listener?.cancel()
        guard let port = NWEndpoint.Port(rawValue: Self.port) else { return false }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else { return false }
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, _ in
                let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let done = self?.handle(request: request) ?? false
                let body = done ? "Spotify is connected to Notchwise. You can close this tab."
                    : "Notchwise could not finish connecting to Spotify. Try again from the island."
                let page = "<html><body style=\"font:16px -apple-system;padding:40px\">\(body)</body></html>"
                let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)"
                connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .main)
        self.listener = listener
        // Never left listening: a sign-in not finished in five minutes ends.
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self, weak listener] in
            guard let self, let listener, self.listener === listener else { return }
            listener.cancel()
            self.listener = nil
            self.connecting = false
        }
        return true
    }

    /// Reads the redirect's code and trades it for tokens.
    private func handle(request: String) -> Bool {
        guard let line = request.split(separator: "\r\n").first,
              let path = line.split(separator: " ").dropFirst().first,
              let components = URLComponents(string: "http://127.0.0.1" + path),
              components.path == "/callback" else { return false }
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        listener?.cancel()
        listener = nil
        guard items["state"] == state, let code = items["code"], let verifier else {
            connecting = false
            failure = "denied"
            return false
        }
        Task { await self.exchange(code: code, verifier: verifier) }
        return true
    }

    private func exchange(code: String, verifier: String) async {
        let token = await tokenRequest([
            "grant_type": "authorization_code", "code": code,
            "redirect_uri": Self.redirectURI, "client_id": clientID, "code_verifier": verifier,
        ])
        await MainActor.run {
            self.connecting = false
            self.connected = token != nil
            if token == nil { self.failure = "token" } else { self.loadPlaylists() }
        }
    }

    /// A token for one request, refreshed when it has run out.
    private func token() async -> String? {
        if let accessToken, accessExpiry > Date().addingTimeInterval(30) { return accessToken }
        guard let refresh = Self.readRefreshToken(), !clientID.isEmpty else { return nil }
        return await tokenRequest(["grant_type": "refresh_token", "refresh_token": refresh, "client_id": clientID])
    }

    private func tokenRequest(_ form: [String: String]) async -> String? {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.map { "\($0.key)=\(Self.formEncode($0.value))" }.joined(separator: "&").data(using: .utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String else { return nil }
        let expires = json["expires_in"] as? Double ?? 3600
        if let refresh = json["refresh_token"] as? String { Self.saveRefreshToken(refresh) }
        await MainActor.run {
            self.accessToken = access
            self.accessExpiry = Date().addingTimeInterval(expires)
        }
        return access
    }

    private func get(_ path: String, query: [URLQueryItem] = []) async -> [String: Any]? {
        guard let token = await token() else {
            await MainActor.run { self.connected = false }
            return nil
        }
        var components = URLComponents(string: "https://api.spotify.com/v1" + path)!
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    // MARK: Catalogue

    /// Searches songs as the person types, the last query winning.
    func search(_ query: String) {
        searchTask?.cancel()
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { results = []; return }
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { self.loading = true }
            let json = await self.get("/search", query: [URLQueryItem(name: "q", value: query),
                                                         URLQueryItem(name: "type", value: "track"),
                                                         URLQueryItem(name: "limit", value: "20")])
            let items = ((json?["tracks"] as? [String: Any])?["items"] as? [[String: Any]]) ?? []
            let tracks = items.compactMap(Self.track)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.loading = false
                self.results = tracks
            }
        }
    }

    func loadPlaylists() {
        guard connected else { return }
        Task { [weak self] in
            guard let self else { return }
            let json = await self.get("/me/playlists", query: [URLQueryItem(name: "limit", value: "50")])
            let items = (json?["items"] as? [[String: Any]]) ?? []
            let lists: [Playlist] = items.compactMap { item in
                guard let id = item["id"] as? String, let uri = item["uri"] as? String,
                      let name = item["name"] as? String else { return nil }
                let image = ((item["images"] as? [[String: Any]])?.last?["url"] as? String).flatMap(URL.init)
                let count = (item["tracks"] as? [String: Any])?["total"] as? Int ?? 0
                return Playlist(id: id, uri: uri, name: name, image: image, count: count)
            }
            await MainActor.run { self.playlists = lists }
        }
    }

    func loadTracks(of playlist: Playlist) {
        playlistTracks = []
        Task { [weak self] in
            guard let self else { return }
            await MainActor.run { self.loading = true }
            let json = await self.get("/playlists/\(playlist.id)/tracks", query: [URLQueryItem(name: "limit", value: "100")])
            let items = (json?["items"] as? [[String: Any]]) ?? []
            let tracks = items.compactMap { ($0["track"] as? [String: Any]).flatMap(Self.track) }
            await MainActor.run {
                self.loading = false
                self.playlistTracks = tracks
            }
        }
    }

    private static func track(_ item: [String: Any]) -> Track? {
        guard let id = item["id"] as? String, let uri = item["uri"] as? String, let name = item["name"] as? String else { return nil }
        let artists = ((item["artists"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }.joined(separator: ", ")
        let album = item["album"] as? [String: Any]
        let image = ((album?["images"] as? [[String: Any]])?.last?["url"] as? String).flatMap(URL.init)
        return Track(id: id, uri: uri, name: name, artists: artists, album: album?["name"] as? String ?? "",
                     image: image, duration: (item["duration_ms"] as? Double ?? 0) / 1000)
    }

    // MARK: Playing

    /// Plays in the Spotify app: a song alone, or within a playlist so the
    /// songs after it follow.
    func play(_ track: Track, in playlist: Playlist? = nil) {
        let context = playlist.map { " in context \"\($0.uri)\"" } ?? ""
        run("tell application id \"com.spotify.client\" to play track \"\(track.uri)\"\(context)")
    }

    func play(_ playlist: Playlist, shuffled: Bool = false) {
        run("""
        tell application id "com.spotify.client"
            set shuffling to \(shuffled)
            play track "\(playlist.uri)"
        end tell
        """)
    }

    private func run(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
        }
    }

    // MARK: Helpers

    private static func randomString(_ length: Int) -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters.randomElement(using: &generator)! })
    }

    private static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func keychainQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: keychainService,
         kSecAttrAccount as String: "refresh"]
    }

    private static func readRefreshToken() -> String? {
        var query = keychainQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveRefreshToken(_ token: String) {
        let data = Data(token.utf8)
        let query = keychainQuery()
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    private static func deleteRefreshToken() {
        SecItemDelete(keychainQuery() as CFDictionary)
    }
}
