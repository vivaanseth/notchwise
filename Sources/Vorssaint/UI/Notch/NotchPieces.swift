// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

// MARK: - What a piece is

/// Anything the app can do or show, as one piece the island can hold: a
/// level to slide, a reading, a page, a window layout, a media key, or one
/// of the Command Bar's actions, feature switches and Settings pages. The
/// Command Bar's catalog is the source, so a feature added there is in the
/// island too, under the same name.
struct NotchPiece: Hashable, Codable, Identifiable {
    let id: String

    init(_ id: String) { self.id = id }

    init(from decoder: Decoder) throws {
        id = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }

    static func level(_ item: NotchControlItem) -> NotchPiece { NotchPiece("level." + item.rawValue) }
    static func reading(_ reading: NotchPieceReading) -> NotchPiece { NotchPiece("reading." + reading.rawValue) }
    static func page(_ module: NotchModule) -> NotchPiece { NotchPiece("page." + module.rawValue) }
    static func window(_ action: WindowLayoutAction) -> NotchPiece { NotchPiece("window." + action.rawValue) }
    static func media(_ key: NotchPieceMedia) -> NotchPiece { NotchPiece("media." + key.rawValue) }
    static func command(_ id: String) -> NotchPiece { NotchPiece("cmd." + id) }
}

/// A reading the island draws live.
enum NotchPieceReading: String, CaseIterable {
    case weather, battery, time, date, focus
}

/// A media key.
enum NotchPieceMedia: String, CaseIterable {
    case previous, playPause, next
}

/// Where a piece is listed.
enum NotchPieceSection: Int, CaseIterable, Identifiable {
    case levels, readings, actions, media, pages, windows, features, settings
    var id: Int { rawValue }

    func title(_ text: NotchPiecesStrings) -> String {
        switch self {
        case .levels: return text.levels
        case .readings: return text.readings
        case .actions: return text.actions
        case .media: return text.media
        case .pages: return text.pages
        case .windows: return text.windows
        case .features: return text.features
        case .settings: return text.settings
        }
    }
}

/// A piece as it stands now: its name, its look, its state and what a click does.
struct NotchPieceInfo: Identifiable {
    enum Kind {
        case level(NotchControlItem)
        case reading(NotchPieceReading)
        case tap
    }

    let piece: NotchPiece
    let section: NotchPieceSection
    let title: String
    var subtitle = ""
    let symbol: String
    let tint: Color
    var keywords = ""
    var active = false
    var kind = Kind.tap
    /// A reading's answer, shown beside its name.
    var value: String?
    /// A click asks once more first, with these words.
    var confirmation: String?
    /// The island stays open while it runs, so the change shows there; the
    /// rest close it first, so they act on the app in front or the screen.
    var inPlace = false
    /// Switched off in Settings: a click opens its page there instead.
    var setupPage: SettingsPage?
    var run: () -> Void = {}

    var id: String { piece.id }

    var isLevel: Bool {
        if case .level = kind { return true }
        return false
    }

    /// Runs it from the island, as its kind asks.
    func perform(in service: NotchService) {
        if let setupPage {
            service.perform {
                SettingsRouter.shared.page = setupPage
                (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
            }
            return
        }
        if inPlace {
            run()
            NotchPieceStore.shared.refreshSoon()
        } else {
            service.perform(run)
        }
    }

    /// Whether `words` find it: every word in its name, its area or the
    /// words it answers to.
    func matches(_ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let haystack = (title + " " + subtitle + " " + keywords).folding(options: [.caseInsensitive, .diacriticInsensitive],
                                                                         locale: nil)
        return words.allSatisfy { haystack.contains($0) }
    }
}

// MARK: - Every piece

enum NotchPieceCatalog {
    /// Rows the island draws in its own way, or that need typing.
    private static let skipped: Set<String> = [
        "action.volume", "action.brightness", "action.openURL", "action.feedback.bug", "action.feedback.feature",
        "answer.battery", "answer.date", "answer.time",
    ]

    /// Actions that change something the island can show, so it stays open.
    private static let inPlaceActions: Set<String> = [
        "action.keepAwake", "action.micMute", "action.soundMute", "action.darkMode", "action.hiddenFiles",
        "action.desktopIcons", "action.wifi", "action.cleanURL", "action.clipboardClearRecent",
    ]

    /// Words a piece answers to beyond its name, for what people call it.
    private static let extraKeywords: [String: String] = [
        "action.cleaningMode": "lock keyboard keyboard lock clean wipe screen block keys",
        "action.lockScreen": "lock mac",
        "action.keepAwake": "caffeine awake sleep",
        "action.darkMode": "appearance light dark",
        "action.micMute": "microphone mute",
        "action.displayOff": "screen off sleep display",
    ]

    static func all(service: NotchService) -> [NotchPieceInfo] {
        let language = L10n.shared.language
        var pieces = levels(language) + readings(language)
        pieces += CommandBarCatalog.build(automationDenied: false).compactMap(command)
        pieces += media(language)
        pieces += pages(service, language: language)
        pieces += windows(language)
        // Stable within each section: the catalog's own order.
        return pieces.enumerated()
            .sorted { ($0.element.section.rawValue, $0.offset) < ($1.element.section.rawValue, $1.offset) }
            .map(\.element)
    }

    private static func levels(_ language: AppLanguage) -> [NotchPieceInfo] {
        let tints: [NotchControlItem: Color] = [.volume: NotchStyle.Tint.pink, .brightness: NotchStyle.Tint.yellow,
                                                .keyboardLight: NotchStyle.Tint.orange]
        return [NotchControlItem.volume, .brightness, .keyboardLight].compactMap { item in
            guard item.isAvailable() || item == .volume else { return nil }
            return NotchPieceInfo(piece: .level(item), section: .levels, title: item.title(L10n.shared),
                                  symbol: item.symbol, tint: tints[item] ?? .white, kind: .level(item))
        }
    }

    private static func readings(_ language: AppLanguage) -> [NotchPieceInfo] {
        let extras = FeatureStrings.notchExtras(language)
        var pieces: [NotchPieceInfo] = []
        let weather = NotchWeatherService.shared
        if weather.isEnabled {
            pieces.append(NotchPieceInfo(piece: .reading(.weather), section: .readings, title: extras.weather,
                                         symbol: "cloud.sun.fill", tint: NotchStyle.Tint.cyan,
                                         kind: .reading(.weather), value: weather.displayTemperature(), inPlace: true))
        }
        if let battery = LockBattery.read() {
            pieces.append(NotchPieceInfo(piece: .reading(.battery), section: .readings, title: L10n.shared.s.batteryLabel,
                                         symbol: "battery.75percent", tint: NotchStyle.Tint.green,
                                         kind: .reading(.battery), value: "\(battery.percent)%", inPlace: true))
        }
        pieces.append(NotchPieceInfo(piece: .reading(.time), section: .readings, title: extras.clock, symbol: "clock",
                                     tint: NotchStyle.Tint.blue, kind: .reading(.time), inPlace: true))
        pieces.append(NotchPieceInfo(piece: .reading(.date), section: .readings, title: extras.date, symbol: "calendar",
                                     tint: NotchStyle.Tint.red, kind: .reading(.date), inPlace: true))
        pieces.append(NotchPieceInfo(piece: .reading(.focus), section: .readings, title: extras.focus, symbol: "moon.fill",
                                     tint: NotchStyle.Tint.indigo, kind: .reading(.focus), inPlace: true))
        return pieces
    }

    private static func command(_ entry: CommandBarEntry) -> NotchPieceInfo? {
        guard !entry.takesArgument, !entry.keepsBarOpen, entry.uninstallAppURL == nil, !skipped.contains(entry.id)
        else { return nil }
        if entry.numericRange != nil, !entry.numericIsOptional { return nil }
        let section: NotchPieceSection
        let id = entry.id
        if id.hasPrefix("toggle.") { section = .features }
        else if id.hasPrefix("settings.") { section = .settings }
        else if id.hasPrefix("answer.") { section = .readings }
        else if id.hasPrefix("action.") || id.hasPrefix("link.") || id.hasPrefix("folder.") { section = .actions }
        else { return nil }
        let symbol: String
        switch entry.icon {
        case .symbol(let name): symbol = name
        case .filePath: symbol = "folder.fill"
        default: symbol = id.hasPrefix("link.") ? "link" : "square.grid.2x2"
        }
        var setupPage: SettingsPage?
        if case .needsSetup(_, let page) = entry.trouble { setupPage = page }
        let base = id.split(separator: ".").prefix(2).joined(separator: ".")
        // A switch reads by its feature's name; its state is the chip's fill.
        let title = section == .features && !entry.keywords.isEmpty ? entry.keywords : entry.title
        return NotchPieceInfo(
            piece: .command(id), section: section, title: title, subtitle: entry.subtitle, symbol: symbol,
            tint: tint(for: id, section: section),
            keywords: entry.keywords + " " + (extraKeywords[base] ?? "") + " " + entry.title,
            active: entry.isActive, value: entry.answerValue, confirmation: entry.confirmationPrompt,
            inPlace: section == .features || section == .readings || inPlaceActions.contains(base),
            setupPage: setupPage, run: { entry.run(nil) })
    }

    private static func tint(for id: String, section: NotchPieceSection) -> Color {
        switch section {
        case .settings: return NotchStyle.Tint.gray
        case .readings: return NotchStyle.Tint.green
        case .features:
            let raw = id.dropFirst("toggle.".count).split(separator: ".").first.map(String.init) ?? ""
            switch AppFeature(rawValue: raw)?.group {
            case .windowsDock: return NotchStyle.Tint.blue
            case .mouseKeyboard: return NotchStyle.Tint.purple
            case .clipboardFiles: return NotchStyle.Tint.teal
            case .sound: return NotchStyle.Tint.pink
            case .energyDisplay: return NotchStyle.Tint.yellow
            case .tools: return NotchStyle.Tint.orange
            case .dynamicIsland: return NotchStyle.Tint.indigo
            case .monitor: return NotchStyle.Tint.green
            case nil: return NotchStyle.Tint.mint
            }
        default: break
        }
        let name = id.split(separator: ".").dropFirst().first.map(String.init) ?? ""
        switch name {
        case "screenshot", "scrollingScreenshot", "screenRecorder", "recentCaptures", "screenOCR", "colorPicker":
            return NotchStyle.Tint.purple
        case "clipboardWindow", "clipboardClearRecent", "snippetLibrary", "pastePlain", "cleanURL": return NotchStyle.Tint.teal
        case "scratchpad": return NotchStyle.Tint.mint
        case "cameraPreview", "wifi": return NotchStyle.Tint.cyan
        case "cleaningMode": return NotchStyle.Tint.orange
        case "keepAwake": return NotchStyle.Tint.yellow
        case "micMute", "soundMute", "power": return NotchStyle.Tint.red
        case "darkMode": return NotchStyle.Tint.indigo
        case "appUpdates", "cleaner", "uninstaller", "quickLauncher": return NotchStyle.Tint.green
        default: return NotchStyle.Tint.blue
        }
    }

    private static func media(_ language: AppLanguage) -> [NotchPieceInfo] {
        let text = FeatureStrings.radialMenu(language)
        let music = NotchMusicService.shared
        func key(_ key: NotchPieceMedia, _ title: String, _ symbol: String, _ command: NotchMusicService.Command) -> NotchPieceInfo {
            NotchPieceInfo(piece: .media(key), section: .media, title: title, symbol: symbol, tint: NotchStyle.Tint.pink,
                           active: key == .playPause && music.playback?.isPlaying == true, inPlace: true,
                           run: { if !music.send(command), key == .playPause { _ = NotchPreferredPlayer.open() } })
        }
        return [key(.previous, text.mediaPrevious, "backward.fill", .previous),
                key(.playPause, text.mediaPlayPause, "playpause.fill", .toggle),
                key(.next, text.mediaNext, "forward.fill", .next)]
    }

    private static func pages(_ service: NotchService, language: AppLanguage) -> [NotchPieceInfo] {
        let home = FeatureStrings.notchHub(language).home
        return service.modules.map { module in
            let isHome = module == service.homeModule
            return NotchPieceInfo(piece: .page(module), section: .pages,
                                  title: module == .voice ? home : module.title(language),
                                  symbol: module == .voice ? "house.fill" : module.symbol, tint: module.tint,
                                  keywords: isHome ? home : "", inPlace: true,
                                  run: { isHome ? service.openHome() : service.select(module) })
        }
    }

    private static func windows(_ language: AppLanguage) -> [NotchPieceInfo] {
        guard AppFeature.windowLayout.isAvailable else { return [] }
        let text = FeatureStrings.windowLayout(language)
        return WindowLayoutAction.allCases.map { action in
            NotchPieceInfo(piece: .window(action), section: .windows, title: action.title(text), subtitle: text.title,
                           symbol: action.symbolName, tint: NotchStyle.Tint.blue, run: {
                               if case .failure = WindowLayoutService.shared.apply(action) { NSSound.beep() }
                           })
        }
    }
}

// MARK: - Kept current

/// Every piece, rebuilt when asked and at most once a second, so the
/// island's lists and widgets share one reading of the app's state.
final class NotchPieceStore: ObservableObject {
    static let shared = NotchPieceStore()

    @Published private(set) var pieces: [NotchPieceInfo] = []
    private var byID: [String: NotchPieceInfo] = [:]
    private var builtAt: TimeInterval = -.infinity

    private init() {}

    func refresh(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - builtAt > 1 else { return }
        builtAt = now
        let built = NotchPieceCatalog.all(service: .shared)
        byID = Dictionary(built.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        pieces = built
    }

    /// After a click, once what it changed has settled.
    func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.refresh(force: true) }
    }

    func info(_ piece: NotchPiece) -> NotchPieceInfo? { byID[piece.id] }
}
