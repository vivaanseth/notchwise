// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

// MARK: - Widgets

/// A widget the island's home can hold.
enum NotchHomeWidget: String, Codable, CaseIterable, Identifiable {
    /// Any pieces of the app together: sliders, switches, actions and
    /// readings, in whatever mix. First, so the gallery offers it first.
    case mix
    case clock, date, worldClock, weather, battery
    case music, agents, aiSpend
    case pomodoro, timer, downloads, upNext
    case shortcuts, vitals, disk
    case keepAwake, microphone, focus, volume
    case clipboard, notes
    var id: String { rawValue }

    /// Shown only while what it follows runs.
    var isLive: Bool { self == .music || self == .agents || self == .timer || self == .downloads }

    /// The island page it belongs to; the widget is offered only with it.
    var module: NotchModule? {
        switch self {
        case .music: return .music
        case .agents, .aiSpend: return .agents
        case .timer, .pomodoro: return .timer
        case .downloads: return .downloads
        case .upNext: return .calendar
        default: return nil
        }
    }

    /// Whether the Mac offers what the widget shows or does.
    var isAvailable: Bool {
        switch self {
        case .keepAwake: return AppFeature.keepAwake.isAvailable
        case .microphone: return AppFeature.micMute.isAvailable
        case .clipboard: return AppFeature.clipboardHistory.isAvailable
        case .notes: return AppFeature.scratchpad.isAvailable
        case .weather: return NotchWeatherService.shared.isEnabled
        case .battery: return LockBattery.read() != nil
        default: return true
        }
    }

    var symbol: String {
        switch self {
        case .mix: return "square.grid.3x2.fill"
        case .clock: return "clock"
        case .date: return "calendar.day.timeline.left"
        case .worldClock: return "globe"
        case .weather: return "cloud.sun.fill"
        case .battery: return "battery.75percent"
        case .music: return "music.note"
        case .agents: return "sparkles"
        case .aiSpend: return "dollarsign.circle"
        case .pomodoro: return "timer"
        case .timer: return "stopwatch"
        case .downloads: return "arrow.down.circle"
        case .upNext: return "calendar"
        case .shortcuts: return "square.grid.2x2"
        case .vitals: return "gauge.with.dots.needle.33percent"
        case .disk: return "internaldrive"
        case .keepAwake: return "cup.and.saucer.fill"
        case .microphone: return "mic.fill"
        case .focus: return "moon.fill"
        case .volume: return "speaker.wave.2.fill"
        case .clipboard: return "doc.on.clipboard"
        case .notes: return "note.text"
        }
    }

    var tint: Color {
        switch self {
        case .mix: return .purple
        case .clock, .worldClock: return .blue
        case .date, .upNext: return .red
        case .weather: return .cyan
        case .battery, .vitals: return .green
        case .music: return NotchModule.music.tint
        case .agents, .aiSpend, .pomodoro, .timer: return .orange
        case .downloads, .disk: return .blue
        case .shortcuts: return .purple
        case .keepAwake: return .yellow
        case .microphone: return .red
        case .focus: return .indigo
        case .volume: return .pink
        case .clipboard: return .teal
        case .notes: return .mint
        }
    }

    func title(_ language: AppLanguage) -> String {
        let extras = FeatureStrings.notchExtras(language)
        let activities = FeatureStrings.notchActivities(language)
        let s = L10n.shared.s
        switch self {
        case .mix: return FeatureStrings.notchPieces(language).mix
        case .clock: return extras.clock
        case .date: return extras.date
        case .worldClock: return extras.worldClock
        case .weather: return extras.weather
        case .battery: return s.batteryLabel
        case .aiSpend: return extras.aiSpend
        case .pomodoro: return activities.pomodoro
        case .upNext: return extras.upNext
        case .shortcuts: return extras.shortcuts
        case .vitals: return extras.vitals
        case .disk: return s.diskSection
        case .keepAwake: return s.keepAwakeTitle
        case .microphone: return s.micMuteName
        case .focus: return extras.focus
        case .volume: return FeatureStrings.notch(language).volume
        case .clipboard: return FeatureStrings.clipboard(language).title
        case .notes: return FeatureStrings.scratchpad(language).pageTitle
        case .music, .agents, .timer, .downloads: return module?.title(language) ?? rawValue
        }
    }

    /// How wide, in columns of four, and how tall a new one is.
    var standardSize: (columns: Int, height: CGFloat) {
        switch self {
        case .mix: return (4, 96)
        case .clock: return (4, 56)
        case .date, .battery, .keepAwake, .microphone: return (1, 76)
        case .worldClock, .weather, .aiSpend, .focus: return (2, 56)
        case .music: return (4, 60)
        case .agents: return (4, 58)
        case .pomodoro: return (4, 64)
        case .timer, .downloads: return (2, 52)
        case .upNext: return (4, 40)
        case .shortcuts: return (4, 52)
        case .vitals: return (4, 44)
        case .disk: return (2, 48)
        case .volume: return (4, 40)
        case .clipboard: return (4, 96)
        case .notes: return (2, 96)
        }
    }

    /// The least height that still reads.
    var minimumHeight: CGFloat {
        switch self {
        case .upNext, .volume, .vitals, .disk, .focus: return 36
        default: return 44
        }
    }

    /// Whether the widget has choices of its own beyond its size.
    var hasOptions: Bool {
        switch self {
        case .mix, .shortcuts, .pomodoro, .worldClock, .vitals, .aiSpend: return true
        default: return false
        }
    }
}

// MARK: - Options

/// A shortcut the Shortcuts widget can offer.
enum NotchHomeAction: String, Codable, CaseIterable, Identifiable {
    case pomodoro, stopwatch, timer5, timer10, timer15, timer30, timer60
    case keepAwake, screenshot, recording, notes, microphone, commandBar
    var id: String { rawValue }

    static let standard: [NotchHomeAction] = [.pomodoro, .keepAwake, .screenshot, .notes]

    var minutes: Int? {
        switch self {
        case .timer5: return 5
        case .timer10: return 10
        case .timer15: return 15
        case .timer30: return 30
        case .timer60: return 60
        default: return nil
        }
    }

    var symbol: String {
        switch self {
        case .pomodoro: return "timer"
        case .stopwatch: return "stopwatch"
        case .timer5, .timer10, .timer15, .timer30, .timer60: return "hourglass"
        case .keepAwake: return "cup.and.saucer"
        case .screenshot: return "camera.viewfinder"
        case .recording: return "record.circle"
        case .notes: return "note.text"
        case .microphone: return "mic.slash"
        case .commandBar: return "command"
        }
    }

    var tint: Color {
        switch self {
        case .pomodoro, .stopwatch, .timer5, .timer10, .timer15, .timer30, .timer60: return .orange
        case .keepAwake: return .yellow
        case .screenshot: return .purple
        case .recording, .microphone: return .red
        case .notes: return .mint
        case .commandBar: return .blue
        }
    }

    func isAvailable(_ service: NotchService) -> Bool {
        switch self {
        case .pomodoro, .stopwatch, .timer5, .timer10, .timer15, .timer30, .timer60:
            return service.hubModules.contains(.timer)
        case .keepAwake: return AppFeature.keepAwake.isAvailable
        case .screenshot: return AppFeature.screenshot.isAvailable
        case .recording: return AppFeature.screenRecorder.isAvailable
        case .notes: return AppFeature.scratchpad.isAvailable
        case .microphone: return AppFeature.micMute.isAvailable
        case .commandBar: return AppFeature.commandBar.isAvailable
        }
    }

    func title(_ language: AppLanguage) -> String {
        let activities = FeatureStrings.notchActivities(language)
        let s = L10n.shared.s
        if let minutes {
            return Measurement(value: Double(minutes), unit: UnitDuration.minutes)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(language.formattingLocale()))
        }
        switch self {
        case .pomodoro: return activities.pomodoro
        case .stopwatch: return activities.stopwatch
        case .keepAwake: return s.keepAwakeTitle
        case .screenshot: return FeatureStrings.recentCaptures(language).screenshot
        case .recording: return FeatureStrings.recorder(language).pageTitle
        case .notes: return FeatureStrings.scratchpad(language).pageTitle
        case .microphone: return s.micMuteName
        case .commandBar: return FeatureStrings.commandBar(language).pageTitle
        default: return rawValue
        }
    }
}

/// A reading the Vitals widget can show.
enum NotchHomeMetric: String, Codable, CaseIterable, Identifiable {
    case cpu, memory, disk, aiSpend
    var id: String { rawValue }
    static let standard: [NotchHomeMetric] = [.cpu, .memory, .aiSpend]

    func title(_ language: AppLanguage) -> String {
        let s = L10n.shared.s
        switch self {
        case .cpu: return s.cpuLabel
        case .memory: return s.memorySection
        case .disk: return s.diskSection
        case .aiSpend: return FeatureStrings.notchExtras(language).aiSpend
        }
    }
}

/// A widget's own choices. Each field belongs to one kind of widget; the
/// others leave it unset.
struct NotchHomeOptions: Codable, Hashable {
    var actions: [NotchHomeAction]?
    var timeZone: String?
    var metrics: [NotchHomeMetric]?
    var period: String?
    /// What a Mix widget holds, in order.
    var pieces: [NotchPiece]?

    static let empty = NotchHomeOptions()
}

/// The time zones the World Clock offers, by their city.
enum NotchHomeTimeZones {
    static let all = [
        "Pacific/Honolulu", "America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York",
        "America/Sao_Paulo", "Europe/London", "Europe/Paris", "Europe/Berlin", "Europe/Istanbul", "Europe/Moscow",
        "Asia/Dubai", "Asia/Kolkata", "Asia/Singapore", "Asia/Shanghai", "Asia/Tokyo", "Asia/Seoul",
        "Australia/Sydney", "Pacific/Auckland",
    ]
    static let standard = "Europe/London"

    static func city(_ identifier: String) -> String {
        (identifier.split(separator: "/").last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
    }
}

// MARK: - Placed widgets

/// One widget on the home: what it is, its size and its choices.
struct NotchHomeItem: Codable, Hashable, Identifiable {
    var id: UUID
    var widget: NotchHomeWidget
    /// Columns of the home's four.
    var columns: Int
    var height: CGFloat
    var options: NotchHomeOptions

    init(widget: NotchHomeWidget, columns: Int? = nil, height: CGFloat? = nil, options: NotchHomeOptions = .empty) {
        id = UUID()
        self.widget = widget
        self.columns = min(4, max(1, columns ?? widget.standardSize.columns))
        self.height = max(widget.minimumHeight, height ?? widget.standardSize.height)
        self.options = options
    }

    private enum CodingKeys: String, CodingKey { case id, widget, columns, height, options, wide }

    /// Reads this layout and the earlier one, which knew only whole and half widths.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        widget = try container.decode(NotchHomeWidget.self, forKey: .widget)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        if let columns = try container.decodeIfPresent(Int.self, forKey: .columns) {
            self.columns = min(4, max(1, columns))
        } else {
            columns = (try container.decodeIfPresent(Bool.self, forKey: .wide) ?? true) ? 4 : 2
        }
        height = max(widget.minimumHeight, try container.decodeIfPresent(CGFloat.self, forKey: .height) ?? widget.standardSize.height)
        options = try container.decodeIfPresent(NotchHomeOptions.self, forKey: .options) ?? .empty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(widget, forKey: .widget)
        try container.encode(columns, forKey: .columns)
        try container.encode(height, forKey: .height)
        try container.encode(options, forKey: .options)
    }

    var actions: [NotchHomeAction] { options.actions ?? NotchHomeAction.standard }
    var metrics: [NotchHomeMetric] { options.metrics ?? NotchHomeMetric.standard }
    var timeZone: String { options.timeZone ?? NotchHomeTimeZones.standard }
    var period: AgentPeriod { options.period.flatMap(AgentPeriod.init(rawValue:)) ?? .today }
    var pieces: [NotchPiece] { options.pieces ?? [] }
}

/// A saved item that may name a widget this version no longer has.
private struct NotchHomeSavedItem: Decodable {
    let item: NotchHomeItem?
    init(from decoder: Decoder) throws { item = try? NotchHomeItem(from: decoder) }
}

// MARK: - The layout

/// The home's widgets in the order, sizes and choices made, kept in the settings.
final class NotchHomeLayout: ObservableObject {
    static let shared = NotchHomeLayout()
    static let columns = 4
    static let spacing: CGFloat = 8
    static let maximumHeight: CGFloat = 360

    static var standard: [NotchHomeItem] {
        [NotchHomeItem(widget: .clock), NotchHomeItem(widget: .music), NotchHomeItem(widget: .agents),
         NotchHomeItem(widget: .pomodoro), NotchHomeItem(widget: .timer), NotchHomeItem(widget: .downloads),
         NotchHomeItem(widget: .shortcuts), NotchHomeItem(widget: .vitals), NotchHomeItem(widget: .upNext)]
    }

    @Published private(set) var items: [NotchHomeItem]
    @Published var editing = false {
        didSet { if !editing { showingGallery = false; configuring = nil } }
    }
    @Published var showingGallery = false
    /// The widget whose choices are open.
    @Published var configuring: UUID?

    private init() { items = Self.stored() }

    static func stored(in defaults: UserDefaults = .standard) -> [NotchHomeItem] {
        guard let data = defaults.data(forKey: DefaultsKey.notchHomeLayout), !data.isEmpty,
              let saved = try? JSONDecoder().decode([NotchHomeSavedItem].self, from: data) else { return standard }
        return saved.compactMap(\.item)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: DefaultsKey.notchHomeLayout)
    }

    func item(_ id: UUID) -> NotchHomeItem? { items.first { $0.id == id } }

    func endEditing() { if editing { editing = false } }

    func move(_ id: UUID, to target: UUID) {
        guard let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == target }), from != to else { return }
        items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    /// A size as it is dragged; saved once the drag ends.
    func resize(_ id: UUID, columns: Int, height: CGFloat) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let columns = min(Self.columns, max(1, columns))
        let height = min(Self.maximumHeight, max(items[index].widget.minimumHeight, (height / 4).rounded() * 4))
        guard items[index].columns != columns || items[index].height != height else { return }
        items[index].columns = columns
        items[index].height = height
    }

    func update(_ id: UUID, _ change: (inout NotchHomeItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
        save()
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        if configuring == id { configuring = nil }
        save()
    }

    @discardableResult
    func add(_ widget: NotchHomeWidget) -> UUID {
        let item = NotchHomeItem(widget: widget)
        items.append(item)
        save()
        return item.id
    }

    /// Puts a piece in the last Mix widget, or in a new one at the end.
    func addPiece(_ piece: NotchPiece) {
        if let index = items.lastIndex(where: { $0.widget == .mix }) {
            guard !items[index].pieces.contains(piece) else { return }
            items[index].options.pieces = items[index].pieces + [piece]
        } else {
            items.append(NotchHomeItem(widget: .mix, options: NotchHomeOptions(pieces: [piece])))
        }
        save()
    }

    func reset() {
        items = Self.standard
        save()
    }

    /// Where each widget sits in a home `width` wide: rows of four columns
    /// filled in order, each row as tall as its tallest.
    static func place(_ items: [NotchHomeItem], width: CGFloat) -> (frames: [UUID: CGRect], height: CGFloat) {
        let column = max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
        var frames: [UUID: CGRect] = [:]
        var used = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for item in items {
            let span = min(columns, max(1, item.columns))
            if used + span > columns {
                y += rowHeight + spacing
                used = 0
                rowHeight = 0
            }
            frames[item.id] = CGRect(x: CGFloat(used) * (column + spacing), y: y,
                                     width: CGFloat(span) * column + CGFloat(span - 1) * spacing, height: item.height)
            used += span
            rowHeight = max(rowHeight, item.height)
        }
        return (frames, items.isEmpty ? 0 : y + rowHeight)
    }

    static func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }
}
