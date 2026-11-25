// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

/// Reads the Spotify app's own window through Accessibility, as a screen
/// reader does: the playlists and albums in Your Library, private ones
/// included, and the songs of a playlist. Spotify's Web API is closed to apps
/// without a Premium developer account, and its public pages leave private
/// playlists out; the app shows them to the person it is signed in as.
///
/// Spotify draws with Chromium, which describes a window's web content only
/// when started with its accessibility switch, so Notchwise starts Spotify
/// that way. The window can stay behind every other one; hidden, it stops
/// updating, so it is shown for a reading without coming forward.
enum NotchSpotifyAppReader {
    static let bundleIdentifier = "com.spotify.client"
    /// Chromium's switch that has it describe web content from the start.
    static let readableSwitch = "--force-renderer-accessibility"

    struct LibraryItem: Codable, Equatable, Identifiable {
        enum Kind: String, Codable { case playlist, album }
        let id: String
        let kind: Kind
        let name: String
        /// What Spotify writes under it, such as "Playlist • owner".
        let detail: String
        var uri: String { "spotify:\(kind.rawValue):\(id)" }
    }

    struct Song: Codable, Equatable, Identifiable {
        let number: Int
        let title: String
        let artists: String
        let album: String
        let albumID: String?
        let duration: TimeInterval
        let explicit: Bool
        var id: Int { number }
    }

    /// The playlist page Spotify shows: its title and its songs.
    struct Page {
        let title: String
        let songs: [Song]
    }

    static var isRunning: Bool { app != nil }

    private static var app: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first
    }

    private static func root() -> AXUIElement? {
        app.map { AXUIElementCreateApplication($0.processIdentifier) }
    }

    // MARK: Starting and showing Spotify

    /// Opens `url` in Spotify, or Spotify alone, starting it readable when it
    /// is closed. Running, it takes the link as it is.
    static func open(_ url: URL? = nil, activates: Bool) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            if let url { NSWorkspace.shared.open(url) }
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = activates
        configuration.arguments = [readableSwitch]
        if !activates, !isRunning { keepInFront(NSWorkspace.shared.frontmostApplication) }
        if let url {
            NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
        } else {
            NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        }
    }

    /// Spotify brings itself forward as it starts, whatever it was asked;
    /// the app that was in front is put back the first time it does, for
    /// as long as Spotify takes to start.
    private static func keepInFront(_ previous: NSRunningApplication?) {
        guard let previous, previous.bundleIdentifier != bundleIdentifier, let url = previous.bundleURL else { return }
        let center = NSWorkspace.shared.notificationCenter
        var observer: NSObjectProtocol?
        observer = center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == bundleIdentifier, let current = observer else { return }
            center.removeObserver(current)
            observer = nil
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
            if let current = observer { center.removeObserver(current); observer = nil }
        }
    }

    /// Whether Spotify describes its page: started with the switch. Started
    /// without, its window is only its frame and menus.
    static var isReadable: Bool {
        guard let root = root() else { return false }
        var found = false
        var limit = 6000
        walk(root, limit: &limit) { element in
            guard !found else { return false }
            let role = string(element, kAXRoleAttribute)
            if role == "AXWebArea" || role == "AXLink" || role == "AXTable" { found = true }
            return !found
        }
        return found
    }

    /// Waits for a Spotify just started to describe its page.
    static func waitUntilReadable(timeout: TimeInterval) -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if isRunning, isReadable { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// Shows a hidden Spotify behind the app in front, so its page updates;
    /// true when it was hidden.
    static func showIfHidden() -> Bool {
        guard let app, app.isHidden else { return false }
        DispatchQueue.main.sync { _ = app.unhide() }
        Thread.sleep(forTimeInterval: 0.8)
        return true
    }

    static func hide() {
        guard let app else { return }
        DispatchQueue.main.async { _ = app.hide() }
    }

    // MARK: Your Library

    /// The playlists and albums in Your Library, scrolling through it so a
    /// long one is read whole. Nil when the window shows nothing to read.
    static func readLibrary() -> [LibraryItem]? {
        guard let root = root() else { return nil }
        // A Spotify just started fills Your Library in after its page.
        var listed = false
        for _ in 0..<30 {
            listed = libraryTable(in: root) != nil
            if listed { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard listed else { return nil }
        var items: [String: (Int, LibraryItem)] = [:]
        var still = 0
        var order = 0
        let start = Date()
        while still < 3, items.count < 2000, Date().timeIntervalSince(start) < 20 {
            let rows = libraryTable(in: root).map(libraryRows) ?? []
            let before = items.count
            for (item, _) in rows where items[item.id] == nil {
                items[item.id] = (order, item)
                order += 1
            }
            still = items.count == before ? still + 1 : 0
            if let last = rows.last?.1 { AXUIElementPerformAction(last, "AXScrollToVisible" as CFString) }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return items.values.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Your Library's list: the first table in the window, the sidebar
    /// coming before the page, that lists playlists or albums. Home's shelves
    /// list them too, further on.
    private static func libraryTable(in root: AXUIElement) -> AXUIElement? {
        tables(in: root).first { !libraryRows(in: $0).isEmpty }
    }

    private static func libraryRows(in table: AXUIElement) -> [(LibraryItem, AXUIElement)] {
        rows(in: table).compactMap { row in
            var texts: [String] = []
            var links: [String] = []
            collect(row, into: &texts, links: &links)
            // A song row also links an album; Library rows have no length.
            guard !texts.contains(where: isDuration),
                  let link = links.first(where: { $0.hasPrefix("playlist/") || $0.hasPrefix("album/") }) else { return nil }
            let parts = link.split(separator: "/")
            guard parts.count >= 2, let kind = LibraryItem.Kind(rawValue: String(parts[0])) else { return nil }
            let words = texts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "•" }
            guard let name = words.first else { return nil }
            let detail = words.dropFirst().filter { !$0.hasPrefix(name) }.joined(separator: " • ")
            return (LibraryItem(id: String(parts[1]), kind: kind, name: name, detail: detail), row)
        }
    }

    // MARK: A playlist's songs

    /// Opens the playlist or album in Spotify and reads it. Through its row
    /// in Your Library when that shows, as a click there would, so Spotify
    /// stays where it is; else through its link, which Spotify takes without
    /// coming forward.
    static func readPage(of uri: String, named name: String?) -> Page? {
        guard let root = root() else { return nil }
        let before = pageTable(in: root).map { title(of: $0) }
        if name == nil || before != name {
            if !pressLibraryRow(uri, in: root), let url = URL(string: uri) { open(url, activates: false) }
            let start = Date()
            while Date().timeIntervalSince(start) < 8 {
                Thread.sleep(forTimeInterval: 0.4)
                guard let now = pageTable(in: root).map({ title(of: $0) }) else { continue }
                if let name { if now == name { break } } else if now != before { break }
            }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return readPage()
    }

    /// The page Spotify shows, its songs read in order, scrolling as far as
    /// the count in its header says there are.
    static func readPage() -> Page? {
        guard let root = waitForContent() else { return nil }
        let total = songCount(in: root)
        var songs: [Int: Song] = [:]
        var name = ""
        var still = 0
        let start = Date()
        while still < 3, songs.count < 3000, Date().timeIntervalSince(start) < 45 {
            guard let table = pageTable(in: root) else { break }
            name = title(of: table)
            let rows = songRows(in: table)
            let before = songs.count
            for (song, _) in rows where songs[song.number] == nil { songs[song.number] = song }
            if let total, songs.count >= total { break }
            still = songs.count == before ? still + 1 : 0
            if let last = rows.max(by: { $0.0.number < $1.0.number })?.1 {
                AXUIElementPerformAction(last, "AXScrollToVisible" as CFString)
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        guard !songs.isEmpty else { return nil }
        return Page(title: name, songs: songs.values.sorted { $0.number < $1.number })
    }

    /// The page's song list: the first table of numbered songs, which
    /// Spotify names after the playlist. The tables after it, of songs it
    /// recommends, number none.
    private static func pageTable(in root: AXUIElement) -> AXUIElement? {
        tables(in: root).first { !songRows(in: $0).isEmpty }
    }

    private static func title(of table: AXUIElement) -> String {
        string(table, kAXDescriptionAttribute) ?? string(table, kAXTitleAttribute) ?? ""
    }

    /// Presses the row in Your Library that opens `uri`. Its hidden hint is
    /// named exactly "onClickHint" and the URI; the row's button beside it
    /// is what a click lands on.
    private static func pressLibraryRow(_ uri: String, in root: AXUIElement) -> Bool {
        guard let table = libraryTable(in: root) else { return false }
        let hint = "onClickHint" + uri
        var button: AXUIElement?
        walk(table) { element in
            guard button == nil else { return false }
            let inside = children(element)
            if inside.contains(where: { string($0, "AXDOMIdentifier") == hint }) {
                button = inside.first { string($0, kAXRoleAttribute) == "AXButton" }
                return false
            }
            return true
        }
        guard let button else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    private static func songRows(in table: AXUIElement) -> [(Song, AXUIElement)] {
        rows(in: table).compactMap { row in
            var number: Int?
            var title: String?
            var artists: [String] = []
            var album = ""
            var albumID: String?
            var duration: TimeInterval?
            // The song playing shows bars where its number was; the row's
            // place in the table, after the header's, says it as well.
            let place = integer(row, "AXARIARowIndex").map { $0 - 1 }
            // Each cell is one column: the number, the title with its
            // artists, the album, sometimes the date added, the length.
            for cell in children(row) {
                var texts: [String] = []
                var links: [String] = []
                collect(cell, into: &texts, links: &links)
                let words = texts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "," }
                if let link = links.first(where: { $0.hasPrefix("album/") }) {
                    album = linked(cell, "album/").first ?? words.first ?? ""
                    albumID = link.split(separator: "/").dropFirst().first.map(String.init)
                } else if links.contains(where: { $0.hasPrefix("artist/") }) {
                    // Badges such as "Music video" sit beside the artists;
                    // the artists are the ones linked.
                    title = words.first
                    artists = linked(cell, "artist/")
                } else if title == nil, (number ?? place) != nil, !words.isEmpty, !words.contains(where: isDuration),
                          Int(words[0]) == nil {
                    title = words.first
                    artists = Array(words.dropFirst())
                } else if number == nil, let first = words.first, let value = Int(first) {
                    number = value
                } else if let text = words.first(where: isDuration) {
                    duration = seconds(text)
                }
            }
            guard let number = number ?? place, number > 0, let title, let duration else { return nil }
            let label = string(row, kAXTitleAttribute) ?? string(row, kAXDescriptionAttribute) ?? ""
            return (Song(number: number, title: title, artists: artists.joined(separator: ", "), album: album,
                         albumID: albumID, duration: duration, explicit: label.contains("Explicit")), row)
        }
    }

    /// "123 songs" in the playlist's header.
    private static func songCount(in root: AXUIElement) -> Int? {
        var found: Int?
        walk(root) { element in
            for key in [kAXValueAttribute, kAXTitleAttribute] {
                guard let text = string(element, key),
                      let range = text.range(of: #"\b(\d[\d,.]*) songs?\b"#, options: .regularExpression) else { continue }
                let digits = text[range].filter(\.isNumber)
                found = Int(digits)
                return false
            }
            return found == nil
        }
        return found
    }

    // MARK: Walking the window

    /// The window's description, waiting a moment for Spotify to build it.
    private static func waitForContent() -> AXUIElement? {
        guard let root = root() else { return nil }
        for _ in 0..<12 {
            if !rows(in: root).isEmpty { return root }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return nil
    }

    private static func tables(in root: AXUIElement) -> [AXUIElement] {
        var tables: [AXUIElement] = []
        walk(root) { element in
            guard string(element, kAXRoleAttribute) == "AXTable" else { return true }
            tables.append(element)
            return false
        }
        return tables
    }

    private static func rows(in root: AXUIElement) -> [AXUIElement] {
        var rows: [AXUIElement] = []
        walk(root) { element in
            if string(element, kAXRoleAttribute) == "AXRow" { rows.append(element); return false }
            return true
        }
        return rows
    }

    /// Visits the tree depth first; `visit` returns whether to go inside.
    private static func walk(_ element: AXUIElement, depth: Int = 0, limit: inout Int,
                             _ visit: (AXUIElement) -> Bool) {
        limit -= 1
        guard limit > 0, depth < 80, visit(element) else { return }
        for child in children(element) { walk(child, depth: depth + 1, limit: &limit, visit) }
    }

    private static func walk(_ element: AXUIElement, _ visit: (AXUIElement) -> Bool) {
        var limit = 60_000
        walk(element, limit: &limit, visit)
    }

    /// The texts of the links in `element` that lead to `prefix`, such as
    /// a song's artists, each once, in order.
    private static func linked(_ element: AXUIElement, _ prefix: String) -> [String] {
        var found: [String] = []
        walk(element) { inside in
            var value: AnyObject?
            guard AXUIElementCopyAttributeValue(inside, kAXURLAttribute as CFString, &value) == .success,
                  let url = value as? URL else { return true }
            let path = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
            guard path.hasPrefix(prefix) else { return true }
            var texts: [String] = []
            var links: [String] = []
            collect(inside, into: &texts, links: &links)
            let text = texts.joined().trimmingCharacters(in: .whitespaces)
            if !text.isEmpty, !found.contains(text) { found.append(text) }
            return false
        }
        return found
    }

    private static func integer(_ element: AXUIElement, _ attribute: String) -> Int? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.intValue
    }

    private static func collect(_ element: AXUIElement, depth: Int = 0, into texts: inout [String], links: inout [String]) {
        guard depth < 30 else { return }
        if let value = string(element, kAXValueAttribute), !value.isEmpty {
            texts.append(value)
        } else if let title = string(element, kAXTitleAttribute), !title.isEmpty,
                  string(element, kAXRoleAttribute) != "AXButton" {
            // A link's title repeats the text inside it; a row's names
            // what its parts leave out.
            var inner: [String] = []
            var innerLinks: [String] = []
            for child in children(element) { collect(child, depth: depth + 1, into: &inner, links: &innerLinks) }
            if !inner.joined().contains(title) { texts.append(title) }
        }
        var value: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXURLAttribute as CFString, &value) == .success, let url = value as? URL {
            links.append(url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path)
        }
        // In the narrow list Spotify links nothing; the row's hidden parts
        // are named after what it opens, "onClickHintspotify:playlist:<id>".
        if let identifier = string(element, "AXDOMIdentifier"),
           let range = identifier.range(of: #"spotify:(playlist|album):[A-Za-z0-9]+"#, options: .regularExpression) {
            links.append(identifier[range].dropFirst("spotify:".count).replacingOccurrences(of: ":", with: "/"))
        }
        for child in children(element) { collect(child, depth: depth + 1, into: &texts, links: &links) }
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func isDuration(_ text: String) -> Bool {
        text.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil
    }

    private static func seconds(_ text: String) -> TimeInterval {
        text.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
}
