// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/DictationSettingsView.swift) into Vorssaint + VoiceOS.

import SwiftUI

struct VODictationSettingsView: View {
    @ObservedObject private var settings = VOSettings.shared
    @ObservedObject private var providers = VOProviderManager.shared
    @ObservedObject private var downloader = VOModelDownloader.shared
    @ObservedObject private var handyDownload = VOHandyModelDownload.shared
    @State private var newSpoken = ""
    @State private var newWritten = ""
    @State private var mics: [VOAudioDevices.Device] = []
    @State private var modelsTick = 0
    @State private var customShortcutError: String?

    private let languages: [(String, String)] = [
        ("en-US", "English (US)"), ("en-GB", "English (UK)"), ("en-AU", "English (Australia)"), ("en-IN", "English (India)"),
        ("es-ES", "Español"), ("es-MX", "Español (México)"), ("fr-FR", "Français"), ("de-DE", "Deutsch"), ("it-IT", "Italiano"),
        ("pt-BR", "Português (Brasil)"), ("ja-JP", "日本語"), ("ko-KR", "한국어"), ("zh-CN", "中文 (简体)"), ("nl-NL", "Nederlands"),
    ]

    var body: some View {
        VOPageScaffold(title: "Dictation") {
            VOCard {
                toggleRow("Use dictation", "Hold the key, speak, let go. Off: the key no longer listens and stays free for other apps; the Assistant key still works.", $settings.dictationEnabled)
                VOCardHeader(symbol: "keyboard", title: "Shortcut", subtitle: "Hold the key, speak, let go. Your words land wherever the cursor is.") {
                    VOSegmentedPill(options: VODictationTrigger.allCases.map { ($0, $0.label) }, selection: $settings.dictationTrigger)
                }
                if settings.dictationTrigger == .custom {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Custom shortcut").font(.body)
                            Text("Use a key combination (like ⌥Space or ⌃⇧D) or a function key (F1–F20).")
                                .font(.caption).foregroundColor(Color.secondary)
                        }
                        Spacer()
                        ShortcutRecorderButton(
                            shortcut: settings.dictationCustomShortcut ?? GlobalShortcut(keyCode: 49, modifiers: [.option]),
                            isEnabled: true,
                            waitingTitle: "Press keys…",
                            emptyTitle: settings.dictationCustomShortcut == nil ? "Record shortcut" : nil,
                            clearAction: {
                                settings.customDictationShortcut = ""
                                customShortcutError = nil
                            },
                            notCapturedAction: {
                                customShortcutError = "That shortcut was handled by macOS before Notchwise saw it."
                            },
                            recordingChanged: { recording in
                                if recording { customShortcutError = nil }
                            },
                            invalidAction: {
                                customShortcutError = "Include ⌃, ⌥ or ⌘ with a key, or choose a function key (F1–F20)."
                            },
                            captureAction: { shortcut in
                                settings.customDictationShortcut = shortcut.storageValue
                                customShortcutError = nil
                            }
                        )
                        .frame(width: 140)
                    }
                    if let customShortcutError {
                        Label(customShortcutError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundColor(Color.orange)
                    } else if let shortcut = settings.dictationCustomShortcut, let note = VOHotkeyConflicts.note(for: shortcut) {
                        Label(note, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundColor(Color.orange)
                    }
                }
                if let note = VOHotkeyConflicts.note(for: settings.dictationTrigger.keyCodes) {
                    Label(note, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(Color.orange)
                }
                toggleRow("Double-tap for hands-free", "Tap the key twice to keep listening, tap once more to finish.", $settings.doubleTapHandsFree)
                toggleRow("Show the bar while dictating", "The small waveform bar at the bottom of the screen while you dictate. Off hides it; dictation still works.", $settings.showDictationPill)
                if settings.dictationTrigger == .fn {
                    HStack(spacing: 12) {
                        Image(systemName: "globe").foregroundColor(Color.secondary)
                        Text("Set System Settings → Keyboard → “Press 🌐 key to” to **Do Nothing** so the fn key doesn't open the emoji picker.")
                            .font(.caption).foregroundColor(Color.secondary)
                        Spacer()
                        Button("Open Keyboard Settings") { VOSystemSettings.openKeyboard() }.buttonStyle(.bordered)
                    }
                }
            }

            VOCard {
                VOCardHeader(symbol: "waveform", title: "Speech recognition", subtitle: "Runs entirely on this Mac — your audio never leaves it.") {
                    VOSegmentedPill(options: VOSpeechEngine.available.map { ($0, $0.label) }, selection: $settings.speechEngine)
                }
                Text(settings.speechEngine.detail).font(.caption).foregroundColor(Color.secondary)
                HStack {
                    Text("Language").font(.body)
                    Spacer()
                    VODropdown(options: languages, selection: $settings.languageCode, width: 220)
                }
                if settings.speechEngine == .apple {
                    toggleRow("Check with Whisper",
                              VOWhisper.binary == nil || VOWhisper.availableModel() == nil
                                ? "Install whisper-cpp and a Whisper model to hear names and rare words better."
                                : "Words appear live; Whisper then hears the recording again for the final text.",
                              $settings.refineWithWhisper)
                }
                if settings.speechEngine == .whisper { whisperSection }
                if settings.speechEngine == .handy { handySection }
            }

            VOCard {
                VOCardHeader(symbol: "wand.and.stars", title: "AI polish",
                           subtitle: "Removes filler, fixes grammar and formats for the app you're in. Local AI keeps it free and on this Mac.")
                HStack {
                    Text("Cleans up with")
                    Spacer()
                    VODropdown(options: VOPolishEngine.allCases.map { ($0, $0.label) }, selection: $settings.polishEngine, width: 220)
                }
                if let p = settings.polishEngine.provider {
                    let st = providers.status[p] ?? .unknown
                    HStack(spacing: 8) {
                        VOStatusDot(color: st.color)
                        Text("\(p.displayName): \(st.label)").font(.caption).foregroundColor(Color.secondary)
                        if !st.isReady {
                            Button("Connect") { VOMainWindow.show(.apps) }.buttonStyle(.plain).foregroundColor(Color.accentColor).font(.caption.weight(.semibold))
                        }
                    }
                    Text(p.isLocal
                         ? "Phrases under six words skip the model entirely. If the local model is slow, the basic cleanup goes in instead so you're never waiting."
                         : "If \(p.displayName) is slow or unavailable, Notchwise inserts the on-device cleanup instead so you're never stuck.")
                        .font(.caption).foregroundColor(VOStyle.tertiary)
                }
                toggleRow("Remove filler words", "Drops um, uh, repeated words and false starts.", $settings.removeFillers)
                toggleRow("Write to fit the app", "Emails get greetings and sign-offs, chats stay casual, notes become lists.", $settings.appAwareStyle)
                toggleRow("Sound effects", "A soft tick when listening starts and stops.", $settings.playSounds)
            }

            VOCard {
                VOCardHeader(symbol: "mic", title: "Microphone") {
                    VODropdown(options: [("", "System default")] + mics.map { ($0.id, $0.name) },
                               selection: $settings.microphoneUID, width: 260)
                }
            }

            VOCard {
                VOCardHeader(symbol: "character.book.closed", title: "Dictionary",
                           subtitle: "Names, products, acronyms — say them however they come out and Notchwise writes them your way.")
                VStack(spacing: 8) {
                    ForEach(settings.dictionary) { e in
                        HStack(spacing: 12) {
                            Text("“\(e.spoken)”").font(.body).foregroundColor(Color.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.right").font(.caption).foregroundColor(VOStyle.tertiary)
                            Text(e.written).font(.body.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                            Button { settings.dictionary.removeAll { $0.id == e.id } } label: {
                                Image(systemName: "minus.circle.fill").foregroundColor(VOStyle.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .voInset(radius: 8)
                    }
                }
                HStack(spacing: 10) {
                    VOTextField(placeholder: "Sounds like… (e.g. super base)", text: $newSpoken)
                    VOTextField(placeholder: "Write it as… (e.g. Supabase)", text: $newWritten)
                    Button("Add") {
                        let w = newWritten.trimmingCharacters(in: .whitespaces)
                        guard !w.isEmpty else { return }
                        let s = newSpoken.trimmingCharacters(in: .whitespaces)
                        settings.dictionary.append(VODictionaryEntry(spoken: s.isEmpty ? w.lowercased() : s, written: w))
                        newSpoken = ""; newWritten = ""
                    }
                    .buttonStyle(.borderedProminent)
                }
                toggleRow("Learn names automatically", "Notchwise learns your apps, music and the names you type so they are spelled right. Off: it learns none and leaves your speech as heard; the dictionary above still applies.", $settings.vocabularyLearningEnabled)
            }

            VOCard {
                VOCardHeader(symbol: "lock", title: "Privacy", subtitle: "What you say stays yours.")
                toggleRow("Save transcripts on this device", "History lives only in ~/Library/Application Support.", $settings.saveHistory)
                toggleRow("Don't save audio anywhere", "Recordings are processed in memory and discarded.", .constant(true)).disabled(true)
                toggleRow("Never use my dictation to train AI models", "Only the transcript text is sent to the AI you pick, and only for cleanup.", $settings.neverTrain)
                Label("Notchwise sends no analytics or telemetry.", systemImage: "checkmark.shield")
                    .font(.caption).foregroundColor(Color.secondary)
            }
        }
        .onAppear { mics = VOAudioDevices.inputDevices() }
    }

    /// Handy's Parakeet model: found (Handy's own download counts), or a
    /// download here.
    private var handySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            let _ = modelsTick
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Parakeet (English)").font(.body.weight(.medium))
                    Text(VOHandy.modelSizeLabel).font(.caption).foregroundColor(VOStyle.tertiary)
                }
                Spacer()
                if let p = handyDownload.progress {
                    ProgressView(value: p).frame(width: 120)
                    Text("\(Int(p * 100))%").font(.caption).foregroundColor(Color.secondary).frame(width: 36)
                } else if VOHandy.modelURL != nil {
                    Label("Installed", systemImage: "checkmark.circle.fill").font(.caption).foregroundColor(Color.green)
                } else {
                    Button("Download") { handyDownload.start() }.buttonStyle(.bordered)
                }
            }
            if let err = handyDownload.error {
                Text(err).font(.caption).foregroundColor(Color.orange)
            }
            Text("Handy's engine (github.com/cjpais/Handy, MIT License) runs inside Notchwise; the Handy app isn't needed.")
                .font(.caption).foregroundColor(VOStyle.tertiary)
        }
        .padding(14)
        .voInset()
        .onChange(of: handyDownload.progress) { _, _ in modelsTick += 1 }
    }

    private var whisperSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if VOWhisper.binary == nil {
                Label("whisper-cli not found — install with: brew install whisper-cpp", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundColor(Color.orange)
            }
            let _ = modelsTick
            ForEach(VOWhisperModel.allCases) { m in
                HStack(spacing: 12) {
                    Image(systemName: settings.whisperModel == m ? "largecircle.fill.circle" : "circle")
                        .foregroundColor(settings.whisperModel == m ? Color.accentColor : VOStyle.tertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.label).font(.body.weight(.medium))
                        Text(m.sizeLabel).font(.caption).foregroundColor(VOStyle.tertiary)
                    }
                    Spacer()
                    if let p = downloader.progress[m] {
                        ProgressView(value: p).frame(width: 120)
                        Text("\(Int(p * 100))%").font(.caption).foregroundColor(Color.secondary).frame(width: 36)
                    } else if VOWhisper.modelURL(m) != nil {
                        Label("Installed", systemImage: "checkmark.circle.fill").font(.caption).foregroundColor(Color.green)
                    } else {
                        Button("Download") { downloader.download(m) }.buttonStyle(.bordered)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { settings.whisperModel = m }
                if let err = downloader.errors[m] {
                    Text(err).font(.caption).foregroundColor(Color.orange)
                }
            }
        }
        .padding(14)
        .voInset()
        .onChange(of: downloader.progress) { _, _ in modelsTick += 1 }
    }

    private func toggleRow(_ title: String, _ sub: String, _ binding: Binding<Bool>) -> some View {
        VOToggleRow(title: title, caption: sub, isOn: binding)
    }
}
