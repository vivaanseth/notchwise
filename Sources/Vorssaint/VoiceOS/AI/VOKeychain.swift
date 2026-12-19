// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (AI/Keychain.swift) into Vorssaint + VoiceOS.

import Foundation
import Security

/// API keys live in the login keychain, never in UserDefaults.
enum VOKeychain {
    static let service = "Notchwise"
    /// Where keys were kept before the app was Notchwise. Read once, when the
    /// keys move, and never changed: the standalone VoiceOS Clone app may
    /// still use its items.
    static let legacyService = "VoiceOS Clone"

    static func get(_ account: String, service: String = VOKeychain.service) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves the value, or removes the item when the value is empty. False
    /// when the keychain refused to save it.
    @discardableResult
    static func set(_ value: String, for account: String) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return true }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrLabel as String] = "Notchwise API key"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
