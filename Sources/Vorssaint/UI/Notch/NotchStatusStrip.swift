// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The closed island while the menu bar icon is out of the bar and has
/// something to say: the slashed microphone in red while it is muted, left
/// of the camera, and the update arrow in blue while one is ready, right of
/// it or alone on the left. An update alone opens its preview; otherwise the
/// click opens Controls, where the microphone's tile is.
struct NotchStatusStrip: View {
    @ObservedObject var service: NotchService
    /// Another display's strip, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var microphone = MicMuteService.shared
    @ObservedObject private var updates = UpdateService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let signals = service.statusSignals
        let geometry = displayGeometry ?? service.compactActivityGeometry
        let height = geometry.compactActivityContentHeight
        let wing = geometry.compactActivityWingWidth
        let iconSize = NotchTimerSupport.stripIconSize(height: height)
        Button { Self.open(signals, service: service) } label: {
            HStack(spacing: 0) {
                mark(signals.first, size: iconSize)
                    .padding(.leading, geometry.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2))
                    .frame(width: wing, height: height, alignment: .leading)
                Color.clear.frame(width: geometry.compactActivityCameraGap)
                mark(signals.dropFirst().first, size: iconSize)
                    .padding(.trailing, geometry.compactActivityEdgeInset(boxHeight: iconSize, radius: iconSize / 2))
                    .frame(width: wing, height: height, alignment: .trailing)
            }
            .frame(height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(signals, language: l10n.language))
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
        .accessibilityIdentifier("notch.status")
    }

    @ViewBuilder private func mark(_ signal: NotchStatusSupport.Signal?, size: CGFloat) -> some View {
        if let signal {
            Image(systemName: signal.symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(Self.tint(signal))
        }
    }

    static func tint(_ signal: NotchStatusSupport.Signal) -> Color {
        switch signal {
        case .muted: return .red
        case .update:
            // A test build's offer is orange, as the island's update button is.
            if case let .available(version) = UpdateService.shared.state,
               UpdateServiceSupport.SemanticVersion(raw: version)?.isPrerelease == true { return .orange }
            return .blue
        }
    }

    static func label(_ signals: [NotchStatusSupport.Signal], language: AppLanguage) -> String {
        let strings = Strings.localized(language)
        return signals.map { $0 == .muted ? strings.micMutedHUD : strings.updateBannerTitle }.joined(separator: ", ")
    }

    static func open(_ signals: [NotchStatusSupport.Signal], service: NotchService) {
        if signals == [.update], let delegate = NSApp.delegate as? AppDelegate {
            delegate.showUpdatePreview()
        } else {
            service.openActivity(NotchCompactActivity.status.module)
        }
    }
}
