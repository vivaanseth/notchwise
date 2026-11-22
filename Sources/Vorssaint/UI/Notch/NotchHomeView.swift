// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The island's home. Always there: a glance at the time, the weather and the
/// battery, and a dock of every page. Between them, only what is in use: the
/// song as it plays, the timer as it runs, the agents at work, a download
/// and the next event, each in a card of its own kind, a click from its page.
struct NotchHomeView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spacing: CGFloat = 8

    /// The small cards, those in use, the first two in this order.
    private enum Card: Hashable { case timer, agents, downloads, calendar }

    var body: some View {
        let running = Set(service.compactActivities)
        let playing = running.contains(.music) || music.playback?.isPlaying == true
        let cards = Array(([Card.timer, .agents, .downloads, .calendar] as [Card]).filter { card in
            switch card {
            case .timer: return running.contains(.timer)
            case .agents: return running.contains(.agents)
            case .downloads: return running.contains(.downloads)
            case .calendar: return running.contains(.calendar) || calendar.countdown?.isShown(at: Date()) == true
            }
        }.prefix(2))
        VStack(spacing: Self.spacing) {
            NotchHomeGlance()
            if playing, music.playback != nil {
                NotchHomeMusicCard(service: service)
                    .transition(.blurReplace)
            }
            if !cards.isEmpty {
                HStack(spacing: Self.spacing) {
                    ForEach(cards, id: \.self) { card in
                        smallCard(card).transition(.blurReplace)
                    }
                }
                .frame(height: 52)
            }
            NotchHomeDock(service: service, running: running)
        }
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: playing)
        .animation(reduceMotion ? nil : NotchStyle.Motion.layout, value: cards)
    }

    @ViewBuilder private func smallCard(_ card: Card) -> some View {
        switch card {
        case .timer: NotchHomeTimerCard(service: service)
        case .agents: NotchHomeAgentsCard(service: service)
        case .downloads: NotchHomeDownloadCard(service: service)
        case .calendar: NotchHomeCalendarCard(service: service)
        }
    }
}

// MARK: - Always there

/// The time large, the day beside it, and the weather and the battery at the end.
private struct NotchHomeGlance: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var weather = NotchWeatherService.shared
    @State private var battery = LockBattery.read()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let locale = l10n.language.formattingLocale()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(context.date.formatted(.dateTime.hour().minute().locale(locale)))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(NotchStyle.primary)
                Text(context.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale)))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NotchStyle.secondary)
                Spacer(minLength: 6)
                if weather.isEnabled, let temperature = weather.displayTemperature() {
                    Label(temperature, systemImage: weather.symbol)
                        .symbolRenderingMode(.multicolor)
                }
                if let battery {
                    Label("\(battery.percent)%", systemImage: battery.plugged ? "bolt.fill" : Self.batterySymbol(battery.percent))
                        .foregroundStyle(battery.percent <= 20 && !battery.plugged ? Color.red : NotchStyle.secondary)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .labelStyle(NotchHomeCompactLabel())
            .foregroundStyle(NotchStyle.secondary)
            .lineLimit(1)
            .onAppear { battery = LockBattery.read() }
            .onChange(of: context.date) { battery = LockBattery.read() }
        }
        .frame(height: 30)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    static func batterySymbol(_ level: Int) -> String {
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

private struct NotchHomeCompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}

/// Every page as its mark in its colour, in a row that scrolls. A page that
/// runs now has a dot in its colour under its mark.
private struct NotchHomeDock: View {
    @ObservedObject var service: NotchService
    let running: Set<NotchCompactActivity>
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(service.hubModules) { page in
                    let live = running.contains { $0.module == page }
                    Button { service.select(page) } label: {
                        NotchIconChip(symbol: page.symbol, tint: page.tint, glyph: page.settingsGlyph, size: 28)
                            .frame(width: 36, height: 34)
                            .overlay(alignment: .bottom) {
                                Circle().fill(live ? page.tint : .clear).frame(width: 4, height: 4).offset(y: 3)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 9))
                    .help(page.title(l10n.language))
                    .accessibilityLabel(page.title(l10n.language))
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(height: 40)
        .padding(.horizontal, 2)
        .notchPlatter(cornerRadius: 14)
    }
}

// MARK: - In use

/// The song, on a card tinted from its cover: the cover, its words, the
/// player's buttons and a thin line of where it is.
private struct NotchHomeMusicCard: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if let playback = music.playback {
            let tint = music.artworkTint?.color ?? NotchModule.music.tint
            let text = FeatureStrings.radialMenu(l10n.language)
            HStack(spacing: 10) {
                Button { service.select(.music) } label: {
                    HStack(spacing: 10) {
                        NotchArtwork(image: music.artwork, size: 38, source: playback.track)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(playback.track.title ?? text.mediaNowPlaying)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(NotchStyle.primary)
                            Text(playback.track.artist ?? playback.track.album ?? "")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(NotchStyle.secondary)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.mediaNowPlaying)
                transport("backward.fill", .previous, title: text.mediaPrevious, playback: playback)
                transport(playback.isPlaying ? "pause.fill" : "play.fill", .toggle, title: text.mediaPlayPause, playback: playback, size: 16)
                transport("forward.fill", .next, title: text.mediaNext, playback: playback)
            }
            .padding(.horizontal, 8)
            .frame(height: 52)
            .background {
                LinearGradient(colors: [tint.opacity(0.32), tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .notchPlatter(cornerRadius: 14)
            .overlay(alignment: .bottom) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    GeometryReader { proxy in
                        let progress = playback.duration > 0 ? playback.position(at: context.date) / playback.duration : 0
                        Capsule().fill(tint.opacity(0.9))
                            .frame(width: max(0, proxy.size.width * min(1, progress)), height: 2)
                    }
                    .frame(height: 2)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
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

/// A small card: a mark, a line and a reading, a click from its page.
private struct NotchHomeSmallCard<Mark: View, Trailing: View>: View {
    let page: NotchModule
    let title: String
    let reading: String
    let service: NotchService
    @ViewBuilder let mark: () -> Mark
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            Button { service.select(page) } label: {
                HStack(spacing: 8) {
                    mark()
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NotchStyle.secondary)
                        Text(reading)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NotchStyle.primary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notchPlatter(cornerRadius: 14)
    }
}

/// The timer's clock on a ring that empties as it runs, with its pause.
private struct NotchHomeTimerCard: View {
    let service: NotchService
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let session = timer.session
        let strings = FeatureStrings.notchActivities(l10n.language)
        let reading = session.reading(at: timer.now)
        let left = session.countsUp || session.duration <= 0 ? 1 : min(1, max(0, reading / session.duration))
        NotchHomeSmallCard(page: .timer, title: session.mode == .pomodoro ? strings.phase(session.phase) : strings.timer,
                           reading: NotchTimerSupport.clockText(for: session, at: timer.now), service: service) {
            ZStack {
                Circle().stroke(Color.orange.opacity(0.25), lineWidth: 3)
                Circle().trim(from: 0, to: left)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: session.countsUp ? "stopwatch.fill" : "timer")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.orange)
            }
            .frame(width: 26, height: 26)
        } trailing: {
            Button { timer.pauseOrResume() } label: {
                Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(NotchStyle.primary)
                    .frame(width: 24, height: 24)
                    .background(NotchStyle.control, in: Circle())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 12))
            .opacity(session.completed ? 0 : 1)
        }
    }
}

/// The agents at work, by their marks.
private struct NotchHomeAgentsCard: View {
    let service: NotchService
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let working = AgentProvider.allCases.filter { provider in usage.snapshot.live.contains { $0.provider == provider } }
        NotchHomeSmallCard(page: .agents, title: NotchModule.agents.title(l10n.language),
                           reading: working.map(\.displayName).joined(separator: " · "), service: service) {
            HStack(spacing: -4) {
                ForEach(working) { NotchAgentGlyph(provider: $0, size: 18) }
            }
            .frame(minWidth: 26)
        } trailing: { EmptyView() }
    }
}

/// A download's progress, without its name taking the card.
private struct NotchHomeDownloadCard: View {
    let service: NotchService
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let item = downloads.items.first { $0.active && !$0.completed }
        let fraction = item?.fraction
        NotchHomeSmallCard(page: .downloads, title: item?.name ?? NotchModule.downloads.title(l10n.language),
                           reading: fraction.map { "\(Int(($0 * 100).rounded()))%" }
                            ?? FeatureStrings.notchFiles(l10n.language).inProgress, service: service) {
            ZStack {
                Circle().stroke(Color.blue.opacity(0.25), lineWidth: 3)
                Circle().trim(from: 0, to: fraction ?? 0.15)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "arrow.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.blue)
            }
            .frame(width: 26, height: 26)
        } trailing: { EmptyView() }
    }
}

/// The next event: its calendar's colour, its title and how long until it.
private struct NotchHomeCalendarCard: View {
    let service: NotchService
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let countdown = calendar.countdown {
                let text = FeatureStrings.notchCalendar(l10n.language)
                NotchHomeSmallCard(page: .calendar, title: NotchCalendarStrip.displayTitle(countdown.event, untitled: text.untitled),
                                   reading: NotchCalendarSupport.countdownText(until: countdown.target, now: context.date),
                                   service: service) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(countdown.event.color.color)
                        .frame(width: 4, height: 28)
                } trailing: { EmptyView() }
            }
        }
    }
}
