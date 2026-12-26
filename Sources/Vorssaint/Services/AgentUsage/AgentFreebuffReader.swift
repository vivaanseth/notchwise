// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SQLite3

/// Reads Freebuff Desktop sessions from its per-project SQLite stores
/// (`~/.config/freebuff-desktop/projects/<project>/desktop-v2.db`). One
/// database holds many threads, so each row names its thread. Only counters,
/// model names, timestamps, folder names and turn states leave the database:
/// prompts, replies and tool records stay unread.
enum AgentFreebuffReader {
    static let database = "desktop-v2.db"
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// When the database or its write-ahead log last changed; nil when there
    /// is no database.
    static func modified(_ path: String) -> Date? {
        var info = stat()
        guard stat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        var wal = stat()
        let walModified = stat(path + "-wal", &wal) == 0 ? date(wal.st_mtimespec) : .distantPast
        return max(date(info.st_mtimespec), walModified)
    }

    private static func date(_ time: timespec) -> Date {
        Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }

    /// Reads the messages saved since the last read, or since `horizon` on a
    /// first read, and hands over one small JSON row for each message and one
    /// for each thread whose state matters. `cursor.offset` holds the last
    /// message `seq` read.
    static func readAppended(_ cursor: AgentLogCursor, since horizon: Date = .distantPast,
                             shouldContinue: () -> Bool = { true }, line: (Data) -> Void) {
        guard shouldContinue() else { return }
        var info = stat()
        guard stat(cursor.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return }
        let identity = UInt64(info.st_ino)

        // A replaced database is a different store: start over and forget
        // what the parser tracked for the old one.
        if identity != cursor.identity {
            let replaced = cursor.identity != 0
            cursor.identity = identity
            cursor.offset = 0
            cursor.state = AgentLogState()
            if replaced { line(Data(#"{"type":"reset"}"#.utf8)) }
        }
        cursor.modified = modified(cursor.path) ?? date(info.st_mtimespec)

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(cursor.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else { return }
        sqlite3_busy_timeout(db, 2000)
        let threadColumns = Set(columns(db, "threads"))
        let messageColumns = Set(columns(db, "messages"))
        guard threadColumns.contains("id"), messageColumns.contains("seq"), messageColumns.contains("thread_id"),
              messageColumns.contains("role"), messageColumns.contains("ts") else { return }

        let floor = Int64(max(0, horizon.timeIntervalSince1970) * 1000)
        if cursor.offset == 0, floor > 0 {
            // History older than the island keeps is passed over by its time.
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT coalesce(max(seq), 0) FROM messages WHERE ts < ?", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_int64(stmt, 1, floor)
                if sqlite3_step(stmt) == SQLITE_ROW { cursor.offset = UInt64(max(0, sqlite3_column_int64(stmt, 0))) }
            }
            sqlite3_finalize(stmt)
        }

        let stateCol = threadColumns.contains("turn_state") ? "t.turn_state" : "NULL"
        let outcomeCol = threadColumns.contains("last_turn_outcome") ? "t.last_turn_outcome" : "NULL"
        let updatedCol = threadColumns.contains("updated_at") ? "t.updated_at"
            : (threadColumns.contains("created_at") ? "t.created_at" : "0")
        let modelCol = threadColumns.contains("model") ? "t.model" : "NULL"
        let projectCol = threadColumns.contains("project_path") ? "t.project_path" : "''"
        let metricsCol = messageColumns.contains("metrics_json") ? "m.metrics_json" : "NULL"
        let harnessModel = threadColumns.contains("harness_state")
            ? "CASE WHEN json_valid(t.harness_state) THEN json_extract(t.harness_state, '$.inference.model') END"
            : "NULL"

        struct ThreadState {
            var project: String
            var model: String
            var state: String
            var completed: Bool
            var updated: Int64
        }
        var threads: [String: ThreadState] = [:]
        var touched = Set<String>()

        let selectMessages = """
        SELECT m.seq, m.thread_id, m.role, m.ts, \(metricsCol), \(projectCol), \(modelCol), \(harnessModel),
            \(stateCol), \(updatedCol), \(outcomeCol)
        FROM messages m JOIN threads t ON t.id = m.thread_id
        WHERE m.seq > ? AND m.ts >= ? AND m.role IN ('user', 'assistant')
        ORDER BY m.seq
        """
        var messageStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, selectMessages, -1, &messageStmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(messageStmt) }
            sqlite3_bind_int64(messageStmt, 1, Int64(cursor.offset))
            sqlite3_bind_int64(messageStmt, 2, floor)
            while shouldContinue() && sqlite3_step(messageStmt) == SQLITE_ROW {
                let seq = sqlite3_column_int64(messageStmt, 0)
                guard let id = text(messageStmt, 1), let role = text(messageStmt, 2) else { continue }
                cursor.offset = UInt64(max(0, seq))
                let ts = sqlite3_column_int64(messageStmt, 3)
                let project = projectName(text(messageStmt, 5))
                let model = resolvedModel(primary: text(messageStmt, 6), fallback: text(messageStmt, 7))
                let state = text(messageStmt, 8) ?? "idle"
                let outcome = text(messageStmt, 10)
                touched.insert(id)
                var row: [String: Any] = ["type": "message", "id": id, "seq": seq, "role": role,
                                          "ts": ts, "project": project, "model": model]
                if role == "assistant", let metrics = text(messageStmt, 4),
                   let object = (try? JSONSerialization.jsonObject(with: Data(metrics.utf8))) as? [String: Any] {
                    if let usage = object["usage"] as? [String: Any] { row["usage"] = usage }
                    if let cost = object["costUsd"] as? NSNumber, cost.doubleValue.isFinite, cost.doubleValue >= 0 {
                        row["cost"] = cost.doubleValue
                    }
                    if (object["usageIncomplete"] as? NSNumber)?.boolValue == true { row["incomplete"] = true }
                }
                emit(row, line: line)
                // The newest message read names the moment the turn last moved.
                threads[id] = ThreadState(project: project, model: model, state: state,
                                          completed: completed(outcome: outcome), updated: ts)
            }
        }

        guard shouldContinue() else { return }
        // A thread with new messages keeps the snapshot of its latest message.
        // Threads still working, and turns this reader left open, are looked
        // up again so a turn that ends without a new message closes.
        let open = Set(cursor.state.freebuffSessions.filter { $0.value.turnOpen }.keys)
        let watch = open.union(touched)
        let workingClause = threadColumns.contains("turn_state")
            ? "\(stateCol) IS NOT NULL AND \(stateCol) != 'idle'" : "0"
        var query = "SELECT t.id, \(projectCol), \(modelCol), \(harnessModel), \(stateCol), \(updatedCol), \(outcomeCol) FROM threads t WHERE (\(workingClause)"
        if !watch.isEmpty {
            query += " OR t.id IN (" + Array(repeating: "?", count: watch.count).joined(separator: ", ") + ")"
        }
        query += ")"
        var threadStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, query, -1, &threadStmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(threadStmt) }
            for (index, id) in watch.enumerated() {
                sqlite3_bind_text(threadStmt, Int32(index + 1), id, -1, transient)
            }
            while shouldContinue() && sqlite3_step(threadStmt) == SQLITE_ROW {
                guard let id = text(threadStmt, 0) else { continue }
                let project = projectName(text(threadStmt, 1))
                let model = resolvedModel(primary: text(threadStmt, 2), fallback: text(threadStmt, 3))
                let state = text(threadStmt, 4) ?? "idle"
                let updated = sqlite3_column_type(threadStmt, 5) == SQLITE_NULL ? 0 : sqlite3_column_int64(threadStmt, 5)
                let done = completed(outcome: text(threadStmt, 6))
                if var existing = threads[id] {
                    // Keep the latest message time for a turn that ended.
                    if !project.isEmpty { existing.project = project }
                    if model != "Freebuff" { existing.model = model }
                    existing.state = state
                    existing.completed = done
                    threads[id] = existing
                } else if !touched.contains(id) {
                    threads[id] = ThreadState(project: project, model: model, state: state,
                                              completed: done, updated: updated)
                }
            }
        }

        guard shouldContinue() else { return }
        for id in threads.keys.sorted() {
            guard let thread = threads[id] else { continue }
            emit(["type": "thread", "id": id, "project": thread.project, "model": thread.model,
                  "state": thread.state, "completed": thread.completed, "updated": thread.updated], line: line)
        }
    }

    private static func emit(_ object: [String: Any], line: (Data) -> Void) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        line(data)
    }

    private static func projectName(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "" }
        return AgentLogParser.projectName(path)
    }

    /// The thread's model, skipping encrypted placeholders; the BYOK model
    /// recorded in its harness state stands in when the thread names none.
    private static func resolvedModel(primary: String?, fallback: String?) -> String {
        for value in [primary, fallback] {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty, !trimmed.hasPrefix("fbm1."), !trimmed.hasPrefix("fbm1:") { return trimmed }
        }
        return "Freebuff"
    }

    /// A turn that ended in an error, cancellation or interruption did not
    /// finish its task.
    private static func completed(outcome: String?) -> Bool {
        guard let value = outcome?.lowercased(), !value.isEmpty else { return true }
        return !["error", "failed", "failure", "cancelled", "canceled", "aborted", "interrupted"]
            .contains { value.contains($0) }
    }

    private static func text(_ stmt: OpaquePointer?, _ column: Int32) -> String? {
        sqlite3_column_text(stmt, column).map { String(cString: $0) }
    }

    private static func columns(_ db: OpaquePointer?, _ table: String) -> [String] {
        var names: [String] = []
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM pragma_table_info('\(table)')", -1, &stmt, nil) == SQLITE_OK else {
            return names
        }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let name = text(stmt, 0) { names.append(name) }
        }
        return names
    }
}
