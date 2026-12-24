// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Handy's speech engine, built into Notchwise. Handy (github.com/cjpais/Handy,
/// MIT License, Copyright (c) 2025 CJ Pais) hears with NVIDIA's Parakeet
/// through the transcribe-cpp library; Notchwise carries the same engine as
/// its helper, `notchwise-speech` (Sources/SpeechEngine), and the same model,
/// so nothing of the Handy app has to run. The helper holds the model while
/// the person talks and streams words back; it is let go after five idle
/// minutes, as Handy unloads its model.
enum VOHandy {
    static let modelFileName = "parakeet-unified-en-0.6b-Q8_0.gguf"
    static let modelSizeLabel = "731 MB"
    static let downloadURL = URL(string: "https://huggingface.co/handy-computer/parakeet-unified-en-0.6b-gguf/resolve/main/\(modelFileName)")!

    static var helperURL: URL? { Bundle.main.url(forAuxiliaryExecutable: "notchwise-speech") }
    static var hasHelper: Bool { helperURL.map { FileManager.default.isExecutableFile(atPath: $0.path) } ?? false }
    static var isAvailable: Bool { hasHelper && modelURL != nil }

    /// The model: Notchwise's own copy, or the one Handy already downloaded,
    /// read where it is rather than copied.
    static var modelURL: URL? {
        let manager = FileManager.default
        let own = VOStorage.modelsDirectory.appendingPathComponent(modelFileName)
        if manager.fileExists(atPath: own.path) { return own }
        let home = manager.homeDirectoryForCurrentUser
        let snapshots = home.appendingPathComponent(".cache/huggingface/hub/models--handy-computer--parakeet-unified-en-0.6b-gguf/snapshots")
        for snapshot in (try? manager.contentsOfDirectory(atPath: snapshots.path)) ?? [] {
            let file = snapshots.appendingPathComponent(snapshot).appendingPathComponent(modelFileName)
            if manager.fileExists(atPath: file.resolvingSymlinksInPath().path) { return file }
        }
        let handy = home.appendingPathComponent("Library/Application Support/com.pais.handy/models/\(modelFileName)")
        return manager.fileExists(atPath: handy.path) ? handy : nil
    }

    // MARK: The Handy app, no longer driven

    /// Notchwise once drove the Handy app through a transcription hook in
    /// Handy's folder; that hook goes, and a hook of the person's own that it
    /// had set aside comes back.
    static func removeAppHook() {
        let manager = FileManager.default
        let hooks = manager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.pais.handy/hooks", isDirectory: true)
        let hook = hooks.appendingPathComponent("transcription")
        let own = hooks.appendingPathComponent("transcription.user")
        try? manager.removeItem(at: hooks.appendingPathComponent(".notchwise-request"))
        try? manager.removeItem(at: VOStorage.directory.appendingPathComponent("handy-inbox", isDirectory: true))
        guard let script = try? String(contentsOf: hook, encoding: .utf8), script.contains("# notchwise-handy-hook") else { return }
        try? manager.removeItem(at: hook)
        if manager.fileExists(atPath: own.path) { try? manager.moveItem(at: own, to: hook) }
        if (try? manager.contentsOfDirectory(atPath: hooks.path))?.isEmpty == true { try? manager.removeItem(at: hooks) }
    }
}

/// The helper process and the one listening it serves. Requests go out one
/// at a time on a serial queue, each answered by one line, so a feed sent
/// while the model still loads simply waits its turn.
final class VOHandyEngine: @unchecked Sendable {
    static let shared = VOHandyEngine()

    struct Heard {
        let committed: String
        let tentative: String
        var text: String { [committed, tentative].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    /// How long the model stays loaded with nothing said, as Handy's default.
    static let idleUnload: TimeInterval = 5 * 60

    private let queue = DispatchQueue(label: "com.vorssaint.voiceos.speech", qos: .userInitiated)
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var pending = Data()
    private var loaded: URL?
    private var idle: DispatchWorkItem?

    // MARK: Listening

    /// Loads the model when it is not loaded yet and starts a listening.
    func begin(vocabulary: [String]) async -> Bool {
        await call { engine in
            guard engine.ensureLoaded() else { return false }
            return engine.send(["op": "begin", "vocabulary": vocabulary])?["ok"] as? Bool ?? false
        }
    }

    /// More of the recording; the words so far when they changed.
    func feed(_ samples: [Float]) async -> Heard? {
        guard !samples.isEmpty else { return nil }
        let pcm = samples.withUnsafeBufferPointer { Data(buffer: $0) }.base64EncodedString()
        return await call { engine in
            guard let reply = engine.send(["op": "feed", "pcm": pcm]),
                  let committed = reply["committed"] as? String else { return nil }
            return Heard(committed: committed, tentative: reply["tentative"] as? String ?? "")
        }
    }

    /// The final text, nil when the helper failed.
    func finish() async -> String? {
        await call { engine in
            defer { engine.scheduleUnload() }
            return engine.send(["op": "finish"])?["text"] as? String
        }
    }

    func cancel() {
        queue.async { [self] in
            _ = send(["op": "cancel"])
            scheduleUnload()
        }
    }

    /// Lets the model go now, as the app quits.
    func stop() {
        queue.sync { shutDown() }
    }

    // MARK: The helper

    private func call<T>(_ work: @escaping (VOHandyEngine) -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                idle?.cancel()
                continuation.resume(returning: work(self))
            }
        }
    }

    private func ensureLoaded() -> Bool {
        guard let model = VOHandy.modelURL, let helper = VOHandy.helperURL else { return false }
        if process?.isRunning == true, loaded == model { return true }
        shutDown()
        let process = Process()
        process.executableURL = helper
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        self.process = process
        input = stdin.fileHandleForWriting
        output = stdout.fileHandleForReading
        pending = Data()
        guard let reply = send(["op": "load", "model": model.resolvingSymlinksInPath().path]), reply["ok"] as? Bool == true else {
            shutDown()
            return false
        }
        loaded = model
        return true
    }

    /// One request and its reply line; nil when the helper is gone.
    private func send(_ request: [String: Any]) -> [String: Any]? {
        guard process?.isRunning == true, let input, let output,
              var line = try? JSONSerialization.data(withJSONObject: request) else { return nil }
        line.append(0x0A)
        do { try input.write(contentsOf: line) } catch {
            shutDown()
            return nil
        }
        while true {
            if let end = pending.firstIndex(of: 0x0A) {
                let reply = pending[pending.startIndex..<end]
                pending.removeSubrange(pending.startIndex...end)
                return (try? JSONSerialization.jsonObject(with: reply)) as? [String: Any]
            }
            let chunk = output.availableData
            if chunk.isEmpty {
                shutDown()
                return nil
            }
            pending.append(chunk)
        }
    }

    private func scheduleUnload() {
        idle?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.shutDown() }
        idle = work
        queue.asyncAfter(deadline: .now() + Self.idleUnload, execute: work)
    }

    /// Closing stdin ends the helper, and the model's memory with it.
    private func shutDown() {
        idle?.cancel()
        idle = nil
        try? input?.close()
        try? output?.close()
        if let running = process, running.isRunning {
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if running.isRunning { running.terminate() } }
        }
        process = nil
        input = nil
        output = nil
        loaded = nil
        pending = Data()
    }
}

/// Downloads Handy's Parakeet model into Notchwise's models folder, for a Mac
/// that does not have it from Handy already.
@MainActor
final class VOHandyModelDownload: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = VOHandyModelDownload()
    @Published var progress: Double?
    @Published var error: String?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)

    func start() {
        guard progress == nil else { return }
        error = nil
        progress = 0
        session.downloadTask(with: VOHandy.downloadURL).resume()
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                                totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let fraction = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        MainActor.assumeIsolated { progress = fraction }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        // Moved before the temporary file is deleted.
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent("parakeet-\(downloadTask.taskIdentifier).gguf")
        try? FileManager.default.removeItem(at: staged)
        try? FileManager.default.moveItem(at: location, to: staged)
        MainActor.assumeIsolated {
            if status == 200 {
                let destination = VOStorage.modelsDirectory.appendingPathComponent(VOHandy.modelFileName)
                try? FileManager.default.removeItem(at: destination)
                do { try FileManager.default.moveItem(at: staged, to: destination) } catch {
                    try? FileManager.default.removeItem(at: staged)
                    self.error = error.localizedDescription
                }
            } else {
                try? FileManager.default.removeItem(at: staged)
                error = "Download failed (HTTP \(status))"
            }
            progress = nil
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        MainActor.assumeIsolated {
            self.error = error.localizedDescription
            progress = nil
        }
    }
}
