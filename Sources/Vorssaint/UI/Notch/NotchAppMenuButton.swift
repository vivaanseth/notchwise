// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The menu bar icon in the island: the same glyph, wearing what the icon
/// wears, Keep Awake's look while a session runs, blue while an update is
/// ready and the red slashed microphone while it is muted, and on a click
/// the icon's menu, with what the icon's other click opens first.
struct NotchAppMenuButton: View {
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var microphone = MicMuteService.shared
    @ObservedObject private var updates = UpdateService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.micMuteMenuBarIndicator) private var mutedBadge = true
    /// The glyph follows the one chosen for the menu bar.
    @AppStorage(DefaultsKey.menuBarIconSymbol) private var iconSymbol = ""

    private var updateReady: Bool {
        if case .available = updates.state { return true }
        return false
    }

    private var muted: Bool { microphone.isMuted && mutedBadge }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 3) {
                glyph
                if muted {
                    Image(systemName: "mic.slash.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 6)
            .frame(minWidth: 28, minHeight: 28)
            .contentShape(RoundedRectangle(cornerRadius: NotchStyle.Radius.button, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: NotchStyle.Radius.button))
        .help(AppInfo.name)
        .accessibilityLabel(AppInfo.name)
        .accessibilityValue(status)
        .accessibilityIdentifier("notch.appMenu")
    }

    @ViewBuilder private var glyph: some View {
        let _ = iconSymbol
        let image = updateReady ? BlackHoleGlyph.attentionImage() : BlackHoleGlyph.image(active: awake.isActive)
        if let image {
            if image.isTemplate {
                Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                    .foregroundStyle(NotchStyle.secondary)
                    .frame(width: 16, height: 16)
            } else {
                // Keep Awake's tint and the update's blue are the icon's own colours.
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(width: 16, height: 16)
            }
        }
    }

    private var status: String {
        let strings = l10n.s
        return [awake.isActive ? strings.keepAwakeTitle : nil, updateReady ? strings.updateBannerTitle : nil,
                muted ? strings.micMutedHUD : nil].compactMap { $0 }.joined(separator: ", ")
    }

    /// Opens where the click landed; the island stays open while it shows.
    private func open() {
        let point = NSEvent.mouseLocation
        DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.showIslandMenu(at: point) }
    }
}
