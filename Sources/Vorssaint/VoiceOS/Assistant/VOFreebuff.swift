// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Freebuff (freebuff.com) is a free AI, paid for by the ads in its own
/// apps, and its terms keep the free models inside those apps: no other app
/// may call them. So Notchwise never answers through Freebuff. A question
/// is handed over instead: copied, ready to paste, with Freebuff opened.
enum VOFreebuff {
    static let bundleID = "com.freebuff.desktop"
    static let website = URL(string: "https://freebuff.com/chat")!
    static let home = URL(string: "https://freebuff.com")!

    @MainActor static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
    @MainActor static var isInstalled: Bool { appURL != nil }

    /// The question in "ask Freebuff how tides work", "Freebuff, what's a
    /// monad" or "send that to Freebuff": empty when it names none, which
    /// means the question before it. Nil when Freebuff isn't asked for.
    /// Speech may write the name in two words, as "free buff".
    nonisolated static func question(in query: String) -> String? {
        let name = #"free[\s-]?buff?s?"#
        let lead = #"^\s*(?:(?:hey|ok|okay)\s+\w+[,\s]+)?(?:please\s+)?(?:(?:can|could|would)\s+you\s+)?"#
        let patterns = [
            // "ask Freebuff (about) X", "use Freebuff for X"
            lead + #"(?:ask|use|try|check with)\s+"# + name + #"(?:\s+(?:about|for|to|instead|too))?\b[,:]?\s*(.*?)\s*$"#,
            // "send / give / pass / hand that (over) to Freebuff"
            lead + #"(?:send|give|pass|hand|take)\s+(?:this|that|it|the question)?\s*(?:over\s+)?to\s+"# + name + #"\b[,:]?\s*(.*?)\s*$"#,
            // "Freebuff, X"
            #"^\s*"# + name + #"\s*[,:]\s*(.+?)\s*$"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)) else { continue }
            let range = Range(match.range(at: 1), in: query)
            let rest = range.map { String(query[$0]) } ?? ""
            // "for this: write me a haiku" is the haiku; a closing full stop
            // goes, a question mark stays.
            var words = rest.replacingOccurrences(of: #"^\s*(?:this|that|it)\s*[:,\-]\s*"#, with: "",
                                                  options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",:;")))
            while words.hasSuffix(".") || words.hasSuffix("!") { words.removeLast() }
            // "ask Freebuff instead" or "too" asks the question before it.
            if ["instead", "too", "about it", "about that", "it", "that", "this"].contains(words.lowercased()) { return "" }
            return words
        }
        return nil
    }

    /// Copies the question and brings Freebuff forward: its Mac app when
    /// it is installed, its web chat otherwise.
    @MainActor
    static func handOff(_ question: String) async throws -> String {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        if let app = appURL {
            guard NSWorkspace.shared.open(app) else { throw VOError("Freebuff wouldn't open.") }
        } else {
            NSWorkspace.shared.open(website)
        }
        let place = appURL != nil ? "Freebuff" : "Freebuff's web chat"
        return text.isEmpty ? "Opened \(place)" : "Opened \(place). Your question is copied, so paste it in"
    }
}
