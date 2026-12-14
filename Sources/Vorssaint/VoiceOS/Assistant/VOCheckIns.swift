// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// A time the assistant comes back on its own, as Freebuff's Buffy checks
/// in: "check on me in 20 minutes", "follow up at 5 about Sam's reply".
/// When it is due, the island opens and the assistant takes up `prompt` as
/// if it had just been asked.
struct VOCheckIn: Codable, Identifiable, Equatable {
    var id = UUID()
    var due: Date
    /// What to do or ask when it comes back.
    var prompt: String
    /// The request that set it.
    var asked: String
    var created = Date()
}

@MainActor
final class VOCheckIns: ObservableObject {
    static let shared = VOCheckIns()

    /// At most this many wait at once, and this many come back in a day.
    static let pendingLimit = 10
    static let dailyLimit = 24
    /// One left far longer than this, across a long sleep or a day the
    /// app was closed, is let go rather than brought up late.
    static let staleAfter: TimeInterval = 12 * 3600

    @Published private(set) var pending: [VOCheckIn] = []
    /// Called when one comes due. False means not now (the assistant is
    /// busy listening or thinking), and it is tried again shortly.
    var onDue: ((VOCheckIn) -> Bool)?

    private var timer: Timer?
    private var started = false
    private let file = VOStorage.directory.appendingPathComponent("check-ins.json")
    private let firedKey = "voiceos.checkIns.fired"

    func start() {
        guard !started else { return }
        started = true
        load()
        // Asleep, the timer doesn't run; one due meanwhile comes up on waking.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        arm()
        tick()
    }

    @discardableResult
    func add(due: Date, prompt: String, asked: String) throws -> VOCheckIn {
        guard pending.count < Self.pendingLimit else {
            throw VOError("\(Self.pendingLimit) check-ins are already waiting. Cancel one first.")
        }
        let item = VOCheckIn(due: max(due, Date().addingTimeInterval(30)), prompt: prompt, asked: asked)
        pending.append(item)
        pending.sort { $0.due < $1.due }
        save()
        arm()
        return item
    }

    func cancel(_ id: UUID) {
        pending.removeAll { $0.id == id }
        save()
        arm()
    }

    // MARK: - Coming due

    private func arm() {
        timer?.invalidate()
        timer = nil
        guard started, !pending.isEmpty else { return }
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let before = pending.count
        pending.removeAll { now.timeIntervalSince($0.due) > Self.staleAfter }
        if pending.count != before { save() }
        guard let next = pending.first, next.due <= now else {
            if pending.isEmpty { arm() }
            return
        }
        if firedToday >= Self.dailyLimit {
            // Enough for one day; the rest wait for tomorrow's allowance
            // only if they are still fresh by then.
            return
        }
        guard onDue?(next) ?? false else { return }
        pending.removeAll { $0.id == next.id }
        countFired()
        save()
        if pending.isEmpty { arm() }
    }

    private var today: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private var firedToday: Int {
        let parts = (UserDefaults.standard.string(forKey: firedKey) ?? "").split(separator: "|")
        guard parts.count == 2, parts[0] == today else { return 0 }
        return Int(parts[1]) ?? 0
    }

    private func countFired() {
        UserDefaults.standard.set("\(today)|\(firedToday + 1)", forKey: firedKey)
    }

    // MARK: - Saved

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        pending = ((try? decoder.decode([VOCheckIn].self, from: data)) ?? []).sorted { $0.due < $1.due }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if pending.isEmpty {
            try? FileManager.default.removeItem(at: file)
        } else if let data = try? encoder.encode(pending) {
            try? data.write(to: file, options: .atomic)
        }
    }

    // MARK: - When

    /// Gives each check-in its time and its reason. The time the person
    /// said ("in 20 minutes", "at 5pm", "tomorrow at 9") wins over the
    /// model's, which a small model often gets wrong; the model's "at" or
    /// "minutes" fill in otherwise.
    nonisolated static func resolve(_ actions: [VOAssistantAction], query: String, now: Date = Date()) -> [VOAssistantAction] {
        actions.map { a in
            guard a.type == "check_in" else { return a }
            var a = a
            let model: Date? = {
                if let at = VODateParse.parse(a["at"]), at > now { return at }
                if let minutes = Double(a["minutes"]), minutes > 0 { return now.addingTimeInterval(minutes * 60) }
                return nil
            }()
            a["at"] = (spokenTime(in: query, now: now) ?? model).map(isoLocal) ?? ""
            a["asked"] = query
            if a["prompt"].trimmingCharacters(in: .whitespaces).isEmpty { a["prompt"] = query }
            return a
        }
    }

    nonisolated static func isoLocal(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: date)
    }

    /// "in 20 minutes", "in half an hour", "in a couple of hours", or a
    /// clock time or day the system's date detector finds ("at 5pm",
    /// "tomorrow at 9"). A clock time already past today means tomorrow.
    nonisolated static func spokenTime(in text: String, now: Date = Date()) -> Date? {
        let q = text.lowercased()
        if q.range(of: #"\bin\s+(?:a\s+)?half\s+(?:an\s+)?hour\b"#, options: .regularExpression) != nil {
            return now.addingTimeInterval(1800)
        }
        let words: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
                                       "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "forty five": 45,
                                       "forty-five": 45, "fifty": 50, "a couple": 2, "a couple of": 2, "a few": 3]
        let amount = #"(\d+(?:\.\d+)?|a couple(?: of)?|a few|forty[\s-]five|an?|one|two|three|four|five|six|ten|fifteen|twenty|thirty|forty|fifty)"#
        if let regex = try? NSRegularExpression(pattern: #"\bin\s+"# + amount + #"\s*(seconds?|secs?|minutes?|mins?|hours?|hrs?|days?)\b"#),
           let m = regex.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)),
           let nr = Range(m.range(at: 1), in: q), let ur = Range(m.range(at: 2), in: q) {
            let n = Double(q[nr]) ?? words[String(q[nr])] ?? 1
            let unit = q[ur]
            let seconds: Double = unit.hasPrefix("s") ? 1 : unit.hasPrefix("m") ? 60 : unit.hasPrefix("h") ? 3600 : 86400
            return now.addingTimeInterval(n * seconds)
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let m = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), var date = m.date else { return nil }
        while date < now.addingTimeInterval(-60) { date = date.addingTimeInterval(86400) }
        return date
    }
}
