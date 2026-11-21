// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Feedback keeps the central camera area clear on physical and simulated notches.
struct NotchNoticeView: View {
    let notice: NotchNotice
    let geometry: NotchGeometry
    /// The window's own layer shows the companion stepping in from its rest
    /// and out again, and the notice leaves its own out meanwhile.
    var hidesMascot = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wings: NotchNoticeWings { notice.wings(in: geometry) }
    private var tint: Color {
        switch notice.event {
        // A warning reads as one in any agent's color; other AI notices wear it.
        case .agents: return notice.symbol.hasPrefix("exclamationmark") ? .orange : notice.agent?.tint ?? .white
        // The timer's notice keeps the orange its strip and page wear.
        case .timer: return .orange
        case .focus: return notice.isOn ? Self.focusPurple : Color(white: 0.55)
        case .battery:
            if notice.symbol == NotchNotice.lowBatterySymbol { return Self.batteryRed }
            return notice.symbol == "bolt.fill" ? Self.batteryGreen : .white
        default: return .white
        }
    }
    /// The words of a timer's notice share its orange too, as a Focus's
    /// its colour and a low battery's its red.
    private var textTint: Color {
        switch notice.event {
        case .timer, .focus: return tint
        case .battery: return notice.symbol == NotchNotice.lowBatterySymbol ? Self.batteryRed : .white
        default: return .white
        }
    }
    static let batteryGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let batteryRed = Color(red: 1, green: 0.27, blue: 0.23)
    static let focusPurple = Color(red: 0.49, green: 0.48, blue: 1)
    /// With the companion on, it stands in for the symbol, and reacts unless
    /// its reactions are off.
    private var companionReaction: NotchMascotReaction? {
        NotchMascotSupport.isEnabled() ? notice.mascot : nil
    }

    var body: some View {
        HStack(spacing: 0) {
            leading
                .padding(.leading, notice.inset(wing: wings.leading))
                .padding(.trailing, notice.cameraGap)
                .frame(width: wings.leading, height: geometry.stripHeight)
                .clipped()
            Color.clear.frame(width: geometry.noticeCameraGap)
            trailing
                .padding(.trailing, notice.inset(wing: wings.trailing))
                .padding(.leading, notice.cameraGap)
                .frame(width: wings.trailing, height: geometry.stripHeight)
                .clipped()
        }
        .foregroundStyle(.white)
        .frame(height: geometry.stripHeight)
        // Each side is as wide as what it shows, so the island reaches
        // further toward the wider one and the camera's gap stays over it.
        .offset(x: (wings.trailing - wings.leading) / 2)
        // A new reading that needs another width, as a level passing 99%,
        // moves its mark and meter with the island's steady ease, not ahead of it.
        // Keyed on the notice's own widths, so a display change does not ease it.
        .animation(reduceMotion ? nil : .spring(duration: NotchMotion.steadyWidth.duration, bounce: 0),
                   value: notice.preferredWings)
        .transaction { $0.disablesAnimations = false }
        // Another kind of notice is drawn anew at its place, as the island
        // springs to it, rather than easing out of the last one's layout.
        .id(notice.event)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityText)
    }

    @ViewBuilder private var leading: some View {
        if let content = notice.notification {
            HStack(spacing: NotchNotificationBannerLayout.spacing) {
                NotchNotificationAppIcon(app: content.app, size: min(NotchNotificationBannerLayout.iconSize, geometry.stripHeight - 4))
                Text(content.compactTitle)
                    .font(Font(NotchNotificationBannerLayout.titleFont as CTFont))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(spacing: 8) {
                Group {
                    // A notice about the agent itself wears its mark, and a
                    // warning keeps a symbol that says what happened.
                    if let reaction = companionReaction {
                        let size = NotchMascotSupport.noticeSize
                        NotchMascotView(look: NotchMascotSupport.look(), mood: NotchService.shared.mascotRestingMood,
                                        size: size, reaction: NotchMascotSupport.reacts() ? reaction : nil)
                            .frame(width: size, height: size)
                            // Half a point low, on the line it rests on beside
                            // the camera, so it steps in and out with no jump.
                            .offset(y: 0.5)
                            // One notice in place of another plays its own reaction,
                            // swapped at once: two of it crossfading in one place dimmed it.
                            .id("\(notice.event)|\(notice.title)|\(notice.detail)|\(reaction.rawValue)")
                            .transition(.identity)
                            .opacity(hidesMascot ? 0 : 1)
                            .animation(nil, value: hidesMascot)
                    } else if notice.event == .agents, let agent = notice.agent, notice.symbol == agent.symbol {
                        NotchAgentMark(provider: agent, size: 13)
                    } else if notice.event == .track {
                        NotchTrackArtwork(size: min(18, geometry.stripHeight - 6))
                    } else {
                        Image(systemName: notice.symbol)
                            .font(.system(size: notice.event == .battery ? 12 : 14, weight: notice.event == .battery ? .bold : .medium))
                            .foregroundStyle(tint)
                    }
                }
                .frame(width: 18)
                Text(notice.level == nil ? notice.title : notice.detail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(textTint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(notice.event == .track ? .tail : .middle)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: notice.readsFromEnds ? .leading : .trailing)
            .animation(reduceMotion ? nil : NotchStyle.Motion.follow, value: notice.detail)
            .transaction { $0.disablesAnimations = false }
        }
    }

    @ViewBuilder private var trailing: some View {
        if let content = notice.notification {
            // At the far end, as far from it as the sender is from the other
            // one, with the air that fits it beside the camera.
            Text(content.compactDetail)
                .font(Font(NotchNotificationBannerLayout.messageFont as CTFont))
                .foregroundStyle(NotchStyle.primary)
                .lineLimit(NotchNotificationBannerLayout.messageLines(stripHeight: geometry.stripHeight))
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else if notice.event == .accessory, let level = notice.level {
            // Headphones read their charge on a ring, red once it runs low.
            HStack(spacing: 6) {
                Text("\(Int((level * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                NotchBatteryRing(value: level, color: level <= 0.2 ? Self.batteryRed : Self.batteryGreen)
                    .frame(width: 16, height: 16)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else if notice.event == .battery, let percent = notice.percent {
            HStack(spacing: 6) {
                Text(notice.detail)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(textTint)
                    .monospacedDigit()
                NotchBatteryGlyph(level: percent, color: percent <= 20 && notice.symbol != "bolt.fill"
                                  ? Self.batteryRed : Self.batteryGreen)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else if let level = notice.level {
            NotchMeter(value: level, height: 5, tint: tint)
                .animation(reduceMotion ? nil : NotchStyle.Motion.follow, value: level)
                .transaction { $0.disablesAnimations = false }
        } else {
            Text(notice.detail)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(textTint.opacity(0.8))
                .lineLimit(1)
                .truncationMode(notice.event == .accessory ? .middle : .tail)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// The new song's cover, read as it arrives: it often lands after the title.
private struct NotchTrackArtwork: View {
    @ObservedObject private var music = NotchMusicService.shared
    let size: CGFloat

    var body: some View { NotchArtwork(image: music.artwork, size: size, source: music.playback?.track) }
}

/// Level feedback occupies the header while the current page stays usable.
struct NotchExpandedLevelView: View {
    let notice: NotchNotice
    /// The percentage after the meter. A side too narrow for it, as across
    /// from the player's cover, keeps the glyph and a meter long enough to read.
    var showsDetail = true

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: notice.symbol)
                .frame(width: 18)
            NotchMeter(value: notice.level ?? 0, height: 5, tint: .white)
                .frame(maxWidth: 96)
            if showsDetail {
                Text(notice.detail)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        .font(.system(size: 11, weight: .medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityText)
    }
}

/// The Mac's battery as a small glyph filled to its charge.
struct NotchBatteryGlyph: View {
    var level: Int
    var color: Color

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous).stroke(Color.white.opacity(0.4), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color)
                    .frame(width: max(2, 19 * CGFloat(min(100, max(0, level))) / 100))
                    .padding(2)
            }
            .frame(width: 24, height: 12)
            RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.4)).frame(width: 1.5, height: 4)
        }
        .accessibilityHidden(true)
    }
}

/// A charge as a ring that fills clockwise from the top.
struct NotchBatteryRing: View {
    var value: Double
    var color: Color
    var track: Color = .white.opacity(0.2)

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 2.4)
            Circle().trim(from: 0, to: min(1, max(0, value)))
                .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.6), value: value)
        .accessibilityHidden(true)
    }
}
