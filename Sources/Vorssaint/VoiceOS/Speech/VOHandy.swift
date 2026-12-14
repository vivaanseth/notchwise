// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Handy (handy.computer), the open-source dictation app, as the assistant's
/// ear. Handy records with Silero voice detection and transcribes with the
/// model chosen in it, Parakeet or Whisper, on this Mac; Notchwise starts and
/// stops it with its command-line flags and takes the text through its
/// transcription hook, so only Handy's model is ever loaded.
///
/// The hook hands text to Notchwise only for a recording Notchwise asked
/// for, marked by a request file; Handy pastes nothing then. Anything else
/// Handy hears, from its own shortcut, it pastes as always, through any hook
/// the person had before, which is kept and called.
enum VOHandy {
    static let bundleIdentifier = "com.pais.handy"
    /// How long a request may wait for its text: a model Handy unloaded
    /// while idle is loaded again first.
    static let answerTimeout: TimeInterval = 20

    static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) }
    static var isInstalled: Bool { appURL != nil }
    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    /// Its program, as the app names it ("handy").
    private static var executable: URL? { appURL.flatMap { Bundle(url: $0)?.executableURL } }
    private static let dataFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.pais.handy", isDirectory: true)
    private static var hooks: URL { dataFolder.appendingPathComponent("hooks", isDirectory: true) }
    private static var hook: URL { hooks.appendingPathComponent("transcription") }
    /// The person's own hook, kept beside ours and called for their text.
    private static var ownHook: URL { hooks.appendingPathComponent("transcription.user") }
    private static var request: URL { hooks.appendingPathComponent(".notchwise-request") }
    static var inbox: URL { VOStorage.directory.appendingPathComponent("handy-inbox", isDirectory: true) }
    private static let marker = "# notchwise-handy-hook v1"

    /// The hook in place and Handy running, hidden, so the first word is not
    /// lost to its start. Safe to call often.
    @discardableResult
    static func prepare() -> Bool {
        guard isInstalled else { return false }
        installHook()
        if !isRunning, let appURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.arguments = ["--start-hidden"]
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        }
        return true
    }

    /// Starts a recording for Notchwise; its text comes back under the id.
    static func begin() async -> String? {
        let wasRunning = isRunning
        guard prepare() else { return nil }
        // A Handy just started takes a moment to take its flags.
        for _ in 0..<50 where !isRunning { try? await Task.sleep(nanoseconds: 100_000_000) }
        guard isRunning else { return nil }
        if !wasRunning { try? await Task.sleep(nanoseconds: 1_500_000_000) }
        let id = UUID().uuidString
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: inbox.appendingPathComponent("\(id).txt"))
        guard (try? Data(id.utf8).write(to: request, options: .atomic)) != nil else { return nil }
        run("--toggle-transcription")
        return id
    }

    /// Stops the recording and waits for Handy's text, nil when none comes.
    static func finish(_ id: String) async -> String? {
        run("--toggle-transcription")
        let answer = inbox.appendingPathComponent("\(id).txt")
        let deadline = Date().addingTimeInterval(answerTimeout)
        while Date() < deadline {
            if let data = try? Data(contentsOf: answer) {
                try? FileManager.default.removeItem(at: answer)
                return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        clearRequest(id)
        return nil
    }

    /// Ends Notchwise's recording without text; a recording of the person's
    /// own, from Handy's shortcut, is left alone.
    static func cancel(_ id: String?) {
        guard let id else { return }
        run("--cancel")
        clearRequest(id)
    }

    /// The request file goes once its recording is over, so Handy's next
    /// text, from its own shortcut, is pasted as usual.
    private static func clearRequest(_ id: String) {
        guard let current = try? String(contentsOf: request, encoding: .utf8), current == id else { return }
        try? FileManager.default.removeItem(at: request)
    }

    /// Sends a flag to the running Handy, which passes it on and exits.
    private static func run(_ flag: String) {
        guard let executable else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [flag]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// Writes the hook, keeping a hook of the person's own as theirs.
    static func installHook() {
        let manager = FileManager.default
        try? manager.createDirectory(at: hooks, withIntermediateDirectories: true)
        if let existing = try? String(contentsOf: hook, encoding: .utf8) {
            if existing.contains(marker) { return }
            if !manager.fileExists(atPath: ownHook.path) { try? manager.moveItem(at: hook, to: ownHook) }
        }
        let script = """
        #!/bin/bash
        \(marker)
        # Hands Handy's text to Notchwise for a recording Notchwise asked for,
        # pasting nothing; anything else is pasted as usual, through the
        # person's own hook (transcription.user) when they have one.
        dir="$HOME/Library/Application Support/com.pais.handy/hooks"
        request="$dir/.notchwise-request"
        inbox="$HOME/Library/Application Support/VoiceOS Clone/handy-inbox"
        text="$(/bin/cat)"
        if [ -f "$request" ]; then
          age=$(( $(/bin/date +%s) - $(/usr/bin/stat -f %m "$request") ))
          if [ "$age" -lt 120 ]; then
            id="$(/bin/cat "$request")"
            /bin/rm -f "$request"
            /bin/mkdir -p "$inbox"
            printf '%s' "$text" > "$inbox/.$id.tmp" && /bin/mv "$inbox/.$id.tmp" "$inbox/$id.txt"
            exit 0
          fi
          /bin/rm -f "$request"
        fi
        if [ -x "$dir/transcription.user" ]; then
          printf '%s' "$text" | "$dir/transcription.user"
        else
          printf '%s' "$text"
        fi

        """
        guard (try? script.write(to: hook, atomically: true, encoding: .utf8)) != nil else { return }
        try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
    }
}
