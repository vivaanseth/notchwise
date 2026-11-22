// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The island's home: what is running now, a click from its page, and every
/// page of the island as a tile. It does the one job a home has, getting
/// somewhere, and leaves each page to do its own.
struct NotchHomeView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var usage = AgentUsageService.shared
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared

    private static let tileHeight: CGFloat = 58
    private static let spacing: CGFloat = 8
    private static let nowHeight: CGFloat = 46

    private var small: Bool { service.geometry.layout == .small }
    private var columns: Int { small ? 5 : 6 }
    /// Rows shown before the grid scrolls: the small island keeps to two.
    private var visibleRows: Int { small ? 2 : 3 }

    var body: some View {
        let pages = service.hubModules
        let running = service.compactActivities
        let now = service.compactActivity ?? running.first
        let rows = Int(ceil(Double(pages.count) / Double(columns)))
        let shown = min(rows, visibleRows)
        let gridHeight = CGFloat(shown) * Self.tileHeight + CGFloat(max(0, shown - 1)) * Self.spacing
        VStack(spacing: 10) {
            if let now {
                nowCard(now)
                    .frame(height: Self.nowHeight)
                    .transition(.opacity)
            }
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: columns),
                          spacing: Self.spacing) {
                    ForEach(pages) { page in
                        tile(page, running: running.contains { $0.module == page })
                    }
                }
            }
            .scrollDisabled(rows <= visibleRows)
            .frame(height: gridHeight)
        }
        .animation(NotchStyle.Motion.layout, value: now)
    }

    // MARK: Now

    /// The running thing, read at a glance: its page's mark, what it is and
    /// where it stands. A click goes to its page.
    private func nowCard(_ activity: NotchCompactActivity) -> some View {
        let module = activity.module
        return Button { service.select(module) } label: {
            HStack(spacing: 10) {
                if activity == .music, music.playback != nil {
                    NotchArtwork(image: music.artwork, size: 30, source: music.playback?.track)
                } else {
                    NotchIconChip(symbol: activity.symbol, tint: module.tint, glyph: module.settingsGlyph, size: 30)
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let reading = detail(activity, at: context.date)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(reading.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NotchStyle.primary)
                        if let subtitle = reading.subtitle {
                            Text(subtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(module.tint)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.tertiary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchPlatter(cornerRadius: NotchStyle.Radius.card - 4)
            .contentShape(RoundedRectangle(cornerRadius: NotchStyle.Radius.card - 4, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: NotchStyle.Radius.card - 4))
        .accessibilityLabel(activity.title(l10n.language))
    }

    /// What the running thing says: its name, and its reading where it has one.
    private func detail(_ activity: NotchCompactActivity, at date: Date) -> (title: String, subtitle: String?) {
        let language = l10n.language
        switch activity {
        case .timer:
            let session = timer.session
            let strings = FeatureStrings.notchActivities(language)
            let clock = NotchTimerSupport.clockText(for: session, at: timer.now)
            return (session.mode == .pomodoro ? strings.phase(session.phase) : strings.timer,
                    session.isPaused ? "\(clock) · ⏸" : clock)
        case .music:
            guard let track = music.playback?.track else { return (activity.title(language), nil) }
            return (track.title ?? activity.title(language), track.artist ?? track.album)
        case .agents:
            let working = AgentProvider.allCases.filter { provider in usage.snapshot.live.contains { $0.provider == provider } }
            return (activity.title(language),
                    working.isEmpty ? nil : working.map(\.displayName).joined(separator: " · ")
                        + " · " + FeatureStrings.notchLockScreen(language).working)
        case .downloads:
            guard let item = downloads.items.first(where: { $0.active && !$0.completed }) else {
                return (activity.title(language), nil)
            }
            return (item.name, item.fraction.map { "\(Int(($0 * 100).rounded()))%" })
        case .calendar:
            guard let countdown = calendar.countdown else { return (activity.title(language), nil) }
            let text = FeatureStrings.notchCalendar(language)
            return (NotchCalendarStrip.displayTitle(countdown.event, untitled: text.untitled),
                    NotchCalendarSupport.countdownText(until: countdown.target, now: date))
        default:
            return (activity.title(language), nil)
        }
    }

    // MARK: Pages

    /// A page as Settings draws its panes: its mark in its colour and its
    /// name. One that runs now carries a dot in its colour.
    private func tile(_ page: NotchModule, running: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: NotchStyle.Radius.tile, style: .continuous)
        return Button { service.select(page) } label: {
            VStack(spacing: 5) {
                NotchIconChip(symbol: page.symbol, tint: page.tint, glyph: page.settingsGlyph, size: 26)
                Text(page.title(l10n.language))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: Self.tileHeight)
            .background(NotchStyle.platter, in: shape)
            .overlay(alignment: .topTrailing) {
                if running {
                    Circle().fill(page.tint).frame(width: 6, height: 6).padding(6)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: NotchStyle.Radius.tile))
        .help(page.title(l10n.language))
        .accessibilityLabel(page.title(l10n.language))
    }
}
