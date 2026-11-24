// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import EventKit
import SwiftUI

/// The island's home: the widgets the person chose, in their order, each the
/// home's whole width or half of it, two halves sharing a row. Widgets for
/// what can run, the song, the agents, a timer, a download, show only while
/// it does. Edit mode shows every widget placed: drag one to move it, and
/// change its size, take it away or add one that is not there. The island
/// grows to fit, so a bigger home is a matter of adding to it. The pages are
/// the island's own row of icons above, so the home repeats none.
struct NotchHomeView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where each widget sits, for dragging, in the home's own space.
    @State private var frames: [NotchHomeWidget: CGRect] = [:]
    @State private var dragging: NotchHomeWidget?
    @State private var dragPoint: CGPoint = .zero
    @State private var grab: CGSize = .zero
    /// The widget a drag last traded places with, until it leaves it, so the
    /// two never swap back and forth under a still pointer.
    @State private var lastSwap: NotchHomeWidget?

    private static let spacing: CGFloat = 8
    private static let space = "notch.home"

    var body: some View {
        let live = Self.live(running: Set(service.compactActivities), music: music.playback,
                             agents: !usage.snapshot.live.isEmpty,
                             downloading: downloads.items.contains { $0.active && !$0.completed })
        let shown = layout.items.filter { item in
            offers(item.widget) && (layout.editing || !item.widget.isLive || live.contains(item.widget))
        }
        let rows = NotchHomeLayout.rows(shown)
        VStack(spacing: Self.spacing) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: Self.spacing) {
                    ForEach(row) { item in
                        // A half alone in its row spans it, unless edit mode shows its size.
                        let wide = item.wide || (row.count == 1 && !layout.editing)
                        cell(item, wide: wide, live: live)
                    }
                    if layout.editing, row.count == 1, !row[0].wide {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .frame(height: row.map { $0.widget.height(wide: $0.wide || (row.count == 1 && !layout.editing)) }.max() ?? 0)
            }
            if layout.editing {
                NotchHomeEditTray(service: service)
                    .transition(.blurReplace)
            }
        }
        .coordinateSpace(name: Self.space)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: shown)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: layout.editing)
        .contextMenu {
            Button(layout.editing ? FeatureStrings.notchExtras(l10n.language).done
                   : FeatureStrings.notchExtras(l10n.language).editHome) { layout.editing.toggle() }
        }
        // Leaving the home ends editing, as closing a sheet would.
        .onDisappear { layout.editing = false }
    }

    static func live(running: Set<NotchCompactActivity>, music: NotchPlayback?, agents: Bool,
                     downloading: Bool) -> Set<NotchHomeWidget> {
        var live = Set<NotchHomeWidget>()
        if let music, running.contains(.music) || music.isPlaying { live.insert(.music) }
        if running.contains(.agents), agents { live.insert(.agents) }
        if running.contains(.timer) { live.insert(.timer) }
        if running.contains(.downloads), downloading { live.insert(.downloads) }
        return live
    }

    /// Whether the island can show this widget: its page is in the island.
    private func offers(_ widget: NotchHomeWidget) -> Bool {
        widget.module.map(service.hubModules.contains) ?? true
    }

    @ViewBuilder private func cell(_ item: NotchHomeItem, wide: Bool, live: Set<NotchHomeWidget>) -> some View {
        let widget = item.widget
        let lifted = dragging == widget
        Group {
            if !widget.isLive || live.contains(widget) {
                content(widget, wide: wide)
            } else {
                NotchHomePlaceholder(widget: widget)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(!layout.editing)
        .overlay {
            if layout.editing {
                NotchHomeEditChrome(item: item, lifted: lifted)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[widget] = $0 }
        .scaleEffect(lifted ? 1.03 : 1)
        .shadow(color: .black.opacity(lifted ? 0.35 : 0), radius: lifted ? 10 : 0, y: lifted ? 4 : 0)
        .offset(lifted ? liftOffset(widget) : .zero)
        .zIndex(lifted ? 1 : 0)
        .gesture(drag(widget), including: layout.editing ? .all : .subviews)
    }

    @ViewBuilder private func content(_ widget: NotchHomeWidget, wide: Bool) -> some View {
        switch widget {
        case .clock: NotchHomeSky(compact: !wide)
        case .music: NotchHomeMusicCard(service: service, compact: !wide)
        case .agents:
            if wide { NotchHomeAgentsCard(service: service) } else { NotchHomeAgentsTile(service: service) }
        case .timer:
            if wide { NotchHomeTimerCard(service: service) } else { NotchHomeTimerTile(service: service) }
        case .downloads:
            if wide { NotchHomeDownloadCard(service: service) } else { NotchHomeDownloadTile(service: service) }
        case .upNext: NotchHomeUpNext(service: service, compact: !wide)
        case .shortcuts: NotchHomeQuickStart(service: service, limit: wide ? 4 : 2)
        case .vitals: NotchHomeVitalsRow(service: service, compact: !wide)
        }
    }

    /// The lifted widget follows the pointer from where it was grabbed.
    private func liftOffset(_ widget: NotchHomeWidget) -> CGSize {
        guard let frame = frames[widget] else { return .zero }
        return CGSize(width: dragPoint.x - grab.width - frame.minX, height: dragPoint.y - grab.height - frame.minY)
    }

    private func drag(_ widget: NotchHomeWidget) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if dragging != widget, let frame = frames[widget] {
                    dragging = widget
                    grab = CGSize(width: value.startLocation.x - frame.minX, height: value.startLocation.y - frame.minY)
                }
                dragPoint = value.location
                let target = frames.first { $0.key != widget && $0.value.contains(value.location) }?.key
                guard let target else { lastSwap = nil; return }
                guard target != lastSwap else { return }
                lastSwap = target
                withAnimation(reduceMotion ? nil : NotchStyle.Motion.layout) { layout.move(widget, to: target) }
            }
            .onEnded { _ in
                withAnimation(reduceMotion ? nil : NotchStyle.Motion.layout) { dragging = nil }
                lastSwap = nil
                layout.save()
            }
    }
}

// MARK: - The layout

/// A widget the home can hold.
enum NotchHomeWidget: String, Codable, CaseIterable, Identifiable {
    case clock, music, agents, timer, downloads, upNext, shortcuts, vitals
    var id: String { rawValue }

    /// Shown only while what it follows runs.
    var isLive: Bool { self == .music || self == .agents || self == .timer || self == .downloads }

    /// The island page it belongs to; the widget is offered only with it.
    var module: NotchModule? {
        switch self {
        case .music: return .music
        case .agents: return .agents
        case .timer: return .timer
        case .downloads: return .downloads
        case .upNext: return .calendar
        case .clock, .shortcuts, .vitals: return nil
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .music: return "music.note"
        case .agents: return "sparkles"
        case .timer: return "timer"
        case .downloads: return "arrow.down.circle"
        case .upNext: return "calendar"
        case .shortcuts: return "square.grid.2x2"
        case .vitals: return "gauge.with.dots.needle.33percent"
        }
    }

    var tint: Color {
        switch self {
        case .clock: return .blue
        case .music: return NotchModule.music.tint
        case .agents: return .orange
        case .timer: return .orange
        case .downloads: return .blue
        case .upNext: return .red
        case .shortcuts: return .purple
        case .vitals: return .green
        }
    }

    func title(_ language: AppLanguage) -> String {
        let extras = FeatureStrings.notchExtras(language)
        switch self {
        case .clock: return extras.clock
        case .upNext: return extras.upNext
        case .shortcuts: return extras.shortcuts
        case .vitals: return extras.vitals
        case .music, .agents, .timer, .downloads: return module?.title(language) ?? rawValue
        }
    }

    /// Its row's height, at the home's whole width or at half.
    func height(wide: Bool) -> CGFloat {
        switch self {
        case .clock: return 56
        case .music: return 60
        case .agents, .timer, .downloads: return wide ? 58 : 50
        case .upNext: return wide ? 36 : 46
        case .shortcuts: return 50
        case .vitals: return 44
        }
    }
}

struct NotchHomeItem: Codable, Equatable, Hashable, Identifiable {
    var widget: NotchHomeWidget
    var wide: Bool
    var id: NotchHomeWidget { widget }
}

/// The home's widgets in the order and sizes chosen, kept in the settings.
final class NotchHomeLayout: ObservableObject {
    static let shared = NotchHomeLayout()

    static let standard: [NotchHomeItem] = [
        NotchHomeItem(widget: .clock, wide: true), NotchHomeItem(widget: .music, wide: true),
        NotchHomeItem(widget: .agents, wide: true), NotchHomeItem(widget: .timer, wide: false),
        NotchHomeItem(widget: .downloads, wide: false), NotchHomeItem(widget: .shortcuts, wide: true),
        NotchHomeItem(widget: .vitals, wide: true), NotchHomeItem(widget: .upNext, wide: true),
    ]

    @Published private(set) var items: [NotchHomeItem]
    @Published var editing = false

    private init() { items = Self.stored() }

    /// The saved layout, each widget once, or the standard one.
    static func stored(in defaults: UserDefaults = .standard) -> [NotchHomeItem] {
        guard let data = defaults.data(forKey: DefaultsKey.notchHomeLayout), !data.isEmpty,
              let saved = try? JSONDecoder().decode([NotchHomeItem].self, from: data) else { return standard }
        var seen = Set<NotchHomeWidget>()
        return saved.filter { seen.insert($0.widget).inserted }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: DefaultsKey.notchHomeLayout)
    }

    /// The rows the widgets fill: a whole-width one alone, halves in pairs.
    static func rows(_ items: [NotchHomeItem]) -> [[NotchHomeItem]] {
        var rows: [[NotchHomeItem]] = []
        var index = 0
        while index < items.count {
            let item = items[index]
            if !item.wide, index + 1 < items.count, !items[index + 1].wide {
                rows.append([item, items[index + 1]])
                index += 2
            } else {
                rows.append([item])
                index += 1
            }
        }
        return rows
    }

    /// The widgets not on the home, to add.
    var missing: [NotchHomeWidget] { NotchHomeWidget.allCases.filter { widget in !items.contains { $0.widget == widget } } }

    func move(_ widget: NotchHomeWidget, to target: NotchHomeWidget) {
        guard let from = items.firstIndex(where: { $0.widget == widget }),
              let to = items.firstIndex(where: { $0.widget == target }), from != to else { return }
        items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    func toggleSize(_ widget: NotchHomeWidget) {
        guard let index = items.firstIndex(where: { $0.widget == widget }) else { return }
        items[index].wide.toggle()
        save()
    }

    func remove(_ widget: NotchHomeWidget) {
        items.removeAll { $0.widget == widget }
        save()
    }

    func add(_ widget: NotchHomeWidget) {
        guard !items.contains(where: { $0.widget == widget }) else { return }
        items.append(NotchHomeItem(widget: widget, wide: true))
        save()
    }

    func reset() {
        items = Self.standard
        save()
    }
}

// MARK: - Editing

/// The home's top bar: into editing its widgets, and out again.
struct NotchHomeEditButton: View {
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        NotchIconButton(symbol: layout.editing ? "checkmark" : "pencil", title: layout.editing ? text.done : text.editHome) {
            layout.editing.toggle()
        }
    }
}

/// Over each widget while editing: a dashed edge, its size and its removal.
private struct NotchHomeEditChrome: View {
    let item: NotchHomeItem
    let lifted: Bool
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        // The buttons sit on the corners, clear of what the widget shows.
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .strokeBorder(.white.opacity(lifted ? 0.7 : 0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                button("minus", title: text.remove) { layout.remove(item.widget) }
                    .offset(x: -6, y: -6)
            }
            .overlay(alignment: .bottomTrailing) {
                button(item.wide ? "rectangle.split.2x1" : "rectangle", title: text.resize) { layout.toggleSize(item.widget) }
                    .offset(x: 6, y: 6)
            }
            .help(item.widget.title(l10n.language))
    }

    private func button(_ symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(NotchStyle.primary)
                .frame(width: 20, height: 20)
                .background(.black.opacity(0.65), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 10))
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A widget for something not running now, while editing: its mark, its
/// name and that it shows while in use.
private struct NotchHomePlaceholder: View {
    let widget: NotchHomeWidget
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: widget.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(widget.tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(widget.title(l10n.language))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                Text(FeatureStrings.notchExtras(l10n.language).showsWhenRunning)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NotchStyle.tertiary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(widget.tint.opacity(0.1))
        .notchPlatter(cornerRadius: 14)
    }
}

/// Under the widgets while editing: those not on the home, to add, and the
/// way back to the standard home or out of editing.
private struct NotchHomeEditTray: View {
    let service: NotchService
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        let missing = layout.missing.filter { widget in widget.module.map(service.hubModules.contains) ?? true }
        VStack(alignment: .leading, spacing: 7) {
            if !missing.isEmpty {
                Text(text.addWidget)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NotchStyle.tertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(missing) { widget in
                            Button { layout.add(widget) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                                    Image(systemName: widget.symbol).foregroundStyle(widget.tint)
                                    Text(widget.title(l10n.language))
                                }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(NotchStyle.primary)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(NotchStyle.control, in: Capsule())
                            }
                            .buttonStyle(NotchButtonStyle(cornerRadius: 13))
                        }
                    }
                }
            }
            HStack {
                NotchPillButton(title: text.resetLayout) { layout.reset() }
                Spacer(minLength: 0)
                NotchPillButton(title: text.done, prominent: true) { layout.editing = false }
            }
        }
        .padding(10)
        .notchPlatter(cornerRadius: 14)
    }
}

// MARK: - Always there

/// The time of day as a sky: dawn, day, dusk or night, behind a greeting, the
/// clock and the day, with the weather and the battery at the end.
private struct NotchHomeSky: View {
    /// Half the home's width: the clock and the day stacked, the battery beside.
    var compact = false
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var weather = NotchWeatherService.shared
    @ObservedObject private var focus = NotchFocusService.shared
    @State private var battery = LockBattery.read()

    enum Phase { case dawn, day, dusk, night }

    static func phase(hour: Int) -> Phase {
        switch hour {
        case 5..<8: return .dawn
        case 8..<17: return .day
        case 17..<20: return .dusk
        default: return .night
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let locale = l10n.language.formattingLocale()
            let text = FeatureStrings.notchExtras(l10n.language)
            let hour = Calendar.current.component(.hour, from: context.date)
            HStack(spacing: 10) {
                if compact {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(context.date.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(NotchStyle.primary)
                        Text(context.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale)))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Spacer(minLength: 2)
                    if let battery { NotchHomeBatteryRing(reading: battery) }
                } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hour >= 5 && hour < 12 ? text.greetingMorning : hour >= 12 && hour < 17 ? text.greetingAfternoon
                         : text.greetingEvening)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(context.date.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(NotchStyle.primary)
                        Text(context.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale)))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if focus.isFocused {
                    Image(systemName: focus.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.indigo)
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.25), in: Circle())
                        .help(focus.modeName)
                        .accessibilityLabel(focus.modeName)
                }
                if weather.isEnabled, let temperature = weather.displayTemperature() {
                    VStack(spacing: 1) {
                        Image(systemName: weather.symbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 16))
                        Text(temperature)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NotchStyle.primary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let battery { NotchHomeBatteryRing(reading: battery) }
                }
            }
            .padding(.horizontal, compact ? 10 : 12)
            .frame(height: 56)
            .background { NotchHomeSkyBackdrop(phase: Self.phase(hour: hour)) }
            .notchPlatter(cornerRadius: 16)
            .onAppear { battery = LockBattery.read() }
            .onChange(of: context.date) { battery = LockBattery.read() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The sky's colours for its phase, with the sun's glow by day or a few
/// stars at night. Still, so it costs nothing between minutes.
private struct NotchHomeSkyBackdrop: View {
    let phase: NotchHomeSky.Phase

    var body: some View {
        let colors: [Color] = switch phase {
        case .dawn: [Color(red: 0.98, green: 0.56, blue: 0.40), Color(red: 0.42, green: 0.33, blue: 0.64)]
        case .day: [Color(red: 0.28, green: 0.58, blue: 0.94), Color(red: 0.15, green: 0.32, blue: 0.66)]
        case .dusk: [Color(red: 0.96, green: 0.50, blue: 0.32), Color(red: 0.50, green: 0.24, blue: 0.60)]
        case .night: [Color(red: 0.18, green: 0.22, blue: 0.42), Color(red: 0.05, green: 0.07, blue: 0.17)]
        }
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.62)
            GeometryReader { proxy in
                if phase == .night {
                    ForEach(Self.stars, id: \.x) { star in
                        Circle().fill(.white.opacity(star.opacity))
                            .frame(width: star.size, height: star.size)
                            .position(x: proxy.size.width * star.x, y: proxy.size.height * star.y)
                    }
                } else {
                    // The sun low on the right at dawn and dusk, high by day.
                    let glow: Color = phase == .day ? Color(red: 1, green: 0.93, blue: 0.62) : Color(red: 1, green: 0.72, blue: 0.4)
                    RadialGradient(colors: [glow.opacity(0.55), glow.opacity(0)], center: .center, startRadius: 2, endRadius: 46)
                        .frame(width: 92, height: 92)
                        .position(x: proxy.size.width * 0.72, y: phase == .day ? 4 : proxy.size.height * 0.95)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private struct Star { let x: CGFloat; let y: CGFloat; let size: CGFloat; let opacity: Double }
    private static let stars = [
        Star(x: 0.52, y: 0.22, size: 1.6, opacity: 0.7), Star(x: 0.58, y: 0.62, size: 1.2, opacity: 0.45),
        Star(x: 0.64, y: 0.34, size: 2, opacity: 0.8), Star(x: 0.69, y: 0.78, size: 1.2, opacity: 0.4),
        Star(x: 0.47, y: 0.8, size: 1.4, opacity: 0.5), Star(x: 0.61, y: 0.12, size: 1.2, opacity: 0.55),
    ]
}

/// The battery as a ring that empties, green while it charges and red when low.
private struct NotchHomeBatteryRing: View {
    let reading: LockBattery.Reading

    var body: some View {
        let low = reading.percent <= 20 && !reading.plugged
        let color: Color = reading.plugged ? .green : low ? .red : .white
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(min(100, max(0, reading.percent))) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -1) {
                if reading.plugged {
                    Image(systemName: "bolt.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(.green)
                }
                Text("\(reading.percent)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(NotchStyle.primary)
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityElement()
        .accessibilityLabel("\(reading.percent)%")
    }
}

/// The calendar's next event today, in its calendar's colour, and when it
/// starts or how long it has left; once the day is done, that it is.
private struct NotchHomeUpNext: View {
    let service: NotchService
    /// Half the home's width: when it starts goes under its title.
    var compact = false
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        // Only a calendar that has been read can say the day is free.
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess, !calendar.loading {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let now = context.date
                let text = FeatureStrings.notchExtras(l10n.language)
                let next = calendar.events.first { event in
                    !event.allDay && event.end > now && (event.start <= now || Calendar.current.isDateInToday(event.start))
                }
                Button { service.select(.calendar) } label: {
                    HStack(spacing: 9) {
                        if let next {
                            let ongoing = next.start <= now
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(next.color.color)
                                .frame(width: 3, height: compact ? 32 : 22)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(text.upNext)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(NotchStyle.tertiary)
                                Text(NotchCalendarStrip.displayTitle(next, untitled: FeatureStrings.notchCalendar(l10n.language).untitled))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(NotchStyle.primary)
                                if compact { when(next, ongoing: ongoing, now: now) }
                            }
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !compact { when(next, ongoing: ongoing, now: now) }
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.green.opacity(0.85))
                            Text(text.freeToday)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(NotchStyle.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(height: compact ? 46 : 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .notchPlatter(cornerRadius: 12)
            }
        }
    }

    /// When the event starts, or how long it has left once it has.
    private func when(_ next: NotchCalendarEvent, ongoing: Bool, now: Date) -> some View {
        Group {
            if ongoing {
                HStack(spacing: 4) {
                    Circle().fill(next.color.color).frame(width: 5, height: 5)
                    Text(next.end, style: .relative)
                }
            } else if next.start.timeIntervalSince(now) < 3600 {
                Text(next.start, style: .relative)
            } else {
                Text(next.start, style: .time)
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(NotchStyle.secondary)
        .lineLimit(1)
    }
}

// MARK: - In use, large

/// The song over its own cover, blurred and darkened: the cover, its words,
/// the live bars, the player's buttons and a thin line of where it is.
private struct NotchHomeMusicCard: View {
    @ObservedObject var service: NotchService
    /// Half the home's width: the cover, the words and play or pause.
    var compact = false
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if let playback = music.playback {
            let tint = music.artworkTint?.color ?? NotchModule.music.tint
            let text = FeatureStrings.radialMenu(l10n.language)
            HStack(spacing: 10) {
                Button { service.select(.music) } label: {
                    HStack(spacing: 10) {
                        NotchArtwork(image: music.artwork, size: compact ? 34 : 42, source: playback.track)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(playback.track.title ?? text.mediaNowPlaying)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(NotchStyle.primary)
                                if playback.isPlaying, !compact {
                                    NotchLiveEqualizerBars(isPlaying: true, bars: 4, barWidth: 2, height: 10, tint: tint)
                                }
                            }
                            Text(playback.track.artist ?? playback.track.album ?? "")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.mediaNowPlaying)
                if !compact { transport("backward.fill", .previous, title: text.mediaPrevious, playback: playback) }
                transport(playback.isPlaying ? "pause.fill" : "play.fill", .toggle, title: text.mediaPlayPause, playback: playback, size: 16)
                if !compact { transport("forward.fill", .next, title: text.mediaNext, playback: playback) }
            }
            .padding(.horizontal, 9)
            .frame(maxHeight: .infinity)
            .background {
                ZStack {
                    if let artwork = music.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .blur(radius: 24, opaque: true)
                            .saturation(1.4)
                            .opacity(0.7)
                    }
                    LinearGradient(colors: [tint.opacity(0.35), .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                }
                .allowsHitTesting(false)
            }
            .notchPlatter(cornerRadius: 16)
            .overlay(alignment: .bottom) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    GeometryReader { proxy in
                        let progress = playback.duration > 0 ? playback.position(at: context.date) / playback.duration : 0
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.15))
                            Capsule().fill(.white.opacity(0.85))
                                .frame(width: max(0, proxy.size.width * min(1, progress)))
                        }
                    }
                    .frame(height: 2)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 5)
                .allowsHitTesting(false)
            }
        }
    }

    private func transport(_ symbol: String, _ command: NotchMusicService.Command, title: String,
                           playback: NotchPlayback, size: CGFloat = 13) -> some View {
        Button { _ = music.send(command, context: playback.commandContext) } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(NotchStyle.primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 15))
        .disabled(!music.canPerform(command))
        .accessibilityLabel(title)
    }
}

/// A large card in a colour of its own, a click from its page.
private struct NotchHomeSpotlight<Mark: View, Words: View, Trailing: View>: View {
    let page: NotchModule
    let tint: Color
    let service: NotchService
    @ViewBuilder let mark: () -> Mark
    @ViewBuilder let words: () -> Words
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            Button { service.select(page) } label: {
                HStack(spacing: 10) {
                    mark().frame(width: 42, height: 42)
                    words().lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
        .padding(.horizontal, 9)
        .frame(maxHeight: .infinity)
        .background {
            LinearGradient(colors: [tint.opacity(0.34), tint.opacity(0.05)], startPoint: .leading, endPoint: .trailing)
                .allowsHitTesting(false)
        }
        .notchPlatter(cornerRadius: 16)
    }
}

/// The agent at work: its mark moving, its project and how long this turn
/// has run, with what it has cost so far.
private struct NotchHomeAgentsCard: View {
    let service: NotchService
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let sessions = usage.snapshot.live.sorted { $0.started < $1.started }
        if let session = sessions.first {
            NotchHomeSpotlight(page: .agents, tint: session.provider.tint, service: service) {
                ZStack {
                    Circle().fill(session.provider.tint.opacity(0.2))
                    NotchAgentGlyph(provider: session.provider, size: 20)
                }
            } words: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.provider.displayName + (sessions.count > 1 ? "  +\(sessions.count - 1)" : ""))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NotchStyle.primary)
                    Text(NotchHomeAgentsCard.project(session) ?? NotchModule.agents.title(l10n.language))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
            } trailing: {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(timerInterval: session.started...Date.distantFuture, countsDown: false)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(NotchStyle.primary)
                        .frame(minWidth: 56, alignment: .trailing)
                    if session.cost > 0 {
                        Text(AgentFormat.cost(session.cost))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NotchStyle.secondary)
                    }
                }
                .padding(.trailing, 4)
            }
        }
    }

    /// The project's folder name, not its whole path.
    static func project(_ session: AgentLiveSession) -> String? {
        let name = session.project.contains("/") ? URL(fileURLWithPath: session.project).lastPathComponent : session.project
        return name.isEmpty ? nil : name
    }
}

/// The timer's clock large on a ring that empties as it runs, with its pause.
private struct NotchHomeTimerCard: View {
    let service: NotchService
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let session = timer.session
        let strings = FeatureStrings.notchActivities(l10n.language)
        NotchHomeSpotlight(page: .timer, tint: .orange, service: service) {
            NotchHomeRing(fraction: NotchHomeTimerTile.left(session, now: timer.now), tint: .orange, lineWidth: 4,
                          symbol: session.countsUp ? "stopwatch.fill" : "timer")
        } words: {
            VStack(alignment: .leading, spacing: 0) {
                Text(session.mode == .pomodoro ? strings.phase(session.phase) : strings.timer)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(NotchTimerSupport.clockText(for: session, at: timer.now))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(NotchStyle.primary)
            }
        } trailing: {
            NotchHomePauseButton()
        }
    }
}

/// A download's progress, its name and its share done.
private struct NotchHomeDownloadCard: View {
    let service: NotchService
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let item = downloads.items.first { $0.active && !$0.completed }
        let fraction = item?.fraction
        NotchHomeSpotlight(page: .downloads, tint: .blue, service: service) {
            NotchHomeRing(fraction: fraction ?? 0.15, tint: .blue, lineWidth: 4, symbol: "arrow.down")
        } words: {
            VStack(alignment: .leading, spacing: 1) {
                Text(item?.name ?? NotchModule.downloads.title(l10n.language))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                Text(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? FeatureStrings.notchFiles(l10n.language).inProgress)
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
            }
        } trailing: { EmptyView() }
    }
}

// MARK: - In use, small

/// A tile beside the others: a mark over a reading, a click from its page.
private struct NotchHomeTile<Mark: View>: View {
    let page: NotchModule
    let reading: Text
    let caption: String
    let service: NotchService
    @ViewBuilder let mark: () -> Mark

    var body: some View {
        Button { service.select(page) } label: {
            HStack(spacing: 8) {
                mark().frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 0) {
                    reading
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(NotchStyle.primary)
                    Text(caption)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchStyle.tertiary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchPlatter(cornerRadius: 13)
    }
}

private struct NotchHomeAgentsTile: View {
    let service: NotchService
    @ObservedObject private var usage = AgentUsageService.shared

    var body: some View {
        let sessions = usage.snapshot.live.sorted { $0.started < $1.started }
        if let session = sessions.first {
            NotchHomeTile(page: .agents, reading: Text(timerInterval: session.started...Date.distantFuture, countsDown: false),
                          caption: session.provider.displayName, service: service) {
                NotchAgentGlyph(provider: session.provider, size: 18)
            }
        }
    }
}

private struct NotchHomeTimerTile: View {
    let service: NotchService
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let session = timer.session
        let strings = FeatureStrings.notchActivities(l10n.language)
        NotchHomeTile(page: .timer, reading: Text(NotchTimerSupport.clockText(for: session, at: timer.now)),
                      caption: session.mode == .pomodoro ? strings.phase(session.phase) : strings.timer, service: service) {
            NotchHomeRing(fraction: Self.left(session, now: timer.now), tint: .orange, lineWidth: 3,
                          symbol: session.countsUp ? "stopwatch.fill" : "timer")
        }
    }

    /// What is left of the timer, or a full ring for a stopwatch.
    static func left(_ session: NotchTimerSession, now: TimeInterval) -> CGFloat {
        let reading = session.reading(at: now)
        return session.countsUp || session.duration <= 0 ? 1 : CGFloat(min(1, max(0, reading / session.duration)))
    }
}

private struct NotchHomeDownloadTile: View {
    let service: NotchService
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let fraction = downloads.items.first { $0.active && !$0.completed }?.fraction
        NotchHomeTile(page: .downloads,
                      reading: Text(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "…"),
                      caption: NotchModule.downloads.title(l10n.language), service: service) {
            NotchHomeRing(fraction: fraction ?? 0.15, tint: .blue, lineWidth: 3, symbol: "arrow.down")
        }
    }
}

// MARK: - Parts

/// A ring that fills to `fraction` around its symbol.
private struct NotchHomeRing: View {
    let fraction: CGFloat
    let tint: Color
    let lineWidth: CGFloat
    let symbol: String

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.25), lineWidth: lineWidth)
            Circle().trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: lineWidth > 3 ? 13 : 10, weight: .bold))
                .foregroundStyle(tint)
        }
        .padding(lineWidth / 2)
    }
}

/// The timer's pause, or its resume while paused.
private struct NotchHomePauseButton: View {
    @ObservedObject private var timer = NotchTimerService.shared

    var body: some View {
        let session = timer.session
        Button { timer.pauseOrResume() } label: {
            Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(NotchStyle.primary)
                .frame(width: 32, height: 32)
                .background(.black.opacity(0.25), in: Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 16))
        .opacity(session.completed ? 0 : 1)
    }
}

// MARK: - With nothing running

/// One click to start something: a focus timer, keeping the Mac awake, a
/// screenshot or a note, each shown only where its feature is on.
private struct NotchHomeQuickStart: View {
    let service: NotchService
    /// How many chips fit: two at half the home's width.
    var limit = 4
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var l10n = L10n.shared

    private enum Chip: CaseIterable { case focus, awake, screenshot, note }

    private func offers(_ chip: Chip) -> Bool {
        switch chip {
        case .focus: return service.hubModules.contains(.timer)
        case .awake: return AppFeature.keepAwake.isAvailable
        case .screenshot: return AppFeature.screenshot.isAvailable
        case .note: return AppFeature.scratchpad.isAvailable
        }
    }

    var body: some View {
        let chips = Array(Chip.allCases.filter(offers).prefix(limit))
        HStack(spacing: 8) {
            ForEach(chips, id: \.self) { chip(for: $0) }
        }
        .frame(height: 50)
    }

    @ViewBuilder private func chip(for chip: Chip) -> some View {
        switch chip {
        case .focus:
            let focus = Measurement(value: 25, unit: UnitDuration.minutes)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(l10n.language.formattingLocale()))
            NotchHomeChip(symbol: "timer", title: focus, tint: .orange) {
                NotchTimerService.shared.start(mode: .pomodoro, minutes: 25)
            }
        case .awake:
            NotchHomeChip(symbol: awake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer", title: l10n.s.keepAwakeTitle,
                          tint: .yellow, active: awake.isActive, action: awake.toggle)
        case .screenshot:
            NotchHomeChip(symbol: "camera.viewfinder", title: FeatureStrings.recentCaptures(l10n.language).screenshot,
                          tint: .purple) {
                service.perform { ScreenshotService.shared.capture() }
            }
        case .note:
            NotchHomeChip(symbol: "note.text", title: FeatureStrings.scratchpad(l10n.language).pageTitle,
                          tint: .mint, action: service.openScratchpad)
        }
    }
}

/// A rounded chip: its mark in its colour over a short name. On, it fills
/// with that colour.
private struct NotchHomeChip: View {
    let symbol: String
    let title: String
    let tint: Color
    var active = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(active ? Color.black : tint)
                    .contentTransition(.symbolEffect(.replace))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(active ? Color.black.opacity(0.8) : NotchStyle.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(active ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchPlatter(cornerRadius: 13)
        .animation(reduceMotion ? nil : NotchStyle.Motion.state, value: active)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The Mac's load and memory as they are now, and what the agents have
/// cost today, each a click from its page.
private struct NotchHomeVitalsRow: View {
    let service: NotchService
    /// Half the home's width: the load and memory only.
    var compact = false
    @StateObject private var vitals = NotchHomeVitals()
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let today = usage.snapshot.usage(.today).total
        HStack(spacing: 8) {
            NotchHomeMeter(title: l10n.s.cpuLabel, fraction: vitals.cpu, tint: .green) { service.select(.system) }
            NotchHomeMeter(title: l10n.s.memorySection, fraction: vitals.memory, tint: .cyan) { service.select(.system) }
            if !compact, service.hubModules.contains(.agents), today.cost > 0 || today.requests > 0 {
                Button { service.select(.agents) } label: {
                    HStack(spacing: 7) {
                        NotchAgentGlyph(provider: .claude, size: 15, working: false)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(AgentFormat.cost(today.cost))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(NotchStyle.primary)
                            Text(FeatureStrings.notchAgents(l10n.language).today)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NotchStyle.tertiary)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .notchPlatter(cornerRadius: 13)
            }
        }
        .frame(height: 44)
        .onAppear { vitals.start() }
        .onDisappear { vitals.stop() }
    }
}

/// A reading as a share: its name, its percentage and a bar.
private struct NotchHomeMeter: View {
    let title: String
    let fraction: Double?
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchStyle.tertiary)
                    Spacer(minLength: 2)
                    Text(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(NotchStyle.primary)
                }
                .lineLimit(1)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.opacity(0.2))
                        Capsule().fill(tint)
                            .frame(width: max(4, proxy.size.width * min(1, max(0, fraction ?? 0))))
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchPlatter(cornerRadius: 13)
        .animation(.smooth(duration: 0.6), value: fraction)
        .accessibilityElement(children: .combine)
    }
}

/// CPU load and memory in use, read every two seconds only while Home shows
/// them: two small system calls, nothing kept.
private final class NotchHomeVitals: ObservableObject {
    @Published private(set) var cpu: Double?
    @Published private(set) var memory: Double?
    private var timer: Timer?
    private var previous: (busy: UInt64, total: UInt64)?

    func start() {
        guard timer == nil else { return }
        read()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.read() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        previous = nil
    }

    private func read() {
        if let usage = SystemInfo.memoryUsage(), usage.total > 0 {
            memory = Double(usage.used) / Double(usage.total)
        }
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return }
        let busy = UInt64(info.cpu_ticks.0) + UInt64(info.cpu_ticks.1) + UInt64(info.cpu_ticks.3)
        let total = busy + UInt64(info.cpu_ticks.2)
        defer { previous = (busy, total) }
        guard let previous, total > previous.total else { return }
        cpu = Double(busy - previous.busy) / Double(total - previous.total)
    }
}
