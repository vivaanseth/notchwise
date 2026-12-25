// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/AppsView.swift) into Vorssaint + VoiceOS.

import SwiftUI

struct VOAppsView: View {
    enum Tab: Hashable { case ai, mac }
    @State private var tab: Tab = .ai
    @ObservedObject private var providers = VOProviderManager.shared

    var body: some View {
        VOPageScaffold(title: "Apps") {
            VOSegmentedPill(options: [(Tab.ai, "AI models"), (Tab.mac, "Mac apps")], selection: $tab)
            Button {
                providers.refreshAll()
                providers.refreshUsage()
            } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .buttonStyle(.bordered)
        } content: {
            if tab == .ai {
                Text("Notchwise runs on a free local model first. Every cloud AI you keep on joins the assistant's waterfall: everyday asks start locally, harder asks start at the cloud AI you hand off to, and if an AI is unavailable or fails, the next one answers, with the local model last. Each AI has its own switch here, so you can leave out any you don't want used. Claude, ChatGPT and Gemini can use the plan you already pay for through their official apps, and every cloud AI takes your own API keys — as many as you like.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VOLocalAICard()
                VOSectionLabel(text: "With your plan or API keys")
                ForEach(VOProviderID.allCases.filter(\.supportsSubscription)) { VOProviderCard(provider: $0) }
                VOSectionLabel(text: "With API keys")
                ForEach(VOProviderID.allCases.filter { !$0.isLocal && !$0.supportsSubscription }) { VOProviderCard(provider: $0) }
                VOSectionLabel(text: "Free, in its own app")
                VOFreebuffCard()
            } else {
                VOMacAppsGrid()
            }
        }
        .onAppear {
            providers.refreshAll()
            if providers.planUsage.isEmpty { providers.refreshUsage() }
        }
    }
}

/// Freebuff, a free AI paid for by the ads in its own apps. Its terms keep
/// the free models inside those apps, so it never answers in Notchwise:
/// questions are handed over to it, copied, with Freebuff open.
struct VOFreebuffCard: View {
    @ObservedObject private var settings = VOSettings.shared
    @State private var installed = VOFreebuff.isInstalled

    var body: some View {
        VOCard {
            HStack(spacing: 12) {
                VOAppIconView(bundleID: VOFreebuff.bundleID, symbol: VOAssistantCapability.freebuff.symbol, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Freebuff").font(.headline)
                        Text("Free, with ads").font(.callout).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        VOStatusDot(color: installed ? .green : VOStyle.tertiary)
                        Text(installed ? "Freebuff for Mac is installed" : "Opens Freebuff's web chat")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                VOToggle(isOn: Binding(get: { settings.isEnabled(.freebuff) }, set: { settings.setEnabled(.freebuff, $0) }))
            }
            Text("Freebuff's free models may only be used inside Freebuff's own apps, where its ads pay for them, so Notchwise doesn't answer with them. It hands your question over instead: say \"ask Freebuff\" and the question, or tap Ask Freebuff under an answer, and Freebuff opens with the question copied, ready to paste.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Spacer()
                if installed {
                    Button("Open Freebuff") { Task { _ = try? await VOFreebuff.handOff("") } }
                        .buttonStyle(.bordered)
                } else {
                    Button("Get Freebuff") { NSWorkspace.shared.open(VOFreebuff.home) }
                        .buttonStyle(.bordered)
                }
            }
        }
        .onAppear { installed = VOFreebuff.isInstalled }
    }
}

struct VOProviderCard: View {
    let provider: VOProviderID
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared

    private var status: VOProviderStatus { providers.status[provider] ?? .unknown }
    private var mode: VOConnectionMode { settings.mode(for: provider) }

    var body: some View {
        VOCard {
            HStack(spacing: 12) {
                VOProviderLogo(provider: provider, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(provider.displayName).font(.headline)
                        Text(provider.company).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        if settings.agentProvider == provider { VOBadge("ASSISTANT") }
                        if settings.polishEngine.provider == provider { VOBadge("DICTATION", color: .green) }
                    }
                    HStack(spacing: 6) {
                        if status == .checking { ProgressView().controlSize(.mini) } else { VOStatusDot(color: status.color) }
                        Text(status.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                if provider.supportsSubscription {
                    VOSegmentedPill(options: VOConnectionMode.allCases.map { ($0, $0.label) },
                                    selection: Binding(get: { mode }, set: {
                                        settings.setMode($0, for: provider)
                                        providers.refreshStatus(provider)
                                    }))
                }
            }

            if mode == .subscription { subscriptionSection             } else { VOAPIKeyList(provider: provider) }

            VOToggleRow(title: "Use \(provider.displayName)",
                        caption: "Off: left out of the assistant waterfall and dictation cleanup. Sign-in, keys and models stay saved.",
                        isOn: Binding(get: { settings.isProviderEnabled(provider) },
                                      set: { settings.setProviderEnabled(provider, $0) }))

            HStack(spacing: 10) {
                Text("Model")
                VODropdown(options: providers.modelOptions(for: provider).map { ($0.id, $0.label) },
                           selection: Binding(get: { providers.model(for: provider) },
                                              set: { mode == .subscription ? settings.setCliModel($0, for: provider) : settings.setApiModel($0, for: provider) }),
                           width: 280)
                Spacer()
                Button("Use for Assistant") { settings.agentProvider = provider }
                    .disabled(settings.agentProvider == provider)
                Button("Use for Dictation") { settings.polishEngine = VOPolishEngine(rawValue: provider.rawValue) ?? .local }
                    .disabled(settings.polishEngine.provider == provider)
            }
            .buttonStyle(.bordered)

            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(provider.supportsSubscription ? "Plan usage" : "Spending").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    VOPlanUsageView(usage: providers.planUsage[provider])
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Used by Notchwise").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    let t = providers.totals(for: provider)
                    Text("\(providers.todayRequests(provider)) requests today · \(t.requests) in 30 days")
                        .font(.caption).foregroundStyle(.secondary)
                    if t.requests > 0 {
                        Text(String(format: "Avg. %.1fs per answer", locale: .current, t.seconds / Double(t.requests)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .voInset()
        }
        .onAppear { if mode == .apiKey { providers.loadModels(provider) } }
    }

    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "terminal").foregroundStyle(.secondary).font(.caption)
                if let path = VOCLIRunner.resolve(provider.cliName) {
                    Text("Uses your \(provider.planName) through \(provider.cliDisplayName)").font(.callout)
                    Text((path as NSString).abbreviatingWithTildeInPath).font(.caption.monospaced()).foregroundStyle(.tertiary)
                } else {
                    Text("\(provider.cliDisplayName) isn't installed.").font(.callout).foregroundStyle(.orange)
                    Text(provider.installCommand).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            HStack(spacing: 10) {
                Button(status.isReady ? "Switch account" : (VOCLIRunner.resolve(provider.cliName) == nil ? "Install & sign in" : "Sign in")) {
                    providers.signIn(provider)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    providers.test(provider)
                } label: {
                    HStack(spacing: 6) {
                        if providers.testing.contains(provider) { ProgressView().controlSize(.small) }
                        Text(providers.testing.contains(provider) ? "Testing…" : "Test connection")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(providers.testing.contains(provider))
                Button("Re-check") { providers.refreshStatus(provider) }.buttonStyle(.bordered)
            }
            VOTestResultLine(result: providers.tests[provider])
            if provider == .claude {
                VOToggleRow(title: "Keep Claude ready for instant replies",
                            caption: "Holds one pre-started Claude process (about 350 MB) so answers begin in under a second.",
                            isOn: $settings.keepClaudeWarm)
                    .padding(.top, 2)
            }
        }
    }
}

/// A provider's API keys, in the order requests try them, and the field
/// that adds another.
struct VOAPIKeyList: View {
    let provider: VOProviderID
    @ObservedObject private var keys = VOAPIKeys.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @State private var newName = ""
    @State private var newKey = ""
    @State private var addError: String?
    @State private var removing: VOAPIKey?

    var body: some View {
        let list = keys.list(provider)
        VStack(alignment: .leading, spacing: 12) {
            Text("Pay-as-you-go with your own keys, kept in this Mac's keychain. With more than one, Notchwise moves on to the next key when one is refused, out of credit or rate-limited.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !list.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, key in
                        VOAPIKeyRow(provider: provider, key: key, position: i, count: list.count,
                                    inUse: keys.lastUsed[provider] == key.account) { removing = key }
                        if i < list.count - 1 { Divider().padding(.leading, 34) }
                    }
                }
                .padding(.vertical, 4)
                .voInset()
            }

            HStack(spacing: 8) {
                VOTextField(placeholder: "Name (optional)", text: $newName).frame(width: 150)
                VOTextField(placeholder: list.isEmpty ? "Paste a key — \(provider.apiKeyPlaceholder)" : "Paste another key",
                            text: $newKey, secure: true)
                    .onSubmit(add)
                Button(list.isEmpty ? "Add key" : "Add another", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(newKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let addError {
                Text(addError).font(.caption).foregroundStyle(.orange)
            }
            HStack(spacing: 10) {
                Button { NSWorkspace.shared.open(provider.apiKeyHelpURL) } label: {
                    Label("Get a key", systemImage: "arrow.up.right.square")
                }
                Button {
                    providers.test(provider)
                } label: {
                    HStack(spacing: 6) {
                        if providers.testing.contains(provider) { ProgressView().controlSize(.small) }
                        Text(providers.testing.contains(provider) ? "Testing…" : list.count > 1 ? "Test in order" : "Test connection")
                    }
                }
                .disabled(list.isEmpty || providers.testing.contains(provider))
            }
            .buttonStyle(.bordered)
            VOTestResultLine(result: providers.tests[provider])
        }
        .alert("Remove “\(removing?.name ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Remove", role: .destructive) {
                if let key = removing {
                    keys.remove(key.account, from: provider)
                    providers.refreshStatus(provider)
                }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text("The key is deleted from this Mac's keychain. It still works at \(provider.displayName) until you revoke it there.")
        }
    }

    private func add() {
        switch keys.add(newKey, name: newName, to: provider) {
        case .added:
            newKey = ""
            newName = ""
            addError = nil
            providers.refreshStatus(provider)
            providers.loadModels(provider, force: true)
        case .empty: break
        case .duplicate: addError = "That key is already saved."
        case .keychainRefused: addError = "The keychain didn't accept the key. Try again, or check Keychain Access."
        }
    }
}

/// One saved key: its place in the order, its name, the end of the key, how
/// it last fared, and its own test.
struct VOAPIKeyRow: View {
    let provider: VOProviderID
    let key: VOAPIKey
    let position: Int
    let count: Int
    let inUse: Bool
    let onRemove: () -> Void
    @ObservedObject private var keys = VOAPIKeys.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @State private var name = ""
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text("\(position + 1)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                TextField("Name", text: $name)
                    .textFieldStyle(.plain)
                    .focused($editing)
                    .onSubmit(commit)
                    .frame(maxWidth: 180)
                Text(key.hint).font(.caption.monospaced()).foregroundStyle(.tertiary)
                if inUse && key.failure == nil { VOBadge("IN USE", color: .green) }
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    if let note = key.note(at: context.date) {
                        Text(note).font(.caption).foregroundStyle(.orange).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                Button {
                    providers.testKey(provider, key.account)
                } label: {
                    if providers.testingKeys.contains(key.account) { ProgressView().controlSize(.small) } else { Text("Test") }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(providers.testingKeys.contains(key.account))
                Group {
                    Button { keys.move(key.account, by: -1, in: provider) } label: { Image(systemName: "chevron.up") }
                        .disabled(position == 0)
                        .help("Try this key earlier")
                    Button { keys.move(key.account, by: 1, in: provider) } label: { Image(systemName: "chevron.down") }
                        .disabled(position == count - 1)
                        .help("Try this key later")
                    Button(action: onRemove) { Image(systemName: "trash") }
                        .help("Remove this key")
                }
                .buttonStyle(.borderless)
            }
            if let t = providers.keyTests[key.account] {
                VOTestResultLine(result: t).padding(.leading, 28)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .onAppear { name = key.name }
        .onChange(of: key.name) { _, new in if !editing { name = new } }
        .onChange(of: editing) { _, now in if !now { commit() } }
    }

    private func commit() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { name = key.name } else if n != key.name { keys.rename(key.account, to: n, in: provider) }
    }
}

/// "Connected — answered in 0.8s", or what went wrong.
struct VOTestResultLine: View {
    let result: VOTestResult?

    var body: some View {
        if let t = result {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: t.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundStyle(t.ok ? .green : .orange)
                Text(t.ok ? "Connected — answered in \(String(format: "%.1f", locale: .current, t.seconds))s" : t.message)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .font(.caption)
        }
    }
}

struct VOMacAppsGrid: View {
    @ObservedObject private var settings = VOSettings.shared

    private let apps: [(name: String, desc: String, bundle: String?, cap: VOAssistantCapability)] = [
        ("Messages", "Send iMessages to your contacts", "com.apple.MobileSMS", .messages),
        ("Mail", "Write and send email", "com.apple.mail", .email),
        ("Calendar", "View and create calendar events", "com.apple.iCal", .calendar),
        ("Reminders", "Create and complete reminders", "com.apple.reminders", .reminders),
        ("Notes", "Create and append notes", "com.apple.Notes", .notes),
        ("Finder", "Search, read and organize files", "com.apple.finder", .findFiles),
        ("Safari", "Search the web and open links", "com.apple.Safari", .webSearch),
        ("Shortcuts", "Run your automations by voice", "com.apple.shortcuts", .shortcuts),
        ("Claude Code", "Run coding tasks with the Claude Code CLI", "com.apple.Terminal", .claudeCode),
        ("Any app", "Open apps, folders and websites by name", "com.apple.launchpad.launcher", .openApps),
    ]

    var body: some View {
        let connected = apps.filter { settings.isEnabled($0.cap) }
        let available = apps.filter { !settings.isEnabled($0.cap) }
        VStack(alignment: .leading, spacing: 14) {
            if !connected.isEmpty {
                VOSectionLabel(text: "Connected")
                grid(connected)
            }
            if !available.isEmpty {
                VOSectionLabel(text: "Available")
                grid(available)
            }
            Text("Assistant Mode asks before anything is sent, booked or changed. macOS will ask you once per app to allow Notchwise to control it.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func grid(_ items: [(name: String, desc: String, bundle: String?, cap: VOAssistantCapability)]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(items, id: \.name) { a in
                HStack(spacing: 12) {
                    VOAppIconView(bundleID: a.bundle, symbol: a.cap.symbol, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.body.weight(.semibold))
                        Text(a.desc).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    VOToggle(isOn: Binding(get: { settings.isEnabled(a.cap) }, set: { settings.setEnabled(a.cap, $0) }))
                }
                .padding(12)
                .voCardBackground(radius: 14)
            }
        }
    }
}
