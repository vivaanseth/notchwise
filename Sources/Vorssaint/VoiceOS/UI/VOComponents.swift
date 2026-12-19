// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Components.swift) into Vorssaint + VoiceOS.

import SwiftUI
import AppKit

// The assistant and dictation pages are drawn with the same pieces as every
// other Notchwise Settings page: SettingsCard's card, SettingsRow's icon
// tile, the system's own switches, menus and buttons, and colors that follow
// the app's appearance.

/// Colors for the pages that the system names don't cover.
enum VOStyle {
    static let tertiary = Color(nsColor: .tertiaryLabelColor)
    static let separator = Color(nsColor: .separatorColor)
}

extension View {
    /// SettingsCard's fill.
    func voCardBackground(radius: CGFloat = 16) -> some View {
        background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// A panel inside a card: a model list, a key list, a usage box.
    func voInset(radius: CGFloat = 10) -> some View {
        background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// One rounded group of related controls, the same card SettingsCard draws.
struct VOCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 13) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .voCardBackground()
    }
}

/// SettingsRow's tinted symbol tile.
struct VOIconTile: View {
    let symbol: String
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: size, height: size)
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A card's heading: icon tile, title, one line of explanation and a
/// control on the right.
struct VOCardHeader<Trailing: View>: View {
    let symbol: String
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VOIconTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

extension VOCardHeader where Trailing == EmptyView {
    init(symbol: String, title: String, subtitle: String? = nil) {
        self.init(symbol: symbol, title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A title, a line under it, and a switch on the right.
struct VOToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            VOToggle(isOn: $isOn)
        }
    }
}

/// A segmented choice ("Slow · Normal · Fast").
struct VOSegmentedPill<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

struct VOToggle: View {
    @Binding var isOn: Bool
    var body: some View {
        Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch)
    }
}

struct VOTextField: View {
    let placeholder: String
    @Binding var text: String
    var secure = false

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.roundedBorder)
    }
}

/// A little keyboard key ("fn", "command"). On the island it stays light on
/// dark; on a Settings page it follows the page.
struct VOKeyCap: View {
    let label: String
    var dark = true
    var size: CGFloat = 12
    var onPage = false

    var body: some View {
        Text(label)
            .font(.system(size: size, weight: .semibold))
            .foregroundColor(onPage ? .primary : dark ? .white.opacity(0.9) : .black.opacity(0.8))
            .padding(.horizontal, size * 0.65)
            .padding(.vertical, size * 0.25)
            .background(RoundedRectangle(cornerRadius: size * 0.5, style: .continuous)
                .fill(onPage ? Color.primary.opacity(0.08) : dark ? Color.white.opacity(0.14) : Color.white))
            .overlay(RoundedRectangle(cornerRadius: size * 0.5, style: .continuous)
                .stroke(onPage ? VOStyle.separator : Color.white.opacity(dark ? 0.2 : 0), lineWidth: 1))
            .shadow(color: .black.opacity(onPage ? 0.08 : 0.25), radius: 0, y: 1)
    }
}

struct VOStatTile: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            VOIconTile(symbol: symbol, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Text(value).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .voCardBackground(radius: 14)
    }
}

struct VOUsageBar: View {
    var fraction: Double
    var color: Color = .accentColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                if fraction > 0 {
                    Capsule().fill(color).frame(width: max(height, g.size.width * CGFloat(min(1, fraction))))
                }
            }
        }
        .frame(height: height)
    }
}

/// A real app icon from disk when available, otherwise an SF Symbol tile.
struct VOAppIconView: View {
    var bundleID: String?
    var symbol: String = "app.fill"
    var size: CGFloat = 36
    var image: NSImage?

    var body: some View {
        if let img = image ?? VOAppIcons.icon(bundleID: bundleID) {
            Image(nsImage: img).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .medium))
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x3A3A40), Color(hex: 0x26262A)], startPoint: .top, endPoint: .bottom)))
        }
    }
}

struct VOStatusDot: View {
    var color: Color
    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
    }
}

/// A small pill beside a title ("ASSISTANT", "IN USE").
struct VOBadge: View {
    let text: String
    var color: Color = .accentColor

    init(_ text: String, color: Color = .accentColor) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .bold))
            .kerning(0.4)
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

/// Renders a small subset of Markdown (paragraphs, bullets, numbered lists, headings, inline styles).
struct VOMarkdownText: View {
    let text: String
    var size: CGFloat = 14
    var color: Color = .white.opacity(0.88)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                switch b {
                case .heading(let s):
                    inline(s).font(.system(size: size + 1, weight: .semibold)).foregroundColor(.white).padding(.top, 2)
                case .bullet(let marker, let s):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(marker).font(.system(size: size, weight: .semibold)).foregroundColor(.white.opacity(0.6))
                        inline(s).font(.system(size: size)).foregroundColor(color)
                    }
                case .code(let s):
                    Text(s).font(.system(size: size - 1, design: .monospaced)).foregroundColor(.white.opacity(0.9))
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                case .paragraph(let s):
                    inline(s).font(.system(size: size)).foregroundColor(color)
                }
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    private enum Block { case heading(String), bullet(String, String), code(String), paragraph(String) }

    private var blocks: [Block] {
        var out: [Block] = []
        var inCode = false
        var code: [String] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if inCode { out.append(.code(code.joined(separator: "\n"))); code = [] }
                inCode.toggle()
                continue
            }
            if inCode { code.append(raw); continue }
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                out.append(.heading(line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                out.append(.bullet("•", String(line.dropFirst(2))))
            } else if let r = line.range(of: #"^\d+[.)]\s"#, options: .regularExpression) {
                out.append(.bullet(String(line[r]).trimmingCharacters(in: .whitespaces), String(line[r.upperBound...])))
            } else {
                out.append(.paragraph(line))
            }
        }
        if inCode && !code.isEmpty { out.append(.code(code.joined(separator: "\n"))) }
        return out
    }

    private func inline(_ s: String) -> Text {
        if let a = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(a)
        }
        return Text(s)
    }
}

/// A menu of choices, the system's own.
struct VODropdown<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var width: CGFloat?
    var onPick: ((Value) -> Void)?

    init(options: [(Value, String)], selection: Binding<Value>, width: CGFloat? = nil, onPick: ((Value) -> Void)? = nil) {
        self.options = options
        self._selection = selection
        self.width = width
        self.onPick = onPick
    }

    var body: some View {
        Picker("", selection: Binding(get: { selection }, set: { selection = $0; onPick?($0) })) {
            ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .frame(width: width)
    }
}
