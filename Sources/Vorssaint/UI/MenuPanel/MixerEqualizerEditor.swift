// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// One app's five bands, each a slider from −12 to +12 dB, and a reset.
struct MixerEqualizerEditor: View {
    let app: MixerApp
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var gains: [Double] = MixerEqualizer.flat

    private var text: NotchExtrasStrings { FeatureStrings.notchExtras(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(text.equalizer).font(.headline)
                Text(app.name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button(text.reset) { apply(MixerEqualizer.flat) }
                    .disabled(!MixerEqualizer.isActive(gains))
            }
            if #available(macOS 14.4, *) {
                HStack(alignment: .bottom, spacing: 14) {
                    ForEach(0..<MixerEqualizer.frequencies.count, id: \.self) { band in
                        bandSlider(band)
                    }
                }
                .frame(height: 150)
                Text(text.equalizerHint).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text.equalizerUnavailable).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { gains = mixer.equalizerGains(for: app) }
    }

    private func bandSlider(_ band: Int) -> some View {
        VStack(spacing: 6) {
            Text(gains[band] > 0.05 ? String(format: "+%.0f", locale: .current, gains[band])
                 : String(format: "%.0f", locale: .current, gains[band]))
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(abs(gains[band]) > 0.05 ? .primary : .secondary)
            MixerEqualizerSlider(value: Binding(get: { gains[band] }, set: { value in
                var next = gains
                next[band] = (value * 2).rounded() / 2
                apply(next)
            }))
            .frame(width: 22)
            Text(MixerEqualizer.labels[band])
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(MixerEqualizer.labels[band]) Hz")
        .accessibilityValue(String(format: "%.1f dB", locale: .current, gains[band]))
        .accessibilityAdjustableAction { direction in
            var next = gains
            next[band] = min(MixerEqualizer.range.upperBound, max(MixerEqualizer.range.lowerBound,
                             next[band] + (direction == .increment ? 1 : -1)))
            apply(next)
        }
    }

    private func apply(_ next: [Double]) {
        gains = next
        mixer.setEqualizer(next, for: app)
    }
}

/// A vertical slider centred on 0 dB, filled from the centre.
private struct MixerEqualizerSlider: View {
    @Binding var value: Double

    var body: some View {
        GeometryReader { proxy in
            let range = MixerEqualizer.range
            let height = proxy.size.height
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let knobY = height * (1 - fraction)
            let centre = height / 2
            ZStack(alignment: .top) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(width: 4)
                Rectangle().fill(Color.accentColor)
                    .frame(width: 4, height: abs(knobY - centre))
                    .offset(y: min(knobY, centre))
                Rectangle().fill(Color.primary.opacity(0.3)).frame(width: 12, height: 1).offset(y: centre)
                Circle().fill(.white).shadow(radius: 1, y: 0.5)
                    .frame(width: 16, height: 16)
                    .offset(y: knobY - 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let f = 1 - min(1, max(0, drag.location.y / max(1, height)))
                value = range.lowerBound + f * (range.upperBound - range.lowerBound)
            })
            .onTapGesture(count: 2) { value = 0 }
        }
    }
}
