// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// A short record of what the volume mixer did with each app's tap: the
/// levels asked for, the taps built and why one failed, the engines judged
/// stalled and the ones taken down. A slider that seems to do nothing leaves
/// no trace anywhere else, and the system log is closed to most readers.
///
/// Lines go to ~/Library/Logs/Notchwise/mixer.log, which rolls over to
/// mixer.log.1 past 256 KB. The same message for the same app is written once
/// until another takes its place, so a refresh repeating a decision adds
/// nothing. Never called from an audio thread.
enum MixerEventLog {
    private static let queue = DispatchQueue(label: "com.vorssaint.mixer.log", qos: .utility)
    private static let limit = 256 * 1024
    private static var lastMessage: [String: String] = [:]
    private static let stamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullTime, .withFractionalSeconds, .withTimeZone]
        formatter.timeZone = .current
        return formatter
    }()

    static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Notchwise", isDirectory: true)
            .appendingPathComponent("mixer.log")
    }

    /// Writes `message` for `subject` (usually an app's row id) unless it
    /// repeats the last one written for that subject.
    static func note(_ subject: String, _ message: String) {
        let now = Date()
        queue.async {
            guard lastMessage[subject] != message else { return }
            lastMessage[subject] = message
            append("\(stamp.string(from: now)) \(subject): \(message)\n")
        }
    }

    private static func append(_ line: String) {
        let files = FileManager.default
        let url = self.url
        try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? files.attributesOfItem(atPath: url.path))?[.size] as? Int, size > limit {
            let previous = url.appendingPathExtension("1")
            try? files.removeItem(at: previous)
            try? files.moveItem(at: url, to: previous)
        }
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
