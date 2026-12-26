// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Reads Freebuff Desktop sessions as rows handed over by
/// `AgentFreebuffReader`. Every thread keeps its own turn and model tracking
/// inside the shared state, and a row that arrives after its thread went
/// quiet starts a task of its own.
struct FreebuffReader: AgentHarnessReader {
    var provider: AgentProvider { .freebuff }

    func parse(_ line: Data, state: inout AgentLogState, now: Date) -> [AgentLogEntry] {
        guard let json = AgentLogParser.object(line), let type = json["type"] as? String else { return [] }
        if type == "reset" {
            state.freebuffSessions.removeAll()
            state.turnOpen = false
            return [.reset(now)]
        }
        guard type == "message" || type == "thread", let id = json["id"] as? String, !id.isEmpty else { return [] }
        let project = AgentLogParser.native(json["project"] as? String ?? "")
        let model = AgentLogParser.native(json["model"] as? String ?? "")
        let rawDate: Any? = json["ts"] != nil ? json["ts"] : json["updated"]
        let eventDate = AgentLogParser.seconds(rawDate) ?? now
        // Threads quiet and closed for a while no longer need what they kept.
        if state.freebuffSessions[id] == nil {
            state.freebuffSessions = state.freebuffSessions.filter { _, kept in
                kept.turnOpen || (kept.lastActivity.map { eventDate.timeIntervalSince($0) < NotchAgentSupport.idleTurn } ?? false)
            }
        }
        var session = state.freebuffSessions[id] ?? FreebuffSessionState()
        if !project.isEmpty { session.project = project }
        if !model.isEmpty { session.model = model }
        let last = session.lastActivity
        session.lastActivity = max(last ?? eventDate, eventDate)

        var entries: [AgentLogEntry] = []
        switch type {
        case "message":
            let role = json["role"] as? String ?? ""
            let date = AgentLogParser.seconds(json["ts"]) ?? now
            switch role {
            case "user":
                // A prompt after a long quiet spell is a task of its own.
                let quiet = last.map { date.timeIntervalSince($0) >= NotchAgentSupport.idleTurn } ?? false
                if session.turnOpen && !quiet {
                    entries.append(.turnActive(date))
                } else {
                    if session.turnOpen {
                        entries.append(.turnEnded(last ?? date, completed: false, duration: nil))
                    }
                    session.turnOpen = true
                    session.sawReply = false
                    entries.append(.turnBegan(date))
                }
                entries.append(.turnContext(model: session.model, project: session.project))
            case "assistant":
                if session.turnOpen {
                    entries.append(.turnActive(date))
                } else {
                    session.turnOpen = true
                    session.sawReply = false
                    entries.append(.turnBegan(date))
                }
                if let usage = json["usage"] as? [String: Any],
                   (json["incomplete"] as? NSNumber)?.boolValue != true,
                   let entry = usageEntry(id: id, seq: json["seq"], date: date, usage: usage, json: json,
                                          session: session) {
                    entries.append(entry)
                }
                session.sawReply = true
                entries.append(.turnContext(model: session.model, project: session.project))
            default:
                break
            }
        case "thread":
            let working = (json["state"] as? String ?? "idle") != "idle"
            let finished = (json["completed"] as? NSNumber)?.boolValue ?? true
            if working {
                if !session.turnOpen {
                    session.turnOpen = true
                    session.sawReply = false
                    entries.append(.turnBegan(eventDate))
                }
                entries.append(.turnActive(eventDate))
                entries.append(.turnContext(model: session.model, project: session.project))
            } else if session.turnOpen && session.sawReply {
                session.turnOpen = false
                entries.append(.turnEnded(eventDate, completed: finished, duration: nil))
            }
        default:
            break
        }
        state.freebuffSessions[id] = session
        state.session = id
        state.project = session.project
        state.model = session.model
        state.turnOpen = session.turnOpen
        return entries
    }

    /// One assistant reply's usage. Recorded cost wins over list prices, as
    /// the free models bill nothing and gateway models have no list price.
    private func usageEntry(id: String, seq: Any?, date: Date, usage: [String: Any],
                            json: [String: Any], session: FreebuffSessionState) -> AgentLogEntry? {
        let cached = AgentLogParser.int(usage["cachedInputTokens"])
        let cacheWrite = AgentLogParser.int(usage["cacheCreationInputTokens"])
        let totalInput = AgentLogParser.int(usage["inputTokens"])
        let tokens = AgentTokens(input: max(0, totalInput - cached),
                                 cacheWrite: cacheWrite, cacheRead: cached,
                                 output: AgentLogParser.int(usage["outputTokens"]),
                                 reasoning: AgentLogParser.int(usage["reasoningOutputTokens"]))
        let recorded = (json["cost"] as? NSNumber).flatMap { value -> Double? in
            let cost = value.doubleValue
            return cost.isFinite && cost >= 0 ? cost : nil
        }
        guard tokens.total > 0 || (recorded ?? 0) > 0 else { return nil }
        var billable = AgentBillable()
        billable.tokens = tokens
        let model = session.model.isEmpty ? "Freebuff" : session.model
        let cost: Double?
        let savings: Double
        let reported: Bool
        if let recorded {
            cost = recorded
            savings = 0
            reported = true
        } else {
            let priced = AgentPricing.cost(billable, model: model)
            cost = priced.cost
            savings = priced.savings
            reported = false
        }
        let record = AgentUsageRecord(provider: .freebuff, date: date, model: model, project: session.project,
                                      session: id, tokens: tokens, cost: cost, savings: savings,
                                      reportedCost: reported)
        let number = (seq as? NSNumber)?.int64Value ?? 0
        return .usage(key: "freebuff:\(id):\(number)", record: record, billable: billable)
    }
}
