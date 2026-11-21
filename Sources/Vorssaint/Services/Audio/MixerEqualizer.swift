// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AudioToolbox
import CoreAudio
import Foundation
import os

/// A five-band equalizer for each app in the mixer. It runs in the same
/// process tap that sets the app's volume, so an app with its sound shaped
/// is routed as one with its volume changed is, and nothing else is touched.
enum MixerEqualizer {
    /// The bands: a low shelf, three peaks and a high shelf.
    static let frequencies: [Double] = [60, 250, 1000, 4000, 12000]
    static let labels = ["60", "250", "1k", "4k", "12k"]
    static let range: ClosedRange<Double> = -12...12
    static let flat = [Double](repeating: 0, count: 5)

    private static let key = "mixerEqualizerGains"

    static func gains(for persistenceID: String?, in defaults: UserDefaults = .standard) -> [Double] {
        guard let persistenceID,
              let stored = (defaults.dictionary(forKey: key) as? [String: [Double]])?[persistenceID],
              stored.count == frequencies.count else { return flat }
        return stored.map { min(range.upperBound, max(range.lowerBound, $0.isFinite ? $0 : 0)) }
    }

    static func set(_ gains: [Double], for persistenceID: String?, in defaults: UserDefaults = .standard) {
        guard let persistenceID else { return }
        var stored = (defaults.dictionary(forKey: key) as? [String: [Double]]) ?? [:]
        stored[persistenceID] = isActive(gains) ? gains : nil
        defaults.set(stored, forKey: key)
    }

    static func isActive(_ gains: [Double]) -> Bool { gains.contains { abs($0) > 0.05 } }
    static func isActive(for persistenceID: String?, in defaults: UserDefaults = .standard) -> Bool {
        isActive(gains(for: persistenceID, in: defaults))
    }
}

struct BiquadCoefficients {
    var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0

    enum Kind { case lowShelf, peak, highShelf }

    var isIdentity: Bool { b0 == 1 && b1 == 0 && b2 == 0 && a1 == 0 && a2 == 0 }

    /// The Audio EQ Cookbook's filters.
    static func make(_ kind: Kind, frequency: Double, gainDB: Double, q: Double, sampleRate: Double) -> BiquadCoefficients {
        guard abs(gainDB) > 0.01, sampleRate > 0 else { return BiquadCoefficients() }
        let a = pow(10, gainDB / 40)
        let w0 = 2 * Double.pi * min(frequency, sampleRate * 0.45) / sampleRate
        let cosine = cos(w0), sine = sin(w0)
        var b0, b1, b2, a0, a1, a2: Double
        switch kind {
        case .peak:
            let alpha = sine / (2 * q)
            b0 = 1 + alpha * a; b1 = -2 * cosine; b2 = 1 - alpha * a
            a0 = 1 + alpha / a; a1 = -2 * cosine; a2 = 1 - alpha / a
        case .lowShelf:
            let s = 2 * sqrt(a) * (sine / 2 * sqrt(2))
            b0 = a * ((a + 1) - (a - 1) * cosine + s)
            b1 = 2 * a * ((a - 1) - (a + 1) * cosine)
            b2 = a * ((a + 1) - (a - 1) * cosine - s)
            a0 = (a + 1) + (a - 1) * cosine + s
            a1 = -2 * ((a - 1) + (a + 1) * cosine)
            a2 = (a + 1) + (a - 1) * cosine - s
        case .highShelf:
            let s = 2 * sqrt(a) * (sine / 2 * sqrt(2))
            b0 = a * ((a + 1) + (a - 1) * cosine + s)
            b1 = -2 * a * ((a - 1) + (a + 1) * cosine)
            b2 = a * ((a + 1) + (a - 1) * cosine - s)
            a0 = (a + 1) - (a - 1) * cosine + s
            a1 = 2 * ((a - 1) - (a + 1) * cosine)
            a2 = (a + 1) - (a - 1) * cosine - s
        }
        return BiquadCoefficients(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }
}

/// The five filters for every output channel, processed in place on the
/// rendered Float32 buffers. New settings are handed over under a lock the
/// audio thread only ever tries, so it never waits.
final class MixerEqualizerBank {
    static let maximumChannels = 16
    private var coefficients = [BiquadCoefficients](repeating: BiquadCoefficients(), count: 5)
    private var pending: [BiquadCoefficients]?
    private var preGain: Float = 1
    private var pendingPreGain: Float = 1
    private var active = false
    private var pendingActive = false
    /// band × channel × (x1, x2, y1, y2)
    private var state: UnsafeMutablePointer<Double>
    private var lock = os_unfair_lock()

    init() {
        let count = 5 * Self.maximumChannels * 4
        state = .allocate(capacity: count)
        state.initialize(repeating: 0, count: count)
    }

    deinit { state.deallocate() }

    /// Main thread: new gains for the device's rate.
    func update(gains: [Double], sampleRate: Double) {
        let kinds: [BiquadCoefficients.Kind] = [.lowShelf, .peak, .peak, .peak, .highShelf]
        let rate = sampleRate > 0 ? sampleRate : 48000
        let next = (0..<5).map { band in
            BiquadCoefficients.make(kinds[band], frequency: MixerEqualizer.frequencies[band],
                                    gainDB: band < gains.count ? gains[band] : 0, q: 0.9, sampleRate: rate)
        }
        // Boosts are paid for up front, so a lifted band does not clip.
        let boost = max(0, gains.max() ?? 0)
        os_unfair_lock_lock(&lock)
        pending = next
        pendingPreGain = Float(pow(10, -(boost * 0.55) / 20))
        pendingActive = MixerEqualizer.isActive(gains)
        os_unfair_lock_unlock(&lock)
    }

    /// Audio thread: filters what was rendered into `output`.
    func process(_ output: UnsafeMutableAudioBufferListPointer) {
        if os_unfair_lock_trylock(&lock) {
            if let next = pending {
                coefficients = next
                pending = nil
                preGain = pendingPreGain
                if active != pendingActive {
                    active = pendingActive
                    state.update(repeating: 0, count: 5 * Self.maximumChannels * 4)
                }
            }
            os_unfair_lock_unlock(&lock)
        }
        guard active else { return }
        var channelBase = 0
        for buffer in output {
            guard let data = buffer.mData, buffer.mNumberChannels > 0 else { continue }
            let channels = Int(buffer.mNumberChannels)
            let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
            let samples = data.assumingMemoryBound(to: Float.self)
            for channel in 0..<channels where channelBase + channel < Self.maximumChannels {
                filter(samples + channel, stride: channels, frames: frames, channel: channelBase + channel)
            }
            channelBase += channels
        }
    }

    private func filter(_ samples: UnsafeMutablePointer<Float>, stride: Int, frames: Int, channel: Int) {
        for band in 0..<5 {
            let c = coefficients[band]
            if c.isIdentity { continue }
            let base = (band * Self.maximumChannels + channel) * 4
            var x1 = state[base], x2 = state[base + 1], y1 = state[base + 2], y2 = state[base + 3]
            var index = 0
            for _ in 0..<frames {
                let x = Double(samples[index])
                let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
                x2 = x1; x1 = x; y2 = y1; y1 = y
                samples[index] = Float(y)
                index += stride
            }
            state[base] = x1; state[base + 1] = x2; state[base + 2] = y1; state[base + 3] = y2
        }
        let gain = preGain
        var index = 0
        for _ in 0..<frames {
            var value = samples[index] * gain
            // A gentle soft clip keeps a boosted band from crackling.
            if value > 0.95 || value < -0.95 { value = tanhf(value) }
            samples[index] = value
            index += stride
        }
    }
}
