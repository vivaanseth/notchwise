// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// What the menu bar icon says, said by the closed island while the icon is
/// out of the bar: the microphone muted, and an update ready. Each is a mark
/// of its own, the microphone first; Keep Awake keeps its own activity.
enum NotchStatusSupport {
    enum Signal: String, CaseIterable {
        case muted, update

        var symbol: String {
            switch self {
            case .muted: return "mic.slash.fill"
            case .update: return "arrow.down.circle.fill"
            }
        }
    }

    /// The island stands in for the icon: it is on, and the icon is out.
    static func showsActivity(in defaults: UserDefaults = .standard) -> Bool {
        MenuBarSpacingSupport.islandHidesStatusIcon(in: defaults)
    }

    /// The marks the icon would wear now, in their order: the slashed
    /// microphone where the icon badges it, then the update.
    static func signals(muted: Bool, updateReady: Bool, in defaults: UserDefaults = .standard) -> [Signal] {
        var signals: [Signal] = []
        if muted, defaults.bool(forKey: DefaultsKey.micMuteMenuBarIndicator) { signals.append(.muted) }
        if updateReady { signals.append(.update) }
        return signals
    }

    /// A wing holds one mark, as wide as the widest draws, with the timer's
    /// clearance from the silhouette's curve and air beside the camera.
    static func stripWing(in geometry: NotchGeometry) -> CGFloat {
        let provisional = geometry.compactTimerGeometry(showsDownloads: false,
                                                        wing: NotchTimerSupport.stripWingRange.lowerBound)
        let iconSize = NotchTimerSupport.stripIconSize(height: provisional.compactActivityContentHeight)
        let mark = Signal.allCases.map { NotchKeepAwakeSupport.symbolWidth($0.symbol, size: iconSize) }.max() ?? iconSize
        return mark + provisional.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2)
            + NotchTimerSupport.stripCameraGap
    }
}
