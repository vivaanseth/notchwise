// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/AgentSettingsView.swift) into Vorssaint + VoiceOS.

import SwiftUI

struct VOAssistantSettingsView: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @State private var showMemory = false
    @State private var newMemory = ""

    var body: some View {
        VOPageScaffold(title: "Assistant") {
            VOCard {
                VOCardHeader(symbol: "sparkles", title: "Assistant voice", subtitle: "Choose the voice used for short Assistant Mode confirmations.") {
                    HStack(spacing: 14) {
                        VOSegmentedPill(options: VOVoiceSpeed.allCases.map { ($0, $0.label) }, selection: $settings.agentVoiceSpeed)
                        VOToggle(isOn: $settings.agentVoiceEnabled)
                    }
                }
                HStack(spacing: 12) {
                    VOJarvisGlyph(size: 22, color: .accentColor)
                    Text("Voice")
                    Spacer()
                    VODropdown(options: VOAssistantVoice.personas.map { ($0.id, "\($0.name) — \($0.tagline)") },
                               selection: $settings.agentVoice,
                               onPick: { VOAssistantVoice.shared.preview($0) })
                        .fixedSize()
                }
                .opacity(settings.agentVoiceEnabled ? 1 : 0.5)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Natural voice").font(.body)
                        Text(VOKokoro.isInstalled
                             ? "Kokoro, a neural voice, on this Mac. Each sentence takes a moment to render; Fred stays robotic."
                             : "Install Kokoro with Tools/install-kokoro.sh to hear a neural voice instead of the system one.")
                            .font(.caption).foregroundColor(VOStyle.tertiary)
                    }
                    Spacer()
                    VOToggle(isOn: $settings.agentNaturalVoice)
                        .disabled(!VOKokoro.isInstalled)
                }
                .opacity(settings.agentVoiceEnabled ? 1 : 0.5)
            }

            VOCard {
                VOCardHeader(symbol: "cpu", title: "Assistant brain", subtitle: "Which AI answers when you hold \(settings.agentTrigger.label). Local is free and private; cloud AIs use your plan or your own API keys. Every AI you keep on joins a waterfall, so when one is unavailable or fails, the next one answers. Turn an AI off in Apps to leave it out.") {
                    Button("Manage") { VOMainWindow.show(.apps) }.buttonStyle(.bordered)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(VOProviderID.allCases) { p in brainOption(p) }
                }
                if settings.agentProvider.isLocal {
                    VOEscalationSettings()
                }
                VOWaterfallOrderView()
                toggleRow("Hold \(settings.agentTrigger.label) to talk", "Off: the key stays free for other apps' shortcuts. The assistant still answers when you type in the island.", $settings.assistantKeyEnabled)
                HStack {
                    Text("Assistant key").font(.body)
                    Spacer()
                    VOSegmentedPill(options: VOAssistantTrigger.allCases.map { ($0, $0.label) }, selection: $settings.agentTrigger)
                }
                .opacity(settings.assistantKeyEnabled ? 1 : 0.55)
                Text("Works while the island is open, so the key stays free for shortcuts everywhere else.")
                    .font(.caption).foregroundColor(Color.secondary)
                if settings.assistantKeyEnabled, let note = VOHotkeyConflicts.note(for: settings.agentTrigger.keyCodes) {
                    Label(note, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(Color.orange)
                }
            }

            VOCard {
                VOCardHeader(symbol: "person", title: "About you", subtitle: "Your name and the things the assistant has learned about you from your conversations.")
                toggleRow("Remember details about me", "The assistant can save facts you mention, like “my manager is Tommy”, and use them in later answers. Off: it saves none and uses none; your list below stays.", $settings.memoryEnabled)
                HStack(spacing: 12) {
                    VOTextField(placeholder: "First name", text: $settings.firstName)
                    VOTextField(placeholder: "Last name", text: $settings.lastName)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Button { withAnimation { showMemory.toggle() } } label: {
                        HStack {
                            Text("Memory").font(.body.weight(.semibold)).foregroundColor(.primary)
                            Text("\(settings.memories.count)").font(.caption).foregroundColor(VOStyle.tertiary)
                            Spacer()
                            Text(showMemory ? "Hide" : "Show").font(.body.weight(.medium)).foregroundColor(.primary)
                            Image(systemName: showMemory ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundColor(.primary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showMemory {
                        if settings.memories.isEmpty {
                            Text("Nothing yet. Tell the assistant things like “my manager is Tommy” and it'll remember.")
                                .font(.caption).foregroundColor(VOStyle.tertiary)
                        }
                        ForEach(settings.memories, id: \.self) { m in
                            HStack {
                                Text(m).font(.body).foregroundColor(.primary)
                                Spacer()
                                Button { settings.memories.removeAll { $0 == m } } label: {
                                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundColor(VOStyle.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }
                        HStack(spacing: 10) {
                            VOTextField(placeholder: "Add something to remember", text: $newMemory)
                            Button("Add") { settings.addMemory(newMemory); newMemory = "" }.buttonStyle(.borderedProminent)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .voInset()
            }

            VOCard {
                VOCardHeader(symbol: "bolt", title: "Actions", subtitle: "Common system actions the assistant can perform.")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible(), spacing: 26)], spacing: 18) {
                    ForEach(VOAssistantCapability.allCases) { cap in actionTile(cap) }
                }
                if settings.isEnabled(.pointAndAsk) && !VOPermissions.shared.screen {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.dashed.badge.record").foregroundColor(Color.orange)
                        Text("Point and ask needs Screen Recording permission.").font(.caption).foregroundColor(Color.secondary)
                        Spacer()
                        Button("Allow") { VOPermissions.shared.requestScreen() }.buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private func brainOption(_ p: VOProviderID) -> some View {
        let selected = settings.agentProvider == p
        let st = providers.status[p] ?? .unknown
        return Button { settings.agentProvider = p } label: {
            HStack(spacing: 10) {
                VOProviderLogo(provider: p, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.displayName).font(.body.weight(.semibold)).foregroundColor(.primary)
                    HStack(spacing: 5) {
                        VOStatusDot(color: st.color)
                        Text(st.label).font(.caption).foregroundColor(Color.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected ? Color.accentColor : VOStyle.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? Color.accentColor.opacity(0.6) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func actionTile(_ cap: VOAssistantCapability) -> some View {
        HStack(spacing: 14) {
            VOIconTile(symbol: cap.symbol, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(cap.title).font(.body.weight(.semibold)).lineLimit(1)
                Text(cap.subtitle).font(.caption).foregroundColor(Color.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            VOToggle(isOn: Binding(get: { settings.isEnabled(cap) }, set: { settings.setEnabled(cap, $0) }))
        }
    }

    private func toggleRow(_ title: String, _ sub: String, _ binding: Binding<Bool>) -> some View {
        VOToggleRow(title: title, caption: sub, isOn: binding)
    }
}

/// The order in which the assistant's AIs answer: what is tried for an
/// everyday ask, and for a harder one, top to bottom.
struct VOWaterfallOrderView: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @ObservedObject private var localModels = VOLocalModels.shared

    var body: some View {
        let everyday = chain(VOBrainRouter.waterfall(for: VOTaskNeeds(escalationReason: nil, needsScreen: false)))
        let harder = chain(VOBrainRouter.waterfall(for: VOTaskNeeds(escalationReason: "needs a bigger AI", needsScreen: false)))
        VStack(alignment: .leading, spacing: 8) {
            Text("Waterfall order").font(.caption.weight(.semibold)).foregroundStyle(VOStyle.tertiary)
            chainRow("Everyday asks", everyday)
            if harder != everyday { chainRow("Harder asks", harder) }
            Text("The assistant reads the task first: everyday asks start at the local model, and harder asks (screen questions, long writing, careful reasoning) start at a cloud AI when hand-off is on. If an AI is unavailable or fails, the next one in line answers. AIs marked (unavailable) are skipped, and an AI turned off in Apps is left out. The local model is the last resort, so a task always has a solution.")
                .font(.caption).foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .voInset()
    }

    private func chainRow(_ title: String, _ chain: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Color.secondary)
                .frame(width: 92, alignment: .leading)
            Text(chain).font(.caption).foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chain(_ stops: [VOWaterfallStop]) -> String {
        stops.map { stop in
            let name = stop.provider.isLocal ? "Local" : stop.provider.displayName
            let base = stop.model.isEmpty ? name : "\(name) · \(stop.model)"
            if !settings.isProviderEnabled(stop.provider) { return "\(base) (turned off)" }
            return providers.unavailableReason(stop.provider, model: stop.model) == nil ? base : "\(base) (unavailable)"
        }.joined(separator: "  →  ")
    }
}
