// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import SwiftUI

// MARK: - Parts

extension View {
    /// A widget's card: its colour washed faintly over the island's platter.
    func notchHomeCard(_ tint: Color, padding: CGFloat = 10) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tint.opacity(0.1))
            .notchPlatter(cornerRadius: 14)
    }
}

/// A rounded chip: its mark in its colour over a short name. On, it fills
/// with that colour.
struct NotchHomeChip: View {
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
                    .minimumScaleFactor(0.75)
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

/// A switch as a widget: its mark, its name and whether it is on. Narrow,
/// the mark alone over the name.
struct NotchHomeToggleTile: View {
    let symbol: String
    let title: String
    let tint: Color
    let active: Bool
    let size: CGSize
    let action: () -> Void
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let extras = FeatureStrings.notchExtras(l10n.language)
        Button(action: action) {
            Group {
                if size.width < 130 {
                    VStack(spacing: 6) {
                        icon(size: min(size.height * 0.42, 34))
                        Text(title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NotchStyle.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                } else {
                    HStack(spacing: 10) {
                        icon(size: min(size.height - 18, 34))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(NotchStyle.primary)
                            Text(active ? extras.on : extras.off)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(active ? tint : NotchStyle.tertiary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
            .notchHomeCard(active ? tint : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(active ? extras.on : extras.off)
    }

    private func icon(size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(active ? Color.black : tint)
            .frame(width: size, height: size)
            .background(active ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.16)), in: Circle())
            .contentTransition(.symbolEffect(.replace))
    }
}

/// A reading as a share: its name, its value and a bar.
struct NotchHomeMeter: View {
    let title: String
    let fraction: Double?
    var value: String?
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
                    Text(value ?? fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(NotchStyle.primary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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

/// CPU load and memory in use, read every two seconds only while shown: two
/// small system calls, nothing kept.
final class NotchHomeVitals: ObservableObject {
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

/// The startup disk's free space, read when shown and each minute after.
final class NotchHomeDisk: ObservableObject {
    @Published private(set) var free: Int64?
    @Published private(set) var total: Int64?
    private var timer: Timer?

    var used: Double? {
        guard let free, let total, total > 0 else { return nil }
        return 1 - Double(free) / Double(total)
    }

    func start() {
        guard timer == nil else { return }
        read()
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.read() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func read() {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey,
                                                                             .volumeTotalCapacityKey])
        free = values?.volumeAvailableCapacityForImportantUsage
        total = values?.volumeTotalCapacity.map(Int64.init)
    }
}

// MARK: - Time

/// The day: its weekday in red, its number large and its month.
struct NotchHomeDateWidget: View {
    let size: CGSize
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let locale = l10n.language.formattingLocale()
            let date = context.date
            let weekday = Text(date.formatted(.dateTime.weekday(.wide).locale(locale)).uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.red)
            let day = Text(date.formatted(.dateTime.day().locale(locale)))
                .font(.system(size: min(size.height * 0.5, 40), weight: .semibold, design: .rounded))
                .foregroundStyle(NotchStyle.primary)
            let month = Text(date.formatted(.dateTime.month(.wide).year().locale(locale)))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NotchStyle.secondary)
            Group {
                if size.width >= 170 {
                    HStack(spacing: 12) {
                        day
                        VStack(alignment: .leading, spacing: 2) { weekday; month }
                        Spacer(minLength: 0)
                    }
                } else {
                    VStack(spacing: 0) { weekday; day; if size.height >= 90 { month } }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .notchHomeCard(.red)
        }
    }
}

/// Another city's time, and how far it is from here.
struct NotchHomeWorldClockWidget: View {
    let timeZone: String
    let size: CGSize
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let zone = TimeZone(identifier: timeZone) ?? .current
            let hours = Double(zone.secondsFromGMT(for: context.date) - TimeZone.current.secondsFromGMT(for: context.date)) / 3600
            let offset = hours == 0 ? "±0h" : (hours > 0 ? "+" : "−") + hours.magnitude.formatted(.number.precision(.fractionLength(0...1))) + "h"
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(NotchHomeTimeZones.city(timeZone))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NotchStyle.secondary)
                    Spacer(minLength: 2)
                    if size.width >= 120 {
                        Text(offset)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NotchStyle.tertiary)
                    }
                }
                Text(Self.time(context.date, in: zone, locale: l10n.language.formattingLocale()))
                    .font(.system(size: min(size.height * 0.42, 26), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(NotchStyle.primary)
                    .contentTransition(.numericText())
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .notchHomeCard(.blue)
        }
    }

    static func time(_ date: Date, in zone: TimeZone, locale: Locale) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute().locale(locale)
        style.timeZone = zone
        return date.formatted(style)
    }
}

// MARK: - Around the Mac

/// The weather here: its sign, the temperature and the place.
struct NotchHomeWeatherWidget: View {
    let size: CGSize
    @ObservedObject private var weather = NotchWeatherService.shared

    var body: some View {
        let temperature = weather.displayTemperature() ?? "–"
        let sign = Image(systemName: weather.symbol)
            .symbolRenderingMode(.multicolor)
            .font(.system(size: min(size.height * 0.4, 30)))
        Group {
            if size.width < 130 {
                VStack(spacing: 4) {
                    sign
                    Text(temperature).font(.system(size: 15, weight: .semibold, design: .rounded))
                }
            } else {
                HStack(spacing: 10) {
                    sign
                    VStack(alignment: .leading, spacing: 1) {
                        Text(temperature).font(.system(size: 18, weight: .semibold, design: .rounded))
                        if !weather.locationName.isEmpty {
                            Text(weather.locationName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NotchStyle.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .foregroundStyle(NotchStyle.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .notchHomeCard(.cyan)
    }
}

/// The battery as a ring, its charge and whether it charges.
struct NotchHomeBatteryWidget: View {
    let size: CGSize
    @State private var reading = LockBattery.read()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Group {
                if let reading {
                    if size.width < 130 {
                        NotchHomeBatteryRing(reading: reading)
                            .scaleEffect(min(size.width, size.height) / 52)
                    } else {
                        HStack(spacing: 10) {
                            NotchHomeBatteryRing(reading: reading)
                            Text("\(reading.percent)%")
                                .font(.system(size: 18, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(NotchStyle.primary)
                            if reading.plugged {
                                Image(systemName: "bolt.fill").foregroundStyle(.green)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .notchHomeCard(.green)
            .onChange(of: context.date) { reading = LockBattery.read() }
        }
    }
}

/// What the agents have cost over a day, a week or a month.
struct NotchHomeSpendWidget: View {
    let service: NotchService
    let period: AgentPeriod
    let size: CGSize
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let totals = usage.snapshot.usage(period).total
        Button { service.select(.agents) } label: {
            HStack(spacing: 8) {
                if size.width >= 130 { NotchAgentGlyph(provider: .claude, size: 16, working: false) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(AgentFormat.cost(totals.cost))
                        .font(.system(size: min(size.height * 0.34, 20), weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(NotchStyle.primary)
                    Text(FeatureStrings.notchAgents(l10n.language).period(period))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchStyle.tertiary)
                    if size.height >= 80 {
                        Text(AgentFormat.tokens(totals.tokens.total))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(NotchStyle.secondary)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .notchHomeCard(.orange)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The startup disk's space: a bar of what is used and what is free.
struct NotchHomeDiskWidget: View {
    let service: NotchService
    let size: CGSize
    @StateObject private var disk = NotchHomeDisk()
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let free = disk.free.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
        NotchHomeMeter(title: l10n.s.diskSection, fraction: disk.used,
                       value: free.map { "\($0) \(l10n.s.diskFree.lowercased())" }, tint: .blue) { service.select(.system) }
            .onAppear { disk.start() }
            .onDisappear { disk.stop() }
    }
}

/// The Mac's load, memory, disk and the agents' spend, as chosen.
struct NotchHomeVitalsWidget: View {
    let service: NotchService
    let metrics: [NotchHomeMetric]
    let size: CGSize
    @StateObject private var vitals = NotchHomeVitals()
    @StateObject private var disk = NotchHomeDisk()
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        // One row when they fit side by side, else one under another.
        let perRow = max(1, Int((size.width + 8) / 110))
        let shown = Array(metrics.prefix(max(1, perRow * max(1, Int((size.height + 8) / 44)))))
        let rows = stride(from: 0, to: shown.count, by: perRow).map { Array(shown[$0..<min($0 + perRow, shown.count)]) }
        VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) { ForEach(row) { meter($0) } }
            }
        }
        .onAppear { vitals.start(); if metrics.contains(.disk) { disk.start() } }
        .onDisappear { vitals.stop(); disk.stop() }
    }

    @ViewBuilder private func meter(_ metric: NotchHomeMetric) -> some View {
        switch metric {
        case .cpu:
            NotchHomeMeter(title: metric.title(l10n.language), fraction: vitals.cpu, tint: .green) { service.select(.system) }
        case .memory:
            NotchHomeMeter(title: metric.title(l10n.language), fraction: vitals.memory, tint: .cyan) { service.select(.system) }
        case .disk:
            NotchHomeMeter(title: metric.title(l10n.language), fraction: disk.used, tint: .blue) { service.select(.system) }
        case .aiSpend:
            NotchHomeMeter(title: FeatureStrings.notchAgents(l10n.language).today, fraction: nil,
                           value: AgentFormat.cost(usage.snapshot.usage(.today).total.cost), tint: .orange) {
                service.select(.agents)
            }
        }
    }
}

// MARK: - Doing

/// A pomodoro: its focus and breaks one click away, then the running one's
/// ring, phase and time, with pause, skip and stop.
struct NotchHomePomodoroWidget: View {
    let service: NotchService
    let size: CGSize
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let session = timer.session
        let strings = FeatureStrings.notchActivities(l10n.language)
        if session.hasSession && session.mode == .pomodoro {
            running(session, strings: strings)
        } else {
            idle(strings: strings)
        }
    }

    private func running(_ session: NotchTimerSession, strings: NotchActivityStrings) -> some View {
        let reading = session.reading(at: timer.now)
        let left = session.duration <= 0 ? 1 : CGFloat(min(1, max(0, reading / session.duration)))
        return HStack(spacing: 10) {
            NotchHomeRing(fraction: left, tint: .orange, lineWidth: 4, symbol: "timer")
                .frame(width: min(size.height - 16, 44), height: min(size.height - 16, 44))
            VStack(alignment: .leading, spacing: 0) {
                Text(strings.phase(session.phase))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.secondary)
                Text(NotchTimerSupport.clockText(for: session, at: timer.now))
                    .font(.system(size: min(size.height * 0.36, 22), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(NotchStyle.primary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if size.width >= 200 {
                control(session.isPaused ? "play.fill" : "pause.fill") { timer.pauseOrResume() }
                if session.canStartNext { control("forward.end.fill") { timer.startNext() } }
                control("stop.fill") { timer.cancel() }
            } else {
                control(session.isPaused ? "play.fill" : "pause.fill") { timer.pauseOrResume() }
            }
        }
        .notchHomeCard(.orange)
    }

    private func idle(strings: NotchActivityStrings) -> some View {
        let configuration = NotchPomodoroConfiguration.load()
        let locale = l10n.language.formattingLocale()
        func minutes(_ value: Int) -> String {
            Measurement(value: Double(value), unit: UnitDuration.minutes)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale))
        }
        return HStack(spacing: 8) {
            preset(strings.focus, minutes(configuration.focusMinutes), symbol: "brain.head.profile", tint: .orange) {
                NotchTimerService.shared.start(mode: .pomodoro, minutes: configuration.focusMinutes)
            }
            if size.width >= 200 {
                preset(strings.shortBreak, minutes(configuration.shortBreakMinutes), symbol: "cup.and.saucer", tint: .green) {
                    NotchTimerService.shared.start(mode: .timer, minutes: configuration.shortBreakMinutes)
                }
            }
            if size.width >= 290 {
                preset(strings.longBreak, minutes(configuration.longBreakMinutes), symbol: "sofa", tint: .teal) {
                    NotchTimerService.shared.start(mode: .timer, minutes: configuration.longBreakMinutes)
                }
            }
        }
    }

    private func preset(_ title: String, _ length: String, symbol: String, tint: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                if size.height >= 60 {
                    Text(length)
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(NotchStyle.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchPlatter(cornerRadius: 13)
        .help("\(title) · \(length)")
    }

    private func control(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(NotchStyle.primary)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.25), in: Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 15))
    }
}

/// The shortcuts chosen for this widget, as many as fit.
struct NotchHomeShortcutsWidget: View {
    let service: NotchService
    let actions: [NotchHomeAction]
    let size: CGSize
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var mic = MicMuteService.shared
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let offered = actions.filter { $0.isAvailable(service) }
        let perRow = max(1, Int((size.width + 8) / 78))
        let rowCount = max(1, Int((size.height + 8) / 48))
        let shown = Array(offered.prefix(perRow * rowCount))
        let rows = stride(from: 0, to: shown.count, by: perRow).map { Array(shown[$0..<min($0 + perRow, shown.count)]) }
        VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row) { chip($0) }
                    // A short last row keeps its chips the width of the others.
                    if row.count < perRow, rows.count > 1 {
                        ForEach(0..<(perRow - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                    }
                }
            }
        }
    }

    private func chip(_ action: NotchHomeAction) -> some View {
        let active: Bool = switch action {
        case .keepAwake: awake.isActive
        case .microphone: mic.isMuted
        case .recording: recorder.isRecording
        default: false
        }
        return NotchHomeChip(symbol: active && action == .keepAwake ? "cup.and.saucer.fill" : action.symbol,
                             title: action.title(l10n.language), tint: action.tint, active: active) { run(action) }
    }

    private func run(_ action: NotchHomeAction) {
        let timer = NotchTimerService.shared
        switch action {
        case .pomodoro: timer.start(mode: .pomodoro, minutes: NotchPomodoroConfiguration.load().focusMinutes)
        case .stopwatch: timer.start(mode: .stopwatch, minutes: 0)
        case .timer5, .timer10, .timer15, .timer30, .timer60: timer.start(mode: .timer, minutes: action.minutes ?? 5)
        case .keepAwake: awake.toggle()
        case .screenshot: service.perform { ScreenshotService.shared.capture() }
        case .recording: service.perform { ScreenRecorderService.shared.toggle() }
        case .notes: service.openScratchpad()
        case .microphone: mic.toggle()
        case .commandBar: service.perform { CommandBarService.shared.show() }
        }
    }
}

/// Keeping the Mac awake, on or off.
struct NotchHomeKeepAwakeWidget: View {
    let size: CGSize
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchHomeToggleTile(symbol: awake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer", title: l10n.s.keepAwakeTitle,
                            tint: .yellow, active: awake.isActive, size: size, action: awake.toggle)
    }
}

/// The microphone, muted or not.
struct NotchHomeMicrophoneWidget: View {
    let size: CGSize
    @ObservedObject private var mic = MicMuteService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        NotchHomeToggleTile(symbol: mic.isMuted ? "mic.slash.fill" : "mic.fill",
                            title: mic.isMuted ? l10n.s.micUnmuteName : l10n.s.micMuteName,
                            tint: .red, active: mic.isMuted, size: size, action: mic.toggle)
    }
}

/// The Focus on now, or that none is.
struct NotchHomeFocusWidget: View {
    let size: CGSize
    @ObservedObject private var focus = NotchFocusService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let extras = FeatureStrings.notchExtras(l10n.language)
        HStack(spacing: 8) {
            Image(systemName: focus.isFocused ? focus.symbol : "moon")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(focus.isFocused ? Color.indigo : NotchStyle.tertiary)
            if size.width >= 110 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(extras.focus)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchStyle.tertiary)
                    Text(focus.isFocused ? focus.modeName : extras.off)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NotchStyle.primary)
                }
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .notchHomeCard(focus.isFocused ? .indigo : .clear)
        .onAppear { focus.setNeeded(true, by: "notch.home.focus") }
        .onDisappear { focus.setNeeded(false, by: "notch.home.focus") }
    }
}

/// The system volume: the island's own mute, level and output.
struct NotchHomeVolumeWidget: View {
    var body: some View {
        NotchAudioControls()
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchPlatter(cornerRadius: 14)
    }
}

// MARK: - Things kept

/// The last things copied, newest first; a click copies one again.
struct NotchHomeClipboardWidget: View {
    let service: NotchService
    let size: CGSize
    @ObservedObject private var clipboard = ClipboardHistoryService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let count = max(1, Int((size.height - 12) / 26))
        let entries = Array(clipboard.entries.prefix(count))
        VStack(alignment: .leading, spacing: 4) {
            if entries.isEmpty {
                Label(FeatureStrings.notchExtras(l10n.language).nothingCopied, systemImage: "doc.on.clipboard")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(entries) { entry in
                    Button { clipboard.copy(entry) { _ in } } label: {
                        Text(entry.preview)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NotchStyle.primary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(NotchStyle.control, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .notchHomeCard(.teal, padding: 6)
    }
}

/// The first note's words; a click opens the notes.
struct NotchHomeNotesWidget: View {
    let service: NotchService
    let size: CGSize
    @ObservedObject private var notes = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = notes.pads.first?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        Button { service.openScratchpad() } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(FeatureStrings.scratchpad(l10n.language).pageTitle, systemImage: "note.text")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.mint)
                Text(text.isEmpty ? FeatureStrings.notchExtras(l10n.language).emptyNote : text)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(text.isEmpty ? NotchStyle.tertiary : NotchStyle.primary)
                    .lineLimit(max(1, Int((size.height - 34) / 14)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .notchHomeCard(.mint)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
