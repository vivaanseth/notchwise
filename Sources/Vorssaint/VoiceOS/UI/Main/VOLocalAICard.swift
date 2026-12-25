// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/LocalAICard.swift) into Vorssaint + VoiceOS.

import SwiftUI

/// Apps → AI Models: the free on-device brain (Ollama).
struct VOLocalAICard: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @ObservedObject private var lm = VOLocalModels.shared
    @State private var starting = false

    private var status: VOProviderStatus { providers.status[.ollama] ?? .unknown }

    var body: some View {
        VOCard {
            HStack(spacing: 12) {
                VOProviderLogo(provider: .ollama, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Local AI").font(.headline)
                        Text(lm.version.isEmpty ? "Ollama" : "Ollama \(lm.version)").font(.callout).foregroundStyle(.secondary)
                        if settings.agentProvider == .ollama { VOBadge("ASSISTANT") }
                        if settings.polishEngine == .ollama { VOBadge("DICTATION", color: .green) }
                    }
                    HStack(spacing: 6) {
                        if status == .checking || starting { ProgressView().controlSize(.mini) } else { VOStatusDot(color: status.color) }
                        Text(starting ? "Starting Ollama…" : status.label).font(.caption).foregroundColor(Color.secondary)
                    }
                }
                Spacer()
                if !lm.running {
                    Button(VOLocalModels.isInstalled ? "Start Ollama" : "Get Ollama") {
                        if VOLocalModels.isInstalled {
                            starting = true
                            Task {
                                await lm.start()
                                starting = false
                                providers.refreshStatus(.ollama)
                                lm.warmUp()
                            }
                        } else {
                            NSWorkspace.shared.open(URL(string: "https://ollama.com/download/mac")!)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Text("Runs free on this Mac's CPU — nothing you say leaves the computer. Notchwise uses it for everything it can, and only hands a request to a cloud AI when it truly needs one (set that up on the Assistant page).")
                .font(.body).foregroundColor(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VOToggleRow(title: "Use Local AI",
                        caption: "Off: Notchwise uses your connected cloud AIs only. Ollama and its models stay installed.",
                        isOn: Binding(get: { settings.isProviderEnabled(.ollama) },
                                      set: { settings.setProviderEnabled(.ollama, $0) }))

            HStack(spacing: 18) {
                modelPicker("Assistant & edits", selection: $settings.localModel)
                modelPicker("Dictation", selection: $settings.localDictationModel)
                Spacer()
            }
            if settings.localModel != settings.localDictationModel {
                Label("Two different models both stay in memory. On an 8 GB Mac, using one for both is smoother.",
                      systemImage: "memorychip")
                    .font(.caption).foregroundColor(Color.orange)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Recommended for this Mac").font(.caption.weight(.semibold)).foregroundColor(VOStyle.tertiary)
                ForEach(VOLocalModelCatalog.recommended) { m in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(m.name).font(.body.monospaced().weight(.semibold))
                                Text(m.size).font(.caption).foregroundColor(VOStyle.tertiary)
                            }
                            Text(m.note).font(.caption).foregroundColor(Color.secondary)
                        }
                        Spacer()
                        if let p = lm.pulling[m.name] {
                            ProgressView(value: p).frame(width: 110)
                            Text("\(Int(p * 100))%").font(.caption).foregroundColor(Color.secondary).frame(width: 36)
                        } else if lm.has(m.name) {
                            if settings.localModel == m.name && settings.localDictationModel == m.name {
                                Label("In use", systemImage: "checkmark.circle.fill").font(.caption).foregroundColor(Color.green)
                            } else {
                                Button("Use") {
                                    settings.localModel = m.name
                                    settings.localDictationModel = m.name
                                }
                                .buttonStyle(.bordered)
                            }
                        } else {
                            Button("Download") { lm.pull(m.name) }
                                .buttonStyle(.bordered)
                                .disabled(!VOLocalModels.isInstalled)
                        }
                    }
                    if let err = lm.pullErrors[m.name] {
                        Text(err).font(.caption).foregroundColor(Color.orange)
                    }
                }
            }
            .padding(14)
            .voInset()

            HStack(spacing: 10) {
                Button {
                    providers.test(.ollama)
                } label: {
                    HStack(spacing: 6) {
                        if providers.testing.contains(.ollama) { ProgressView().controlSize(.small) }
                        Text(providers.testing.contains(.ollama) ? "Testing…" : "Test local model")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!lm.running || providers.testing.contains(.ollama))
                Button("Use for Assistant") { settings.agentProvider = .ollama }
                    .buttonStyle(.bordered).disabled(settings.agentProvider == .ollama)
                Button("Use for Dictation") { settings.polishEngine = .ollama }
                    .buttonStyle(.bordered).disabled(settings.polishEngine == .ollama)
                Spacer()
                let t = providers.totals(for: .ollama)
                Text("\(providers.todayRequests(.ollama)) local requests today · \(t.requests) in 30 days")
                    .font(.caption).foregroundColor(VOStyle.tertiary)
            }
            if let t = providers.tests[.ollama] {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: t.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundColor(t.ok ? Color.green : Color.orange)
                    Text(t.ok ? "Local model answered in \(String(format: "%.1f", locale: .current, t.seconds))s" : t.message)
                        .font(.caption).foregroundColor(.primary)
                }
            }
        }
        .task { await lm.refresh() }
    }

    private func modelPicker(_ title: String, selection: Binding<String>) -> some View {
        var options = lm.installed.map { ($0.name, "\($0.name)  ·  \($0.sizeLabel)") }
        if !options.contains(where: { $0.0 == selection.wrappedValue }) {
            options.append((selection.wrappedValue, "\(selection.wrappedValue) (not downloaded)"))
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundColor(VOStyle.tertiary)
            VODropdown(options: options, selection: selection, width: 250) { _ in
                providers.refreshStatus(.ollama)
                lm.warmUp()
            }
        }
    }

}

/// Agent page: when (and how stingily) the cloud AI may be used.
struct VOEscalationSettings: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Start harder asks with a bigger AI").font(.body.weight(.semibold))
                    Text("Questions about your screen, long or careful writing, big selections, or when the local model asks for help start with the AI below. With this on, harder asks start at that cloud AI; with it off they start at the local model. Every connected AI stands in the waterfall behind it, with the local model last.")
                        .font(.caption).foregroundColor(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VOToggle(isOn: $settings.escalationEnabled)
            }
            if settings.escalationEnabled {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hand off to").font(.caption.weight(.semibold)).foregroundColor(VOStyle.tertiary)
                        VODropdown(options: VOProviderID.allCases.filter { !$0.isLocal }.map { ($0, $0.displayName) },
                                   selection: $settings.escalationProvider, width: 150)
                        if !settings.isProviderEnabled(settings.escalationProvider) {
                            Text("Turned off in Apps")
                                .font(.caption).foregroundColor(Color.orange)
                        }
                    }
                    if settings.escalationProvider == .claude && settings.mode(for: .claude) == .subscription {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Claude model").font(.caption.weight(.semibold)).foregroundColor(VOStyle.tertiary)
                            VODropdown(options: [("haiku", "Haiku · cheapest"), ("sonnet", "Sonnet · harder tasks")],
                                       selection: $settings.escalationModel, width: 190)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Daily limit per AI").font(.caption.weight(.semibold)).foregroundColor(VOStyle.tertiary)
                        Stepper(value: $settings.escalationDailyLimit, in: 1...500, step: 5) {
                            Text("\(settings.escalationDailyLimit)").font(.body.weight(.semibold).monospacedDigit()).frame(minWidth: 28)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        let used = providers.todayRequests(settings.escalationProvider)
                        Text("\(used) of \(settings.escalationDailyLimit) used today").font(.caption.weight(.medium))
                        VOUsageBar(fraction: Double(used) / Double(max(1, settings.escalationDailyLimit)),
                                 color: used >= settings.escalationDailyLimit ? Color.orange : Color.accentColor, height: 5)
                            .frame(width: 140)
                    }
                }
                Text(settings.escalationProvider == .claude
                     ? "This limit applies to every cloud AI except your main brain: once one has answered \(settings.escalationDailyLimit) requests today, it steps out of the waterfall and the next AI answers. Claude runs with extended thinking off and only ever sees the one request it's handed."
                     : "This limit applies to every cloud AI except your main brain: once one has answered \(settings.escalationDailyLimit) requests today, it steps out of the waterfall and the next AI answers. \(settings.escalationProvider.displayName) only ever sees the one request it's handed.")
                    .font(.caption).foregroundColor(VOStyle.tertiary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .voInset()
    }
}
