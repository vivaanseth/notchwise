// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import SQLite3

/// Freebuff Desktop keeps each project's threads in a SQLite store. Its
/// reader hands small rows to the parser, and the parser opens, counts and
/// closes each thread's turn on its own.
enum FreebuffAgentTests {
    static func run(_ suite: TestSuite) {
        parser(suite)
        database(suite)
    }

    private static func parser(_ suite: TestSuite) {
        let now = Date(timeIntervalSince1970: 0)
        var state = AgentLogState()
        let user = Data(#"{"type":"message","id":"t1","seq":1,"role":"user","ts":1790088000000,"project":"app","model":"claude-sonnet-5"}"#.utf8)
        let began = AgentLogParser.parseFreebuff(user, state: &state, now: now)
        suite.expect(began.first == .turnBegan(Date(timeIntervalSince1970: 1_790_088_000))
                        && state.freebuffSessions["t1"]?.turnOpen == true,
                     "a Freebuff prompt opens its thread's turn")

        let reply = Data(#"{"type":"message","id":"t1","seq":2,"role":"assistant","ts":1790088010000,"project":"app","model":"claude-sonnet-5","usage":{"inputTokens":1000,"cachedInputTokens":400,"cacheCreationInputTokens":50,"outputTokens":80,"reasoningOutputTokens":20},"cost":0.012}"#.utf8)
        let entries = AgentLogParser.parseFreebuff(reply, state: &state, now: now)
        var usage: (key: String, record: AgentUsageRecord, billable: AgentBillable)?
        for entry in entries {
            if case .usage(let key, let record, let billable) = entry { usage = (key, record, billable) }
        }
        suite.expect(usage?.key == "freebuff:t1:2"
                        && usage?.record.provider == .freebuff
                        && usage?.record.model == "claude-sonnet-5"
                        && usage?.record.project == "app"
                        && usage?.record.session == "t1"
                        && usage?.record.reportedCost == true
                        && usage?.record.cost == 0.012,
                     "a Freebuff reply keeps its model, folder, thread and recorded cost")
        suite.expect(usage?.record.tokens == AgentTokens(input: 600, cacheWrite: 50, cacheRead: 400, output: 80, reasoning: 20)
                        && usage?.billable.tokens == usage?.record.tokens,
                     "cached input is split from billable input and cache writes stay their own")

        let incomplete = Data(#"{"type":"message","id":"t1","seq":3,"role":"assistant","ts":1790088012000,"project":"app","model":"claude-sonnet-5","usage":{"inputTokens":10,"outputTokens":5},"cost":0.5,"incomplete":true}"#.utf8)
        let skipped = AgentLogParser.parseFreebuff(incomplete, state: &state, now: now)
        suite.expect(!skipped.contains { entry in
            if case .usage = entry { return true }
            return false
        }, "an assistant row whose usage is incomplete adds no tokens or cost")

        let idle = Data(#"{"type":"thread","id":"t1","project":"app","model":"claude-sonnet-5","state":"idle","completed":true,"updated":1790088015000}"#.utf8)
        let ended = AgentLogParser.parseFreebuff(idle, state: &state, now: now)
        suite.expect(ended.contains { entry in
            if case .turnEnded(let date, let completed, _) = entry {
                return date == Date(timeIntervalSince1970: 1_790_088_015) && completed
            }
            return false
        }, "a thread that goes idle after a reply finishes its turn")

        _ = AgentLogParser.parseFreebuff(Data(#"{"type":"message","id":"t2","seq":1,"role":"user","ts":1790088000000,"project":"app","model":"m"}"#.utf8), state: &state, now: now)
        _ = AgentLogParser.parseFreebuff(Data(#"{"type":"message","id":"t2","seq":2,"role":"assistant","ts":1790088010000,"project":"app","model":"m"}"#.utf8), state: &state, now: now)
        let failed = AgentLogParser.parseFreebuff(Data(#"{"type":"thread","id":"t2","project":"app","model":"m","state":"idle","completed":false,"updated":1790088015000}"#.utf8), state: &state, now: now)
        suite.expect(failed.contains { entry in
            if case .turnEnded(_, let completed, _) = entry { return !completed }
            return false
        }, "a thread that ends with an error closes its turn without a finish")
    }

    private static func database(_ suite: TestSuite) {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path: "vorss-freebuff-\(UUID().uuidString)")
        let projects = home.appending(path: ".config/freebuff-desktop/projects")
        let project = projects.appending(path: "Demo-1234")
        let dbURL = project.appending(path: "desktop-v2.db")
        defer { try? fm.removeItem(at: home) }
        do { try fm.createDirectory(at: project, withIntermediateDirectories: true) }
        catch { suite.expect(false, "the Freebuff fixture creates its folder: \(error)"); return }
        guard let db = open(dbURL.path) else { suite.expect(false, "the Freebuff fixture opens its database"); return }
        exec("""
        CREATE TABLE threads (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, project_path TEXT NOT NULL, model TEXT,
            turn_state TEXT NOT NULL DEFAULT 'idle', updated_at INTEGER NOT NULL, created_at INTEGER NOT NULL,
            last_turn_outcome TEXT, harness_state TEXT);
        CREATE TABLE messages (seq INTEGER PRIMARY KEY AUTOINCREMENT, thread_id TEXT NOT NULL, role TEXT NOT NULL,
            parts_json TEXT NOT NULL DEFAULT '[]', metrics_json TEXT NOT NULL DEFAULT '{}', ts INTEGER NOT NULL);
        """, db)
        let start = Date().addingTimeInterval(-20)
        let startedMs = Int64(start.timeIntervalSince1970 * 1000)
        let answeredMs = startedMs + 5000
        exec("""
        INSERT INTO threads VALUES ('t1', 'p1', '/Users/me/code/Demo', 'claude-sonnet-5', 'running', \(answeredMs), \(startedMs), NULL, '{}');
        INSERT INTO messages (thread_id, role, metrics_json, ts) VALUES ('t1', 'user', '{}', \(startedMs));
        INSERT INTO messages (thread_id, role, metrics_json, ts) VALUES ('t1', 'assistant',
            '{"usage":{"inputTokens":1000,"cachedInputTokens":400,"cacheCreationInputTokens":50,"outputTokens":80,"reasoningOutputTokens":20},"costUsd":0.012}', \(answeredMs));
        """, db)
        sqlite3_close(db)

        let roots = AgentLogRoot.all(home: home)
        suite.expect(roots.contains { $0.provider == .freebuff && $0.url.path == AgentLogRoot.canonical(projects).path },
                     "Freebuff Desktop project stores are a discovered local root")
        let root = AgentLogRoot(provider: .freebuff, url: AgentLogRoot.canonical(projects))
        let found = AgentLogReader.discover([root], since: .distantPast)
        suite.expect(found.count == 1 && found.first?.path == AgentLogRoot.canonical(dbURL).path
                        && found.first?.provider == .freebuff,
                     "Freebuff discovery finds each project's database and nothing deeper")
        let canonicalDB = AgentLogRoot.canonical(dbURL).path
        suite.expect(root.accepts(canonicalDB) && !root.accepts(AgentLogRoot.canonical(project).path + "/nested/desktop-v2.db")
                        && AgentLogReader.isLog(canonicalDB) && AgentLogReader.isLog(canonicalDB + "-wal"),
                     "Freebuff file events admit only the project database and its write-ahead log")

        let cursor = AgentLogCursor(path: canonicalDB, provider: .freebuff)
        let store = AgentUsageStore()
        store.reportsTransitions = true
        var events: [AgentUsageEvent] = []
        func drain(now: Date = Date()) {
            AgentLogReader.readAppended(cursor, since: .distantPast) { line in
                let entries = AgentLogParser.parseFreebuff(line, state: &cursor.state, now: now)
                guard !entries.isEmpty else { return }
                let file = cursor.state.session.isEmpty ? cursor.path : "\(cursor.path)#\(cursor.state.session)"
                events += store.apply(entries, file: file, provider: .freebuff, tracksTurns: cursor.tracksTurns,
                                      parent: cursor.parent, modified: cursor.modified, now: now)
            }
        }
        drain()
        suite.expect(store.records.count == 1 && store.records.first?.cost == 0.012
                        && store.records.first?.tokens.total == 1130 && cursor.offset == 2,
                     "the Freebuff database reader applies each reply once and moves past the rows read")
        suite.expect(store.live.count == 1 && store.live.first?.provider == .freebuff
                        && store.live.first?.project == "Demo" && store.live.first?.model == "claude-sonnet-5"
                        && store.live.first?.cost == 0.012,
                     "a running Freebuff thread shows as live work with its model, folder and cost")
        suite.expect(events.isEmpty, "reading a thread still running finishes nothing")

        guard let db2 = open(dbURL.path) else { suite.expect(false, "re-opening the Freebuff database"); return }
        exec("UPDATE threads SET turn_state = 'idle', last_turn_outcome = 'completed', updated_at = \(Int64(Date().timeIntervalSince1970 * 1000)) WHERE id = 't1';", db2)
        sqlite3_close(db2)
        drain()
        suite.expect(store.records.count == 1 && cursor.offset == 2 && store.live.isEmpty
                        && events.contains { event in
                            if case .finished(let provider, _, let cost, let tokens, let project) = event {
                                return provider == .freebuff && project == "Demo" && tokens == 1130 && abs(cost - 0.012) < 0.0001
                            }
                            return false
                        },
                     "a Freebuff thread that finishes reports its task, tokens and recorded cost")
    }

    private static func open(_ path: String) -> OpaquePointer? {
        var db: OpaquePointer?
        guard sqlite3_open(path, &db) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        return db
    }

    private static func exec(_ sql: String, _ db: OpaquePointer?) {
        sqlite3_exec(db, sql, nil, nil, nil)
    }
}
