// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchLyricsView: View {
    let playback: NotchPlayback
    @ObservedObject private var service = NotchLyricsService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchLyricsOnline) private var online = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var text: NotchMusicExtrasStrings { FeatureStrings.notchMusicExtras(l10n.language) }

    // The verses sit on the island itself, as a player's own lyrics do, and
    // a song without them says so like the island's other empty pages.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let lyrics = service.lyrics {
                if lyrics.instrumental {
                    NotchEmptyView(symbol: "music.note", message: text.instrumental) {
                        NotchPillButton(title: text.importLyrics, action: service.importLyrics)
                    }
                } else if !lyrics.lines.isEmpty, playback.hasPosition {
                    synced(lyrics)
                    // Importing is a one-off; it shares the timing row as an
                    // icon instead of a row of its own under the verses.
                    HStack(spacing: 10) {
                        importButton
                        Text(text.offset).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        // Hit the whole timing row height, not just the thin symbol.
                        Button { service.adjustOffset(by: -0.25) } label: {
                            Image(systemName: "minus")
                                .frame(width: 24, height: 18)
                                .contentShape(Rectangle())
                        }
                            .help(text.earlier).accessibilityLabel(text.earlier)
                        Button { service.resetOffset() } label: {
                            Text(service.offset, format: .number.sign(strategy: .always()).precision(.fractionLength(2)))
                                .monospacedDigit().frame(minWidth: 44)
                        }.help(text.reset).accessibilityLabel(text.reset)
                        Button { service.adjustOffset(by: 0.25) } label: {
                            Image(systemName: "plus")
                                .frame(width: 24, height: 18)
                                .contentShape(Rectangle())
                        }
                            .help(text.later).accessibilityLabel(text.later)
                    }
                    .font(.caption).buttonStyle(.borderless)
                } else {
                    if !playback.hasPosition { Text(text.noPosition).font(.caption).foregroundStyle(.secondary) }
                    ScrollView(.vertical, showsIndicators: false) {
                        Text(lyrics.plain.isEmpty ? lyrics.lines.map(\.text).joined(separator: "\n") : lyrics.plain)
                            .font(.system(size: 15, weight: .medium)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .notchScrollEdgeFade()
                    Button { service.importLyrics() } label: { Label(text.importLyrics, systemImage: "doc.badge.plus") }
                        .buttonStyle(.borderless).font(.caption).foregroundStyle(.secondary)
                }
            } else if service.state == .loading {
                // A slow lookup leaves importing within reach while it waits.
                VStack(spacing: 12) {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(text.loading) }
                        .font(.callout).foregroundStyle(.secondary)
                    NotchPillButton(title: text.importLyrics, action: service.importLyrics)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                NotchEmptyView(symbol: service.state == .failed ? "exclamationmark.triangle" : "quote.bubble",
                               message: emptyMessage) {
                    // A short island keeps importing as a glyph beside the
                    // next step rather than cutting either name short.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            nextStep
                            NotchPillButton(title: text.importLyrics, action: service.importLyrics)
                        }
                        HStack(spacing: 8) {
                            nextStep
                            NotchIconButton(symbol: "doc.badge.plus", title: text.importLyrics, action: service.importLyrics)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: online) { update() }
    }

    private func update() { service.update(playback: playback, visible: true) }

    /// An import that read no timed lines fails even with online lookup off,
    /// so the failure stays above the disclosure the next step needs.
    private var emptyMessage: String {
        let reason: String? = service.state == .failed ? text.failed : online ? text.unavailable : nil
        return [reason, online ? nil : text.onlineHint].compactMap { $0 }.joined(separator: "\n")
    }

    @ViewBuilder private var nextStep: some View {
        if online {
            NotchPillButton(title: text.retry, prominent: true, action: service.retry)
        } else {
            NotchPillButton(title: text.online, prominent: true) { online = true }
        }
    }

    private var importButton: some View {
        // A file being added, not the usual download arrow, which reads as saving.
        Button { service.importLyrics() } label: { Image(systemName: "doc.badge.plus") }
            .buttonStyle(.borderless)
            .help(text.importLyrics)
            .accessibilityLabel(text.importLyrics)
    }

    private func synced(_ lyrics: NotchLyrics) -> some View {
        // Each verse arrives a moment early, so its move has landed as it is
        // sung, on Spotify's own reading of the song where it has one; a ♪
        // stands in while the music plays with no one singing.
        let offset = service.offset - NotchLyricTiming.lead - NotchSpotifyClock.shared.seconds(for: playback)
        let shown = NotchLyrics(lines: NotchLyricTiming.withInterludes(lyrics.lines, duration: playback.duration),
                                plain: lyrics.plain, instrumental: lyrics.instrumental)
        return TimelineView(.explicit(shown.changeDates(for: playback, offset: offset, from: .now))) { context in
            NotchSyncedLyricsColumn(lines: shown.lines,
                                    active: shown.activeIndex(at: playback.position(at: context.date), offset: offset),
                                    waiting: text.waiting)
        }
        .onAppear { NotchSpotifyClock.shared.setNeeded(true) }
        .onDisappear { NotchSpotifyClock.shared.setNeeded(false) }
    }
}

/// The verses as one column that glides so the sung line sits a little above
/// the middle. Every line is laid out once, at one size, and measured, so a
/// change of line moves the column and nothing else: no row is built late,
/// rewrapped or swapped, which a scrolling list did as it jumped to a line.
private struct NotchSyncedLyricsColumn: View {
    let lines: [NotchLyricLine]
    let active: Int?
    let waiting: String
    @State private var heights: [Int: CGFloat] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let spacing: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let current = active ?? 0
            let estimate: CGFloat = 22
            let before = (0..<min(current, lines.count)).reduce(CGFloat(0)) { $0 + (heights[$1] ?? estimate) + Self.spacing }
            let anchor = proxy.size.height * 0.4
            let offset = active == nil ? 6 : anchor - before - (heights[current] ?? estimate) / 2
            VStack(alignment: .leading, spacing: Self.spacing) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(line.text.isEmpty ? "♪" : line.text)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white.opacity(index == active ? 1 : index < current ? 0.28 : 0.38))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[index] = $0 }
                }
            }
            .frame(width: proxy.size.width, alignment: .leading)
            .offset(y: offset)
            .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86), value: active)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            // Shown once the lines are measured, so it never opens on a guess.
            .opacity(heights.count >= min(lines.count, 1) ? 1 : 0)
            .overlay(alignment: .topLeading) {
                if active == nil {
                    Text(waiting).font(.caption).foregroundStyle(.secondary).transition(.opacity)
                }
            }
        }
        // Lines fade out toward both edges as they come and go.
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                     .init(color: .black, location: 0.84), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}
