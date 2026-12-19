// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import Combine

/// Every provider's API keys, in the order requests try them. A request
/// starts with the first key; one that is refused, out of credit or
/// rate-limited hands the request to the next, and waits behind the others
/// for a while. Secrets stay in the keychain; preferences hold only each
/// key's name, its last four characters and how it last fared.
@MainActor
final class VOAPIKeys: ObservableObject {
    static let shared = VOAPIKeys()

    @Published private(set) var keys: [VOProviderID: [VOAPIKey]] = [:]
    /// The key that answered last, for each provider.
    @Published private(set) var lastUsed: [VOProviderID: String] = [:]

    private let d = UserDefaults.standard
    private static let defaultsKey = VOSettings.prefix + "apiKeys"
    private static let movedKey = VOSettings.prefix + "apiKeysMoved"

    private init() {
        load()
        moveSingleKeys()
    }

    func list(_ p: VOProviderID) -> [VOAPIKey] { keys[p] ?? [] }
    func hasKey(_ p: VOProviderID) -> Bool { !list(p).isEmpty }

    enum AddResult { case added, empty, duplicate, keychainRefused }

    /// Saves a key after the provider's others.
    @discardableResult
    func add(_ secret: String, name: String, to p: VOProviderID) -> AddResult {
        let s = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return .empty }
        if list(p).contains(where: { VOKeychain.get($0.account) == s }) { return .duplicate }
        let account = VOAPIKey.newAccount(provider: p.rawValue)
        guard VOKeychain.set(s, for: account) else { return .keychainRefused }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = VOAPIKey(account: account, name: n.isEmpty ? VOAPIKey.defaultName(after: list(p)) : n,
                           hint: VOAPIKey.hint(for: s))
        keys[p, default: []].append(key)
        save()
        return .added
    }

    func remove(_ account: String, from p: VOProviderID) {
        VOKeychain.set("", for: account)
        keys[p]?.removeAll { $0.account == account }
        if lastUsed[p] == account { lastUsed[p] = nil }
        save()
    }

    func rename(_ account: String, to name: String, in p: VOProviderID) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        update(account, p) { $0.name = n }
    }

    /// Moves a key one place earlier (-1) or later (+1) in the order.
    func move(_ account: String, by offset: Int, in p: VOProviderID) {
        guard var list = keys[p], let i = list.firstIndex(where: { $0.account == account }) else { return }
        let j = i + offset
        guard list.indices.contains(j) else { return }
        list.swapAt(i, j)
        keys[p] = list
        save()
    }

    /// The keys one request tries, in order, with their secrets.
    func candidates(for p: VOProviderID) -> [(account: String, secret: String)] {
        VOAPIKeyOrder.candidates(list(p)).compactMap { k in
            guard let s = VOKeychain.get(k.account), !s.isEmpty else { return nil }
            return (k.account, s)
        }
    }

    func worked(_ account: String, _ p: VOProviderID) {
        lastUsed[p] = account
        update(account, p) { $0.failure = nil; $0.failedAt = nil; $0.restsUntil = nil }
    }

    func failed(_ account: String, _ p: VOProviderID, _ failure: VOAPIKeyFailure, retryAfter: TimeInterval?) {
        let now = Date()
        update(account, p) {
            $0.failure = failure
            $0.failedAt = now
            $0.restsUntil = now.addingTimeInterval(failure.rest(retryAfter: retryAfter))
        }
    }

    // MARK: - Storage

    private func update(_ account: String, _ p: VOProviderID, _ change: (inout VOAPIKey) -> Void) {
        guard let i = keys[p]?.firstIndex(where: { $0.account == account }), var key = keys[p]?[i] else { return }
        let before = key
        change(&key)
        guard key != before else { return }
        keys[p]?[i] = key
        save()
    }

    private func load() {
        guard let data = d.data(forKey: Self.defaultsKey),
              let stored = try? JSONDecoder().decode([String: [VOAPIKey]].self, from: data) else { return }
        for (raw, list) in stored {
            if let p = VOProviderID(rawValue: raw) { keys[p] = list }
        }
    }

    private func save() {
        let stored = Dictionary(uniqueKeysWithValues: keys.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(stored) { d.set(data, forKey: Self.defaultsKey) }
    }

    /// Each provider's one key from before a provider could hold several,
    /// copied from where the app kept it then into the first place of its
    /// list. The old item stays, since the standalone app may still use it.
    /// A test run, with its throwaway preferences, leaves the keychain alone.
    private func moveSingleKeys() {
        guard !d.bool(forKey: Self.movedKey), !VOHarness.isRequested else { return }
        for p in VOProviderID.allCases where !p.isLocal {
            let account = "api-\(p.rawValue)"
            guard !list(p).contains(where: { $0.account == account }),
                  let secret = VOKeychain.get(account, service: VOKeychain.legacyService)?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty,
                  VOKeychain.set(secret, for: account) else { continue }
            keys[p, default: []].insert(VOAPIKey(account: account, name: "Key 1", hint: VOAPIKey.hint(for: secret)), at: 0)
        }
        save()
        d.set(true, forKey: Self.movedKey)
    }
}
