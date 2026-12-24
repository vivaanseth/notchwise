// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/OnboardingView.swift) into Vorssaint + VoiceOS.

import SwiftUI

struct VOOnboardingView: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var perms = VOPermissions.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @State private var step = 0
    @State private var tryText = ""

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                card
                    .frame(width: 600)
                    .id(step)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .trailing)), removal: .opacity))
                Spacer(minLength: 20)
                dots.padding(.bottom, 34)
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.3), value: step)
        .onAppear {
            perms.startPolling()
            providers.refreshAll()
        }
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { i in
                Capsule().fill(i == step ? Color.accentColor : Color.primary.opacity(0.18)).frame(width: i == step ? 22 : 7, height: 7)
            }
        }
    }

    @ViewBuilder private var card: some View {
        VStack(spacing: 22) {
            switch step {
            case 0: welcome
            case 1: permissions
            case 2: connect
            case 3: aboutYou
            default: tryIt
            }
        }
        .padding(32)
        .voCardBackground(radius: 20)
    }

    private func nav(_ title: String = "Continue", enabled: Bool = true, skip: Bool = false) -> some View {
        HStack {
            if step > 0 {
                Button("Back") { step -= 1 }.buttonStyle(.bordered)
            }
            Spacer()
            if skip {
                Button("Skip for now") { step += 1 }.buttonStyle(.plain).foregroundColor(Color.secondary).font(.body)
            }
            Button(title) {
                if step >= 4 { settings.onboardingDone = true } else { step += 1 }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!enabled)
        }
        .padding(.top, 6)
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            NotchwiseIcon(size: 96).padding(.top, 6)
            Text("Welcome to Notchwise").font(.title2.bold())
            Text("Your voice, at your fingertips").font(.headline).foregroundColor(Color.secondary)
            Text("Dictate anywhere, edit by voice, and ask an assistant that can see your screen and act in your apps — running on this Mac with the AI plans you already have.")
                .font(.body).foregroundColor(Color.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Get started") { step = 1 }.buttonStyle(.borderedProminent).padding(.top, 6)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Give Notchwise a voice", "macOS asks you to allow each of these once.")
            permRow("mic.fill", "Microphone", "So Notchwise can hear you.", perms.microphone) { perms.requestMicrophone() }
            permRow("waveform", "Speech Recognition", "On-device transcription — nothing is uploaded.", perms.speech) { perms.requestSpeech() }
            permRow("accessibility", "Accessibility", "To notice fn / ⌘ and type text into your apps.", perms.accessibility) { perms.requestAccessibility() }
            permRow("rectangle.dashed.badge.record", "Screen Recording (optional)", "Lets the assistant see what you're pointing at.", perms.screen) { perms.requestScreen() }
            HStack(spacing: 10) {
                Image(systemName: "globe").foregroundColor(Color.secondary)
                Text("Tip: in Keyboard settings set “Press 🌐 key to” → Do Nothing, so fn is free for dictation.")
                    .font(.caption).foregroundColor(Color.secondary)
                Spacer()
                Button("Open") { VOSystemSettings.openKeyboard() }.buttonStyle(.bordered)
            }
            nav(enabled: true, skip: !(perms.microphone && perms.accessibility))
        }
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Connect your AI", "Notchwise runs on a free local model. Optionally connect Claude, ChatGPT or Gemini for the occasional hard request — it uses the plan you already pay for.")
            ForEach(VOProviderID.allCases.filter { $0.isLocal || $0.supportsSubscription }) { p in
                let st = providers.status[p] ?? .unknown
                HStack(spacing: 14) {
                    VOProviderLogo(provider: p, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.displayName).font(.body.weight(.semibold))
                        HStack(spacing: 6) {
                            VOStatusDot(color: st.color)
                            Text(st.label).font(.caption).foregroundColor(Color.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    if settings.agentProvider == p {
                        Text("Default").font(.caption.weight(.semibold)).foregroundColor(Color.accentColor)
                    } else {
                        Button("Make default") { settings.agentProvider = p; if settings.polishEngine != .local { settings.polishEngine = VOPolishEngine(rawValue: p.rawValue) ?? .ollama } }
                            .buttonStyle(.plain).font(.caption).foregroundColor(Color.secondary)
                    }
                    Button(st.isReady ? "Test" : (p.isLocal ? (VOLocalModels.isInstalled ? "Set up" : "Get Ollama") : "Sign in")) { st.isReady ? providers.test(p) : providers.signIn(p) }
                        .buttonStyle(.bordered)
                }
                .padding(12)
                .voInset()
                if let t = providers.tests[p] {
                    Text(t.ok ? "✓ \(p.displayName) answered in \(String(format: "%.1f", locale: .current, t.seconds))s" : t.message)
                        .font(.caption).foregroundColor(t.ok ? Color.green : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Button("Re-check sign-in") { providers.refreshAll() }.buttonStyle(.plain).font(.caption).foregroundColor(Color.accentColor)
                Spacer()
                Text("API keys, also for OpenRouter, Groq and Mistral, go in Apps.")
                    .font(.caption).foregroundColor(Color.secondary)
            }
            nav(skip: true)
        }
    }

    private var aboutYou: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("What should Notchwise call you?", "Used for greetings and to sign off emails you dictate.")
            HStack(spacing: 12) {
                VOTextField(placeholder: "First name", text: $settings.firstName)
                VOTextField(placeholder: "Last name", text: $settings.lastName)
            }
            nav()
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Press").font(.title2.bold())
                VOKeyCap(label: settings.dictationTrigger.displayLabel(customShortcut: settings.dictationCustomShortcut), size: 16, onPage: true)
                Text("and start speaking.").font(.title2.bold())
            }
            Text("Click in the box, hold the key, say something, and let go.").font(.body).foregroundColor(Color.secondary)
            TextEditor(text: $tryText)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(12)
                .frame(height: 120)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(VOStyle.separator, lineWidth: 1))
            HStack(spacing: 8) {
                Text("Then open the island and hold").foregroundColor(Color.secondary)
                VOKeyCap(label: settings.agentTrigger.keycap, onPage: true)
                Text("(\(settings.agentTrigger.label)) to ask the assistant anything.").foregroundColor(Color.secondary)
            }
            .font(.body)
            nav("Finish")
        }
    }

    private func title(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.title2.bold())
            Text(s).font(.body).foregroundColor(Color.secondary)
        }
        .padding(.bottom, 4)
    }

    private func permRow(_ symbol: String, _ name: String, _ desc: String, _ granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            VOIconTile(symbol: symbol, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(.semibold))
                Text(desc).font(.caption).foregroundColor(Color.secondary)
            }
            Spacer()
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill").font(.caption.weight(.medium)).foregroundColor(Color.green)
            } else {
                Button("Allow", action: action).buttonStyle(.borderedProminent)
            }
        }
    }
}
