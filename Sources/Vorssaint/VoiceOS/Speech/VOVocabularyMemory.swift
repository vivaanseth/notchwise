// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// What the assistant has learned to hear, kept on this Mac and growing by
/// itself: the names of the apps here and of the music in the Spotify
/// library, the names the person types to the assistant, and the spellings
/// the assistant settles on for what it heard ("mr beast" becoming MrBeast).
/// Recognizers are given its words to listen for, and a transcript is
/// corrected against it before the assistant reads it.
final class VOVocabularyMemory {
    static let shared = VOVocabularyMemory()

    struct Term: Codable, Equatable {
        var written: String
        var count: Int
        var lastSeen: Date
        var source: String
    }

    private struct Store: Codable {
        var terms: [String: Term] = [:]
        /// Heard, lowercased, to written.
        var replacements: [String: String] = [:]
        var refreshed: Date = .distantPast
    }

    private var store = Store()
    private let lock = NSLock()
    private var saveWork: DispatchWorkItem?
    private static let url = VOStorage.directory.appendingPathComponent("vocabulary.json")
    static let maximumTerms = 1500

    private init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(Store.self, from: data) {
            store = saved
        }
    }

    /// Whether learning is on, read straight from defaults: called from
    /// background queues too.
    private static var learningEnabled: Bool {
        UserDefaults.standard.object(forKey: VOSettings.prefix + "vocabularyLearningEnabled") as? Bool ?? true
    }

    // MARK: Learning

    /// Hears `written` as a word to know, more so the more it comes up.
    func learn(_ written: String, source: String, weight: Int = 1) {
        guard Self.learningEnabled else { return }
        let trimmed = written.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard trimmed.count >= 2, trimmed.count <= 40, trimmed.rangeOfCharacter(from: .letters) != nil else { return }
        let key = Self.collapsed(trimmed)
        guard key.count >= 2 else { return }
        lock.lock()
        var term = store.terms[key] ?? Term(written: trimmed, count: 0, lastSeen: .distantPast, source: source)
        // A spelling the person typed beats one read elsewhere.
        if source == "typed" || term.source != "typed" { term.written = trimmed }
        term.count += weight
        term.lastSeen = Date()
        if source == "typed" || term.source.isEmpty { term.source = source }
        store.terms[key] = term
        trim()
        lock.unlock()
        scheduleSave()
    }

    /// The names in what the person typed: words written with capitals past
    /// a sentence's first word, or mixed within a word, as in "MrBeast".
    func learnTyped(_ text: String) {
        guard Self.learningEnabled else { return }
        for name in Self.names(in: text) { learn(name, source: "typed", weight: 2) }
    }

    /// The assistant read `heard` and answered with names spelled its way:
    /// each that the transcript said in other words is learned, as a word to
    /// know and as what those words mean.
    func learnSpellings(heard: String, answer: String) {
        guard Self.learningEnabled else { return }
        let tokens = Self.tokens(heard)
        guard !tokens.isEmpty else { return }
        for name in Self.names(in: answer) {
            let key = Self.collapsed(name)
            guard key.count >= 4 else { continue }
            // The run of heard words that spells the name once its spaces go.
            for length in 1...min(3, tokens.count) {
                for start in 0...(tokens.count - length) {
                    let run = tokens[start..<(start + length)]
                    guard run.map(Self.collapsed).joined() == key else { continue }
                    let said = run.joined(separator: " ")
                    learn(name, source: "assistant", weight: 2)
                    // A plain capital, as Notes for "notes", is no meaning
                    // to learn: the word stays a word in dictation.
                    if said != name, said.lowercased() != name.lowercased() || Self.isMixedCase(name) {
                        lock.lock()
                        store.replacements[said.lowercased()] = name
                        lock.unlock()
                        scheduleSave()
                    }
                }
            }
        }
    }

    /// The apps here and the music in the Spotify library, read again a day
    /// after the last time.
    func refreshIfDue() {
        guard Self.learningEnabled else { return }
        lock.lock()
        let due = Date().timeIntervalSince(store.refreshed) > 24 * 3600
        if due { store.refreshed = Date() }
        lock.unlock()
        guard due else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                           FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
            for folder in folders {
                for item in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where item.hasSuffix(".app") {
                    self.learn(String(item.dropLast(4)), source: "apps", weight: 0)
                }
            }
        }
        DispatchQueue.main.async { [weak self] in
            let spotify = NotchSpotifyService.shared
            for item in spotify.library { self?.learn(item.name, source: "music", weight: 0) }
            for songs in spotify.appSongs.values {
                for song in songs {
                    for artist in song.artists.components(separatedBy: ", ") { self?.learn(artist, source: "music", weight: 0) }
                }
            }
        }
    }

    // MARK: Using

    /// Words to listen for, the most used and most recent first: what was
    /// typed or settled on, then music and apps.
    func ranked(limit: Int, sources: Set<String>? = nil) -> [String] {
        guard Self.learningEnabled else { return [] }
        lock.lock()
        let terms = Array(store.terms.values)
        lock.unlock()
        let order = ["typed": 3, "assistant": 2, "music": 1, "apps": 0]
        return terms
            .filter { sources?.contains($0.source) ?? true }
            .sorted {
                let left = (order[$0.source] ?? 0, $0.count, $0.lastSeen)
                let right = (order[$1.source] ?? 0, $1.count, $1.lastSeen)
                return left > right
            }
            .prefix(limit).map(\.written)
    }

    /// The transcript with what it is known to mean: learned meanings first,
    /// then runs of words that spell a known name once their spaces go, then
    /// a word no dictionary knows that is a near spelling of a known name.
    @MainActor
    func correct(_ text: String) -> String {
        guard Self.learningEnabled, !text.isEmpty else { return text }
        lock.lock()
        let replacements = store.replacements
        let terms = store.terms
        lock.unlock()
        var result = text
        for (heard, written) in replacements.sorted(by: { $0.key.count > $1.key.count }) {
            let pattern = #"(?i)(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: heard) + #"(?![\p{L}\p{N}])"#
            result = result.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: written),
                                                 options: .regularExpression)
        }
        return Self.joinKnown(result, terms: terms)
    }

    // MARK: Text

    @MainActor
    private static func joinKnown(_ text: String, terms: [String: Term]) -> String {
        var words = text.components(separatedBy: " ")
        guard !words.isEmpty else { return text }
        var index = 0
        var output: [String] = []
        while index < words.count {
            var matched = false
            for length in stride(from: min(3, words.count - index), through: 1, by: -1) {
                let run = words[index..<(index + length)]
                let core = run.map { $0.trimmingCharacters(in: .punctuationCharacters) }
                let key = core.map(collapsed).joined()
                guard key.count >= 4, let term = terms[key] else { continue }
                // One word already written that way stays as it is, and a
                // word of the language, as "notes" for the Notes app, is left
                // to mean itself.
                if length == 1, core[0] == term.written || !(isMixedCase(term.written) || isUnknown(core[0])) { break }
                // Words run together into a name ("mr beast" as MrBeast), or a
                // name the person wrote themselves; an app or a song named in
                // ordinary words, as Find My, leaves those words alone.
                let spaced = term.written.split(separator: " ").count != length
                let own = term.source == "typed" || term.source == "assistant"
                if length > 1, !(spaced || own || isMixedCase(term.written)) { continue }
                let trailing = String(run.last!.reversed().prefix { $0.isPunctuation }.reversed())
                let leading = String(run.first!.prefix { $0.isPunctuation })
                output.append(leading + term.written + trailing)
                index += length
                matched = true
                break
            }
            if !matched {
                output.append(fuzzy(words[index], terms: terms))
                index += 1
            }
        }
        words = output
        return words.joined(separator: " ")
    }

    /// A word no dictionary knows, written close to a known name.
    @MainActor
    private static func fuzzy(_ word: String, terms: [String: Term]) -> String {
        let core = word.trimmingCharacters(in: .punctuationCharacters)
        let key = collapsed(core)
        guard key.count >= 5, isUnknown(core) else { return word }
        var best: (term: Term, score: Double)?
        for (termKey, term) in terms where termKey.first == key.first && abs(termKey.count - key.count) <= 2 {
            let score = similarity(key, termKey)
            if score >= 0.82, score > (best?.score ?? 0) { best = (term, score) }
        }
        guard let best else { return word }
        return word.replacingOccurrences(of: core, with: best.term.written)
    }

    @MainActor
    private static func isUnknown(_ word: String) -> Bool {
        NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0).location != NSNotFound
    }

    /// A capital inside a word, as in MrBeast or iPhone; "Find My" has none.
    static func isMixedCase(_ text: String) -> Bool {
        text.split(separator: " ").contains { word in
            word.dropFirst().contains(where: \.isUppercase) && word.contains(where: \.isLowercase)
        }
    }

    static func collapsed(_ text: some StringProtocol) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    static func tokens(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
    }

    /// Words written as names: capitals past a sentence's first word, or
    /// within a word.
    static func names(in text: String) -> [String] {
        var names: [String] = []
        var sentenceStart = true
        for raw in text.split(whereSeparator: { $0.isWhitespace }) {
            var word = raw.trimmingCharacters(in: .punctuationCharacters.subtracting(CharacterSet(charactersIn: "'’")))
            if word.hasSuffix("'s") || word.hasSuffix("’s") { word = String(word.dropLast(2)) }
            word = word.trimmingCharacters(in: CharacterSet(charactersIn: "'’"))
            defer { sentenceStart = raw.last.map { ".!?".contains($0) } ?? false }
            guard word.count >= 2, word.first?.isLetter == true else { continue }
            let capitals = word.filter(\.isUppercase).count
            let mixed = capitals >= 1 && word.dropFirst().contains(where: \.isUppercase) && word.contains(where: \.isLowercase)
            let pronoun = word == "I" || word.hasPrefix("I'") || word.hasPrefix("I’")
            if mixed || (!sentenceStart && word.first?.isUppercase == true && !pronoun) { names.append(word) }
        }
        return names
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return 1 - Double(previous[b.count]) / Double(max(a.count, b.count))
    }

    // MARK: Keeping

    /// The least used and oldest go once it outgrows its size.
    private func trim() {
        guard store.terms.count > Self.maximumTerms else { return }
        let drop = store.terms.sorted { ($0.value.count, $0.value.lastSeen) < ($1.value.count, $1.value.lastSeen) }
            .prefix(store.terms.count - Self.maximumTerms).map(\.key)
        for key in drop { store.terms[key] = nil }
    }

    private func scheduleSave() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.saveWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.save() }
            self.saveWork = work
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2, execute: work)
        }
    }

    private func save() {
        lock.lock()
        let data = try? JSONEncoder().encode(store)
        lock.unlock()
        if let data { try? data.write(to: Self.url, options: .atomic) }
    }
}
