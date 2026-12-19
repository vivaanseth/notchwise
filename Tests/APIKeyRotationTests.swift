// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Which provider answers move a request on to the next API key, how long a
/// key that failed rests, and the order keys are tried in.
enum APIKeyRotationTests {
    static func run(_ suite: TestSuite) {
        suite.run("API key failures") {
            suite.expect(VOAPIKeyFailure.from(status: 401, message: "Invalid API key") == .refused, "401 refuses the key")
            suite.expect(VOAPIKeyFailure.from(status: 403, message: "Forbidden") == .refused, "403 refuses the key")
            suite.expect(VOAPIKeyFailure.from(status: 402, message: "Insufficient credits") == .noCredit, "OpenRouter's 402 is no credit")
            suite.expect(VOAPIKeyFailure.from(status: 429, message: "Rate limit reached for model") == .limited, "429 is a rate limit")
            suite.expect(VOAPIKeyFailure.from(status: 429, message: "You exceeded your current quota") == .noCredit,
                         "OpenAI's quota 429 is no credit")
            suite.expect(VOAPIKeyFailure.from(status: 400, message: "Gemini: API key not valid. Please pass a valid API key.") == .refused,
                         "Gemini's bad-key 400 refuses the key")
            suite.expect(VOAPIKeyFailure.from(status: 400, message: "Claude: Your credit balance is too low") == .noCredit,
                         "Anthropic's empty balance is no credit")
            suite.expect(VOAPIKeyFailure.from(status: 400, message: "Invalid model") == nil, "a bad request stays with its key")
            suite.expect(VOAPIKeyFailure.from(status: 500, message: "Internal error") == nil, "server trouble stays with its key")
            suite.expect(VOAPIKeyFailure.from(status: 529, message: "Overloaded") == nil, "an overloaded provider stays with its key")

            suite.expect(VOAPIKeyFailure.limited.rest(retryAfter: 20) == 20, "a rate limit rests as long as Retry-After says")
            suite.expect(VOAPIKeyFailure.limited.rest(retryAfter: nil) == 60, "a rate limit rests a minute without Retry-After")
            suite.expect(VOAPIKeyFailure.limited.rest(retryAfter: 0) == 5, "a rate limit rests at least five seconds")
            suite.expect(VOAPIKeyFailure.limited.rest(retryAfter: 99_999) == 3600, "a rate limit rests at most an hour")
            suite.expect(VOAPIKeyFailure.refused.rest(retryAfter: 5) > VOAPIKeyFailure.noCredit.rest(retryAfter: 5),
                         "a refused key rests longer than one out of credit")
        }

        suite.run("API key order") {
            let now = Date(timeIntervalSince1970: 1_000_000)
            func key(_ name: String, restsFor seconds: TimeInterval? = nil, _ failure: VOAPIKeyFailure = .limited) -> VOAPIKey {
                var k = VOAPIKey(account: "api-test-\(name)", name: name, hint: "…\(name)", added: now)
                if let seconds {
                    k.failure = failure
                    k.failedAt = now
                    k.restsUntil = now.addingTimeInterval(seconds)
                }
                return k
            }
            func names(_ keys: [VOAPIKey]) -> [String] { VOAPIKeyOrder.candidates(keys, now: now).map(\.name) }

            suite.expect(names([key("a"), key("b"), key("c")]) == ["a", "b", "c"], "healthy keys keep the person's order")
            suite.expect(names([key("a", restsFor: 30), key("b"), key("c")]) == ["b", "c", "a"], "a resting key waits behind the rest")
            suite.expect(names([key("a", restsFor: 300), key("b", restsFor: 30), key("c")]) == ["c", "b", "a"],
                         "resting keys come back soonest first")
            suite.expect(names([key("a", restsFor: -1), key("b")]) == ["a", "b"], "a key whose rest is over is first again")
            suite.expect(names([key("a", restsFor: 60), key("b", restsFor: 60)]) == ["a", "b"], "keys resting alike keep their order")
            suite.expect(names([]).isEmpty, "no keys, nothing to try")
        }

        suite.run("API key labels") {
            let now = Date(timeIntervalSince1970: 1_000_000)
            suite.expect(VOAPIKey.hint(for: "sk-or-v1-abcdefgh1234") == "…1234", "the hint is the key's last four characters")
            suite.expect(VOAPIKey.hint(for: "short") == "…", "a short key shows none of itself")
            suite.expect(VOAPIKey.newAccount(provider: "groq").hasPrefix("api-groq-"), "each key has its own account")
            suite.expect(VOAPIKey.newAccount(provider: "groq") != VOAPIKey.newAccount(provider: "groq"), "accounts never repeat")
            let one = VOAPIKey(account: "a", name: "Key 1", hint: "…", added: now)
            let three = VOAPIKey(account: "c", name: "Key 3", hint: "…", added: now)
            suite.expect(VOAPIKey.defaultName(after: []) == "Key 1", "the first key is Key 1")
            suite.expect(VOAPIKey.defaultName(after: [one]) == "Key 2", "names count on")
            suite.expect(VOAPIKey.defaultName(after: [one, three]) == "Key 4", "a name already taken is skipped")

            var limited = VOAPIKey(account: "l", name: "L", hint: "…", added: now)
            limited.failure = .limited
            limited.restsUntil = now.addingTimeInterval(40)
            suite.expect(limited.note(at: now) == "Rate-limited — back in 40s", "a rate limit counts down")
            suite.expect(limited.note(at: now.addingTimeInterval(41)) == nil, "the note goes once the rest is over")
            limited.restsUntil = now.addingTimeInterval(600)
            suite.expect(limited.note(at: now) == "Rate-limited — back in 10 min", "a long rest counts in minutes")
            var refused = limited
            refused.failure = .refused
            suite.expect(refused.note(at: now.addingTimeInterval(9_999_999))?.hasPrefix("Refused") == true,
                         "a refused key stays marked until it works")
            suite.expect(one.note(at: now) == nil, "a healthy key has no note")
        }

        suite.run("API key storage") {
            var k = VOAPIKey(account: "api-mistral-1", name: "Work", hint: "…9f3a", added: Date(timeIntervalSince1970: 5))
            k.failure = .noCredit
            k.restsUntil = Date(timeIntervalSince1970: 50)
            let data = try? JSONEncoder().encode([k])
            let back = data.flatMap { try? JSONDecoder().decode([VOAPIKey].self, from: $0) }
            suite.expect(back == [k], "a key's details survive being saved")
            let json = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            suite.expect(!json.contains("secret") && json.contains("…9f3a"), "only the hint is saved, never the secret")
        }
    }
}
