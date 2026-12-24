// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/DashboardView.swift) into Vorssaint + VoiceOS.

import SwiftUI

struct VODashboardView: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var history = VOHistoryStore.shared
    @ObservedObject private var perms = VOPermissions.shared
    @ObservedObject private var providers = VOProviderManager.shared

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let part = h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening")
        return settings.firstName.isEmpty ? part : "\(part), \(settings.firstName)"
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    NotchwiseIcon(size: 32)
                    Text(greeting).font(.title2.bold()).foregroundColor(.primary)
                    Spacer()
                    Button { settings.onboardingDone = false } label: {
                        Label("Quick guide", systemImage: "book.closed")
                    }
                    .buttonStyle(.bordered)
                    VOProfileButton()
                }

                if !perms.essentialsGranted { setupBanner }

                HStack(spacing: 16) {
                    modeCard(symbol: "mic", title: "Dictation Mode", key: settings.dictationTrigger.displayLabel(customShortcut: settings.dictationCustomShortcut),
                             line: "in any text field", sub: "Speak naturally, polished text appears.")
                    modeCard(symbol: "sparkles", title: "Assistant Mode", key: settings.agentTrigger.keycap,
                             line: "with the island open", sub: "Ask anything, or trigger an action in Messages, Mail, Calendar and more.")
                }
                .fixedSize(horizontal: false, vertical: true)

                VOSectionLabel(text: "Statistics")
                HStack(spacing: 14) {
                    VOStatTile(symbol: "waveform", title: "Total Sessions", value: "\(history.totalSessions)")
                    VOStatTile(symbol: "text.word.spacing", title: "Total Words", value: history.totalWords.formatted())
                    VOStatTile(symbol: "clock", title: "Time Saved", value: Self.duration(history.timeSavedMinutes))
                }

                HStack(alignment: .top, spacing: 16) {
                    appsUsage.frame(maxHeight: .infinity, alignment: .top)
                    modesUsage.frame(maxHeight: .infinity, alignment: .top)
                }
                .fixedSize(horizontal: false, vertical: true)

                VOSectionLabel(text: "AI connections")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(VOProviderID.allCases) { p in providerTile(p) }
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
    }

    static func duration(_ minutes: Double) -> String {
        if minutes < 1 { return "\(Int(minutes * 60))s" }
        if minutes < 60 { return "\(Int(minutes.rounded()))m" }
        return String(format: "%.1fh", locale: .current, minutes / 60)
    }

    private var setupBanner: some View {
        HStack(spacing: 14) {
            Image(systemName: "hand.raised.fill").foregroundColor(Color.orange).font(.headline)
            VStack(alignment: .leading, spacing: 3) {
                Text("Finish setting up Notchwise").font(.body.weight(.semibold))
                Text(missingText).font(.body).foregroundColor(Color.secondary)
            }
            Spacer()
            Button("Continue setup") { settings.onboardingDone = false }.buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var missingText: String {
        var m: [String] = []
        if !perms.microphone { m.append("Microphone") }
        if !perms.accessibility { m.append("Accessibility") }
        if !perms.speech && settings.speechEngine == .apple { m.append("Speech Recognition") }
        return "Still needed: " + m.joined(separator: ", ")
    }

    private func modeCard(symbol: String, title: String, key: String, line: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VOIconTile(symbol: symbol)
                Text(title).font(.headline)
            }
            HStack(spacing: 7) {
                Text("Hold").foregroundColor(.primary)
                VOKeyCap(label: key, size: 12, onPage: true)
                Text(line).foregroundColor(.primary)
            }
            .font(.body)
            Text(sub).font(.caption).foregroundColor(Color.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .voCardBackground()
    }

    private var appsUsage: some View {
        let apps = history.appUsage(limit: 5)
        let maxCount = Double(apps.first?.count ?? 1)
        return VOCard {
            Text("Apps usage").font(.headline)
            if apps.isEmpty {
                Text("Your most-used apps will show up here.").font(.body).foregroundColor(Color.secondary)
            }
            ForEach(apps, id: \.app) { a in
                VStack(spacing: 7) {
                    HStack(spacing: 10) {
                        VOAppIconView(bundleID: a.bundleID, symbol: "app", size: 20)
                        Text(a.app).font(.body)
                        Spacer()
                        Text("\(a.count)").font(.body.weight(.medium)).foregroundColor(Color.secondary)
                    }
                    VOUsageBar(fraction: Double(a.count) / maxCount, color: .primary.opacity(0.55), height: 4)
                }
            }
        }
    }

    private var modesUsage: some View {
        let modes = history.modeUsage()
        let total = Double(max(1, modes.reduce(0) { $0 + $1.count }))
        return VOCard {
            Text("Modes usage").font(.headline)
            ForEach(modes, id: \.mode) { m in
                VStack(spacing: 7) {
                    HStack {
                        Text(m.mode.label).font(.body)
                        Spacer()
                        Text("\(m.count)").font(.body.weight(.medium)).foregroundColor(Color.secondary)
                    }
                    VOUsageBar(fraction: Double(m.count) / total, color: m.mode == .agent ? Color.accentColor : .primary.opacity(0.55), height: 4)
                }
            }
        }
    }

    private func providerTile(_ p: VOProviderID) -> some View {
        let status = providers.status[p] ?? .unknown
        return Button { VOMainWindow.show(.apps) } label: {
            HStack(spacing: 12) {
                VOProviderLogo(provider: p, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(p.displayName).font(.body.weight(.semibold)).foregroundColor(.primary)
                        if settings.agentProvider == p { VOBadge("ASSISTANT") }
                    }
                    HStack(spacing: 6) {
                        VOStatusDot(color: status.color)
                        Text(status.label).font(.caption).foregroundColor(Color.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .voCardBackground(radius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
