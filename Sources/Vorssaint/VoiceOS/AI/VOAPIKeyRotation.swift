// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One saved API key, without its secret: the secret is in the login
/// keychain under `account`. What sits in preferences is only the key's
/// name, its last four characters and how it last fared.
struct VOAPIKey: Codable, Equatable, Identifiable {
    var account: String
    var name: String
    var hint: String
    var added: Date
    var failure: VOAPIKeyFailure?
    var failedAt: Date?
    var restsUntil: Date?

    var id: String { account }

    init(account: String, name: String, hint: String, added: Date = Date()) {
        self.account = account
        self.name = name
        self.hint = hint
        self.added = added
    }

    func isResting(at now: Date) -> Bool { (restsUntil ?? .distantPast) > now }

    /// "…a1b2": enough of the key to tell two apart, never enough to use one.
    static func hint(for secret: String) -> String {
        let s = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count > 8 ? "…" + s.suffix(4) : "…"
    }

    /// A keychain account of its own for each key, so keys can come and go
    /// in any order.
    static func newAccount(provider: String) -> String {
        "api-\(provider)-" + UUID().uuidString.prefix(8).lowercased()
    }

    /// "Key 3", counting on from the keys already there.
    static func defaultName(after keys: [VOAPIKey]) -> String {
        var n = keys.count + 1
        while keys.contains(where: { $0.name == "Key \(n)" }) { n += 1 }
        return "Key \(n)"
    }

    /// What the settings say beside the key, or nil while it is fine.
    func note(at now: Date) -> String? {
        guard let failure else { return nil }
        switch failure {
        case .refused: return "Refused — check or replace this key"
        case .noCredit: return isResting(at: now) ? "Out of credit — tried last for now" : "Ran out of credit earlier"
        case .limited:
            guard let until = restsUntil, until > now else { return nil }
            let seconds = Int(until.timeIntervalSince(now).rounded(.up))
            return seconds < 90 ? "Rate-limited — back in \(seconds)s" : "Rate-limited — back in \(Int((Double(seconds) / 60).rounded(.up))) min"
        }
    }
}

/// Why a provider turned a key away, in the cases where another key could
/// do better.
enum VOAPIKeyFailure: String, Codable, Equatable {
    /// The key is wrong, revoked, or not allowed what was asked.
    case refused
    /// The account behind the key has no credit or quota left.
    case noCredit
    /// Too many requests just now.
    case limited

    /// How long a key that failed this way waits behind the others.
    func rest(retryAfter: TimeInterval?) -> TimeInterval {
        switch self {
        case .limited: return min(max(retryAfter ?? 60, 5), 3600)
        case .noCredit: return 60 * 60
        case .refused: return 24 * 60 * 60
        }
    }

    /// The failure an error status stands for, or nil when another key would
    /// meet the same answer: the provider's own trouble, or a bad request.
    static func from(status: Int, message: String) -> VOAPIKeyFailure? {
        let m = message.lowercased()
        let credit = ["credit", "quota", "billing", "balance", "payment required", "insufficient funds"].contains { m.contains($0) }
        switch status {
        case 401, 403: return .refused
        case 402: return .noCredit
        case 429: return credit ? .noCredit : .limited
        case 400:
            // Gemini answers a bad key with 400, Anthropic an empty balance.
            if m.contains("api key") && (m.contains("invalid") || m.contains("not valid") || m.contains("expired")) { return .refused }
            if m.contains("credit balance") || m.contains("insufficient credit") { return .noCredit }
            return nil
        default: return nil
        }
    }
}

enum VOAPIKeyOrder {
    /// The keys in the order a request tries them: the person's own order,
    /// except that a key resting after a failure waits behind every key that
    /// isn't, the one back soonest first.
    static func candidates(_ keys: [VOAPIKey], now: Date = Date()) -> [VOAPIKey] {
        let ready = keys.filter { !$0.isResting(at: now) }
        let resting = keys.enumerated().filter { $0.element.isResting(at: now) }
            .sorted { ($0.element.restsUntil ?? now, $0.offset) < ($1.element.restsUntil ?? now, $1.offset) }
            .map(\.element)
        return ready + resting
    }
}

/// A provider's API answered with an error status.
struct VOHTTPError: LocalizedError {
    let status: Int
    let message: String
    var retryAfter: TimeInterval?

    var errorDescription: String? { message }
    var keyFailure: VOAPIKeyFailure? { VOAPIKeyFailure.from(status: status, message: message) }
}
