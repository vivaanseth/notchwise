// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Brand.swift) into Vorssaint + VoiceOS.

import SwiftUI
import AppKit

/// The app's own icon, where the assistant and dictation pages greet you.
struct NotchwiseIcon: View {
    var size: CGFloat = 40

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The "Jarvis" voice glyph: a ring of dots around a hollow core.
struct VOJarvisGlyph: View {
    var size: CGFloat = 22
    var active = false
    var color: Color = .white
    @State private var spin = false

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                Circle().fill(color)
                    .frame(width: size * 0.13, height: size * 0.13)
                    .offset(y: -size * 0.42)
                    .rotationEffect(.degrees(Double(i) * 30))
                    .opacity(active ? (i % 2 == 0 ? 1 : 0.55) : 0.9)
            }
            Circle().stroke(color, lineWidth: size * 0.09).frame(width: size * 0.5, height: size * 0.5)
            Circle().fill(color.opacity(0.9)).frame(width: size * 0.18, height: size * 0.18)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(spin ? 360 : 0))
        .shadow(color: color.opacity(active ? 0.7 : 0.3), radius: active ? size * 0.25 : size * 0.1)
        .onChange(of: active) { _, on in updateSpin(on) }
        .onAppear { updateSpin(active) }
    }

    private func updateSpin(_ on: Bool) {
        if on {
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true }
        } else {
            withAnimation(.easeOut(duration: 0.4)) { spin = false }
        }
    }
}

/// Simple vector stand-ins for each AI's logo.
struct VOProviderLogo: View {
    let provider: VOProviderID
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(background)
            switch provider {
            case .ollama:
                Image(systemName: "cpu")
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xBFD7FF)], startPoint: .top, endPoint: .bottom))
            case .claude:
                ZStack {
                    ForEach(0..<10, id: \.self) { i in
                        Capsule().fill(Color.white)
                            .frame(width: size * 0.09, height: size * (i % 2 == 0 ? 0.62 : 0.5))
                            .rotationEffect(.degrees(Double(i) * 18))
                    }
                }
            case .chatgpt:
                ZStack {
                    ForEach(0..<6, id: \.self) { i in
                        RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
                            .stroke(Color.white, lineWidth: size * 0.065)
                            .frame(width: size * 0.22, height: size * 0.46)
                            .offset(y: -size * 0.1)
                            .rotationEffect(.degrees(Double(i) * 60))
                    }
                }
            case .gemini:
                VOGeminiStar()
                    .fill(LinearGradient(colors: [Color(hex: 0x4285F4), Color(hex: 0x9B72CB), Color(hex: 0xD96570)],
                                         startPoint: .bottomLeading, endPoint: .topTrailing))
                    .frame(width: size * 0.62, height: size * 0.62)
            case .openrouter:
                // One line in, several out: a router.
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .rotationEffect(.degrees(90))
                    .foregroundColor(.white)
            case .groq:
                Text("g")
                    .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .offset(y: -size * 0.05)
            case .mistral:
                VOMistralMark().frame(width: size * 0.6, height: size * 0.52)
            }
        }
        .frame(width: size, height: size)
    }

    private var background: Color {
        switch provider {
        case .ollama: return Color(hex: 0x2B3550)
        case .claude: return Color(hex: 0xD97757)
        case .chatgpt: return Color(hex: 0x0F0F10)
        case .gemini: return Color(hex: 0xF4F6FB)
        case .openrouter: return Color(hex: 0x6467F2)
        case .groq: return Color(hex: 0xF55036)
        case .mistral: return Color(hex: 0x1B1712)
        }
    }
}

/// An M of squares in five bands, yellow to red.
struct VOMistralMark: View {
    private static let rows = ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"]
    private static let colors: [UInt32] = [0xFFD800, 0xFFAF00, 0xFF8205, 0xFA500F, 0xE10500]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 5, h = g.size.height / 5
            ForEach(0..<5, id: \.self) { r in
                ForEach(0..<5, id: \.self) { c in
                    if Array(Self.rows[r])[c] == "X" {
                        Rectangle().fill(Color(hex: Self.colors[r]))
                            .frame(width: w, height: h)
                            .position(x: (CGFloat(c) + 0.5) * w, y: (CGFloat(r) + 0.5) * h)
                    }
                }
            }
        }
    }
}

struct VOGeminiStar: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        p.move(to: CGPoint(x: c.x, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: c)
        p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: c)
        p.closeSubpath()
        return p
    }
}

/// Live audio bars used in the pill and the notch.
struct VOWaveform: View {
    var level: Float
    var bars = 7
    var color: Color = .white
    var height: CGFloat = 18
    var barWidth: CGFloat = 3.2

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: barWidth * 0.8) {
                ForEach(0..<bars, id: \.self) { i in
                    let wobble = (sin(t * 9 + Double(i) * 1.3) + 1) / 2
                    let center = 1 - abs(Double(i) - Double(bars - 1) / 2) / Double(bars)
                    let amp = 0.18 + Double(level) * (0.45 + 0.55 * wobble) * (0.6 + 0.4 * center)
                    Capsule().fill(color)
                        .frame(width: barWidth, height: max(barWidth, height * CGFloat(min(1, amp))))
                }
            }
            .frame(height: height)
        }
    }
}

/// Three dots that breathe while VoiceOS is thinking.
struct VOThinkingDots: View {
    var color: Color = .white
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(color)
                        .frame(width: 5, height: 5)
                        .opacity(0.35 + 0.65 * (sin(t * 5 - Double(i) * 0.8) + 1) / 2)
                }
            }
        }
    }
}

/// Text with a light sweeping across it.
struct VOShimmerText: View {
    let text: String
    var size: CGFloat = 15
    var body: some View {
        TimelineView(.animation) { tl in
            let phase = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            Text(text)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(
                    LinearGradient(stops: [.init(color: .white.opacity(0.35), location: 0),
                                           .init(color: .white.opacity(0.95), location: max(0, min(1, phase))),
                                           .init(color: .white.opacity(0.35), location: 1)],
                                   startPoint: .leading, endPoint: .trailing))
        }
    }
}
