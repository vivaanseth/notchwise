// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import EventKit
import SwiftUI

/// The island's home: widgets placed as on a phone's home screen. Each is
/// one to four columns wide and as tall as the person makes it, filling
/// rows in order; widgets for what can run show only while it does. Edit
/// mode, from the pencil or a right-click, sets them jiggling: drag one to
/// move it, pull its corner to size it, the minus to remove it, a tap to
/// choose what it shows, the plus for the gallery. The island grows to fit.
/// The pages are the island's own row of icons above, so the home repeats none.
struct NotchHomeView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var width: CGFloat = 0
    @State private var dragging: UUID?
    @State private var dragPoint: CGPoint = .zero
    @State private var grab: CGSize = .zero
    /// The widget a drag last traded places with, until it leaves it, so the
    /// two never swap back and forth under a still pointer.
    @State private var lastSwap: UUID?
    @State private var resizing: UUID?
    @State private var resizeFrom: CGRect = .zero

    static let space = "notch.home"

    var body: some View {
        Group {
            if layout.editing, layout.showingGallery {
                NotchHomeGallery(service: service)
            } else if layout.editing, let id = layout.configuring, let item = layout.item(id) {
                NotchHomeWidgetEditor(service: service, item: item)
            } else {
                grid
            }
        }
        .transition(.blurReplace)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: layout.showingGallery)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: layout.configuring)
        // Leaving the home ends editing, as closing a sheet would.
        .onDisappear { layout.endEditing() }
    }

    private var grid: some View {
        let live = liveWidgets
        let shown = layout.items.filter { item in
            offers(item.widget) && (layout.editing || !item.widget.isLive || live.contains(item.widget))
        }
        let placed = NotchHomeLayout.place(shown, width: width)
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !layout.editing || reduceMotion)) { context in
            ZStack(alignment: .topLeading) {
                ForEach(shown) { item in
                    let frame = placed.frames[item.id] ?? .zero
                    cell(item, frame: frame, live: live, time: context.date.timeIntervalSinceReferenceDate)
                }
            }
            .frame(width: max(width, 1), height: placed.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background { Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 } }
        .coordinateSpace(name: Self.space)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: shown)
        .contextMenu {
            Button(layout.editing ? FeatureStrings.notchExtras(l10n.language).done
                   : FeatureStrings.notchExtras(l10n.language).editHome) { layout.editing.toggle() }
        }
    }

    /// The widgets following something that runs now.
    private var liveWidgets: Set<NotchHomeWidget> {
        let running = Set(service.compactActivities)
        var live = Set<NotchHomeWidget>()
        if let playback = music.playback, running.contains(.music) || playback.isPlaying { live.insert(.music) }
        if running.contains(.agents), !usage.snapshot.live.isEmpty { live.insert(.agents) }
        // A pomodoro shows in its own widget when the home has one.
        let pomodoroShown = layout.items.contains { $0.widget == .pomodoro }
        if running.contains(.timer), !(pomodoroShown && timer.session.mode == .pomodoro) { live.insert(.timer) }
        if running.contains(.downloads), downloads.items.contains(where: { $0.active && !$0.completed }) { live.insert(.downloads) }
        return live
    }

    /// Whether the island can show this widget: its page is in the island
    /// and the Mac offers what it shows.
    private func offers(_ widget: NotchHomeWidget) -> Bool {
        (widget.module.map(service.hubModules.contains) ?? true) && widget.isAvailable
    }

    @ViewBuilder private func cell(_ item: NotchHomeItem, frame: CGRect, live: Set<NotchHomeWidget>,
                                   time: TimeInterval) -> some View {
        let lifted = dragging == item.id || resizing == item.id
        let editing = layout.editing
        // A gentle jiggle while editing, each widget out of step with the next.
        let seed = Double(abs(item.id.hashValue % 1000)) / 1000
        let angle = editing && !lifted && !reduceMotion ? sin(time * 13 + seed * 6.28) * 0.7 : 0
        Group {
            if !item.widget.isLive || live.contains(item.widget) {
                NotchHomeWidgetContent(service: service, item: item, size: frame.size)
            } else {
                NotchHomePlaceholder(widget: item.widget, size: frame.size)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .allowsHitTesting(!editing)
        .overlay {
            if editing {
                NotchHomeEditChrome(item: item, lifted: lifted, resize: resize(item, frame: frame))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if editing { layout.configuring = item.id } }
        .gesture(move(item.id, frame: frame), including: editing ? .all : .subviews)
        .rotationEffect(.degrees(angle))
        .scaleEffect(lifted ? 1.03 : 1)
        .shadow(color: .black.opacity(lifted ? 0.35 : 0), radius: lifted ? 10 : 0, y: lifted ? 4 : 0)
        .offset(x: frame.minX, y: frame.minY)
        .offset(dragging == item.id ? CGSize(width: dragPoint.x - grab.width - frame.minX,
                                             height: dragPoint.y - grab.height - frame.minY) : .zero)
        .zIndex(lifted ? 1 : 0)
    }

    private func move(_ id: UUID, frame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if dragging != id {
                    dragging = id
                    grab = CGSize(width: value.startLocation.x - frame.minX, height: value.startLocation.y - frame.minY)
                }
                dragPoint = value.location
                // While editing every widget the island offers is on screen.
                let shown = layout.items.filter { offers($0.widget) }
                let placed = NotchHomeLayout.place(shown, width: width)
                let target = shown.first { $0.id != id && placed.frames[$0.id]?.contains(value.location) == true }?.id
                guard let target else { lastSwap = nil; return }
                guard target != lastSwap else { return }
                lastSwap = target
                withAnimation(reduceMotion ? nil : NotchStyle.Motion.layout) { layout.move(id, to: target) }
            }
            .onEnded { _ in
                withAnimation(reduceMotion ? nil : NotchStyle.Motion.layout) { dragging = nil }
                lastSwap = nil
                layout.save()
            }
    }

    /// The corner handle: its drag sets the width in whole columns and the
    /// height in steps of four points.
    private func resize(_ item: NotchHomeItem, frame: CGRect) -> AnyGesture<DragGesture.Value> {
        AnyGesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if resizing != item.id {
                    resizing = item.id
                    resizeFrom = frame
                }
                let column = NotchHomeLayout.columnWidth(in: width)
                let newWidth = resizeFrom.width + value.translation.width
                let columns = Int(((newWidth + NotchHomeLayout.spacing) / (column + NotchHomeLayout.spacing)).rounded())
                layout.resize(item.id, columns: columns, height: resizeFrom.height + value.translation.height)
            }
            .onEnded { _ in
                resizing = nil
                layout.save()
            })
    }
}

/// A widget drawn at the size it was given, choosing what fits.
struct NotchHomeWidgetContent: View {
    let service: NotchService
    let item: NotchHomeItem
    let size: CGSize

    var body: some View {
        let wide = size.width >= 230
        let narrow = size.width < 130
        switch item.widget {
        case .mix: NotchHomeMixWidget(service: service, pieces: item.pieces, size: size)
        case .clock: NotchHomeSky(compact: size.width < 300, timeOnly: narrow)
        case .music: NotchHomeMusicCard(service: service, compact: size.width < 260)
        case .agents:
            if wide { NotchHomeAgentsCard(service: service) } else { NotchHomeAgentsTile(service: service) }
        case .timer:
            if wide { NotchHomeTimerCard(service: service) } else { NotchHomeTimerTile(service: service) }
        case .downloads:
            if wide { NotchHomeDownloadCard(service: service) } else { NotchHomeDownloadTile(service: service) }
        case .upNext: NotchHomeUpNext(service: service, compact: !wide, rows: max(1, Int((size.height - 8) / 34)))
        case .date: NotchHomeDateWidget(size: size)
        case .worldClock: NotchHomeWorldClockWidget(timeZone: item.timeZone, size: size)
        case .weather: NotchHomeWeatherWidget(size: size)
        case .battery: NotchHomeBatteryWidget(size: size)
        case .aiSpend: NotchHomeSpendWidget(service: service, period: item.period, size: size)
        case .pomodoro: NotchHomePomodoroWidget(service: service, size: size)
        case .shortcuts: NotchHomeShortcutsWidget(service: service, actions: item.actions, size: size)
        case .vitals: NotchHomeVitalsWidget(service: service, metrics: item.metrics, size: size)
        case .disk: NotchHomeDiskWidget(service: service, size: size)
        case .keepAwake: NotchHomeKeepAwakeWidget(size: size)
        case .microphone: NotchHomeMicrophoneWidget(size: size)
        case .focus: NotchHomeFocusWidget(size: size)
        case .volume: NotchHomeVolumeWidget()
        case .clipboard: NotchHomeClipboardWidget(service: service, size: size)
        case .notes: NotchHomeNotesWidget(service: service, size: size)
        }
    }
}

// MARK: - Always there

/// The time of day as a sky: dawn, day, dusk or night, behind a greeting, the
/// clock and the day, with the weather and the battery at the end.
struct NotchHomeSky: View {
    /// Half the home's width: the clock and the day stacked, the battery beside.
    var compact = false
    /// One column: the time and the day alone.
    var timeOnly = false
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
                    .minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if let battery, !timeOnly { NotchHomeBatteryRing(reading: battery) }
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
struct NotchHomeSkyBackdrop: View {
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
struct NotchHomeBatteryRing: View {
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
    /// How many of the day's events fit, one under another.
    var rows = 1
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        // Only a calendar that has been read can say the day is free.
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess, !calendar.loading {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let now = context.date
                let text = FeatureStrings.notchExtras(l10n.language)
                let remaining = calendar.events.filter { event in
                    !event.allDay && event.end > now && (event.start <= now || Calendar.current.isDateInToday(event.start))
                }
                let next = remaining.first
                if rows > 1, remaining.count > 1 {
                    Button { service.select(.calendar) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(text.upNext)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NotchStyle.tertiary)
                            ForEach(remaining.prefix(rows - 1)) { event in
                                HStack(spacing: 8) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(event.color.color)
                                        .frame(width: 3, height: 22)
                                    Text(NotchCalendarStrip.displayTitle(event, untitled: FeatureStrings.notchCalendar(l10n.language).untitled))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(NotchStyle.primary)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    when(event, ongoing: event.start <= now, now: now)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .notchPlatter(cornerRadius: 12)
                } else {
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .notchPlatter(cornerRadius: 12)
                }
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
struct NotchHomeRing: View {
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
struct NotchHomePauseButton: View {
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

