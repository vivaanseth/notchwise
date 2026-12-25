// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The assistant's waterfall: which AI answers a task first, which ones stand
/// behind it, and how a request runs down the chain when one is unavailable
/// or fails.
enum VOWaterfallTests {
    private static let chosenModels: [VOProviderID: String] = [
        .claude: "claude-haiku-5-5",
        .chatgpt: "gpt-5-mini",
        .gemini: "gemini-2.5-flash",
        .openrouter: "openrouter/auto",
        .groq: "llama-3.3-70b-versatile",
        .mistral: "mistral-small-latest",
    ]

    private static let everyCloudAtLimit: [VOProviderID: Int] = Dictionary(
        uniqueKeysWithValues: VOProviderID.allCases.filter { !$0.isLocal }.map { ($0, 25) })

    private static func prefs(
        primary: VOProviderID = .ollama,
        primaryModel: String = "qwen2.5:1.5b",
        escalationEnabled: Bool = true,
        escalationProvider: VOProviderID = .claude,
        escalationModel: String = "haiku",
        requestsToday: [VOProviderID: Int] = [:],
        dailyLimit: Int = 25,
        models: [VOProviderID: String] = VOWaterfallTests.chosenModels,
        disabled: Set<VOProviderID> = []
    ) -> VOWaterfallPreferences {
        VOWaterfallPreferences(
            primary: primary,
            primaryModel: primaryModel,
            localModel: "qwen2.5:1.5b",
            models: models,
            escalationEnabled: escalationEnabled,
            escalationProvider: escalationProvider,
            escalationModel: escalationModel,
            todayRequests: requestsToday,
            dailyLimit: dailyLimit,
            disabledProviders: disabled
        )
    }

    private final class Box<T>: @unchecked Sendable {
        var value: T?
        init(_ value: T? = nil) { self.value = value }
    }

    /// Runs an async waterfall on another thread and waits for its result,
    /// so each test case reads like the synchronous checks around it.
    private static func awaitRun<T>(_ work: @escaping () async throws -> T) -> Result<T, Error> {
        let box = Box<Result<T, Error>>()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            do { box.value = .success(try await work()) } catch { box.value = .failure(error) }
            done.signal()
        }
        done.wait()
        return box.value!
    }

    static func run(_ suite: TestSuite) {
        suite.run("Waterfall order from the task") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let screen = VOTaskNeeds(escalationReason: "needs to see your screen", needsScreen: true)
            let local = prefs()

            suite.expect(VOWaterfall.cloudOrder == [.claude, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "the cloud fallbacks keep one fixed order")

            let normal = VOWaterfall.plan(needs: everyday, prefs: local)
            suite.expect(normal.map(\.provider) == [.ollama, .claude, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "an everyday ask starts at local and falls through every cloud AI: \(normal.map(\.provider))")
            suite.expect(normal.first?.role == .primary && normal.first?.reason == nil && normal.first?.model == "qwen2.5:1.5b",
                         "the local model is the primary brain for everyday asks")
            suite.expect(normal[1].role == .escalation && normal[1].model == "haiku" && normal[1].reason == "fallback",
                         "the chosen cloud hand-off is the second stop on an everyday ask")
            suite.expect(normal.dropFirst(2).allSatisfy { $0.role == .fallback && $0.reason == "fallback" },
                         "the remaining cloud AIs are fallbacks")
            suite.expect(normal.first { $0.provider == .chatgpt }?.model == "gpt-5-mini"
                         && normal.first { $0.provider == .openrouter }?.model == "openrouter/auto",
                         "each extra cloud AI is asked with its own chosen model")

            let long = VOWaterfall.plan(needs: writing, prefs: local)
            suite.expect(long.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "a harder ask starts at the cloud hand-off and keeps local as the last resort: \(long.map(\.provider))")
            suite.expect(long.first?.role == .escalation && long.first?.model == "haiku" && long.first?.reason == "long writing",
                         "the first stop on a harder ask is the escalation AI, with the task's reason")
            suite.expect(long.last?.provider == .ollama && long.last?.role == .fallback && long.last?.reason == "fallback",
                         "local is the last stop on a harder ask")

            let seen = VOWaterfall.plan(needs: screen, prefs: local)
            suite.expect(seen.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .mistral, .ollama],
                         "a screen question starts at the cloud AI that can see and skips blind cloud models: \(seen.map(\.provider))")
            suite.expect(seen.first?.reason == "needs to see your screen",
                         "a screen question says it needs to see the screen")
            suite.expect(seen.last?.provider == .ollama, "local still stands behind a screen question")
        }

        suite.run("A turned-off AI stays out of the waterfall") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let offClaude = VOWaterfall.plan(needs: everyday, prefs: prefs(disabled: [.claude]))
            suite.expect(offClaude.map(\.provider) == [.ollama, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "a cloud AI turned off is left out of every chain: \(offClaude.map(\.provider))")
            let offHandoff = VOWaterfall.plan(needs: writing, prefs: prefs(disabled: [.claude]))
            suite.expect(offHandoff.map(\.provider) == [.chatgpt, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "harder asks start at the next cloud AI when the hand-off AI is turned off: \(offHandoff.map(\.provider))")
            let offLocal = VOWaterfall.plan(needs: everyday, prefs: prefs(disabled: [.ollama]))
            suite.expect(offLocal.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "with local AI turned off, everyday asks start at the first cloud AI: \(offLocal.map(\.provider))")
            let cloudBrainOff = VOWaterfall.plan(needs: everyday, prefs: prefs(primary: .chatgpt, primaryModel: "gpt-5-mini",
                                                                           disabled: [.chatgpt]))
            suite.expect(cloudBrainOff.map(\.provider) == [.claude, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "a turned-off main cloud brain is skipped like any other stop: \(cloudBrainOff.map(\.provider))")
            let none = VOWaterfall.plan(needs: everyday, prefs: prefs(disabled: Set(VOProviderID.allCases)))
            suite.expect(none.isEmpty, "with every AI turned off there are no stops, so no AI is asked")
        }

        suite.run("Waterfall always has a stop") {
            let needs = [VOTaskNeeds(escalationReason: nil, needsScreen: false),
                         VOTaskNeeds(escalationReason: "long writing", needsScreen: false),
                         VOTaskNeeds(escalationReason: "needs to see your screen", needsScreen: true)]
            for primary in VOProviderID.allCases {
                for enabled in [false, true] {
                    for underLimit in [false, true] {
                        for escalation in VOProviderID.allCases {
                            let p = prefs(primary: primary,
                                          primaryModel: primary.isLocal ? "qwen2.5:1.5b" : chosenModels[primary] ?? "",
                                          escalationEnabled: enabled, escalationProvider: escalation, escalationModel: "haiku",
                                          requestsToday: underLimit ? [:] : everyCloudAtLimit)
                            for need in needs {
                                let stops = VOWaterfall.plan(needs: need, prefs: p)
                                let tag = "primary \(primary.rawValue), enabled \(enabled), under limit \(underLimit), escalation \(escalation.rawValue)"
                                suite.expect(!stops.isEmpty, "a task always has a brain to try: \(tag)")
                                suite.expect(stops.contains { $0.provider == .ollama }, "local is in every waterfall: \(tag)")
                                suite.expect(Set(stops.map(\.provider)).count == stops.count, "no AI appears twice in one waterfall: \(tag)")
                                if !primary.isLocal {
                                    if need.needsScreen, !primary.seesImages(model: p.primaryModel) {
                                        suite.expect(!stops.contains { $0.provider == primary },
                                                     "a cloud brain that cannot see steps aside for a screen question: \(tag)")
                                    } else {
                                        suite.expect(stops.first?.provider == primary, "the chosen cloud brain answers first: \(tag)")
                                    }
                                    suite.expect(stops.last?.provider == .ollama, "local is the last resort after a cloud brain: \(tag)")
                                } else if need.prefersCloud, enabled {
                                    suite.expect(stops.last?.provider == .ollama, "local answers last when a cloud AI is tried first: \(tag)")
                                }
                            }
                        }
                    }
                }
            }
        }

        suite.run("Waterfall hand-off off keeps cloud backups") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let off = VOWaterfall.plan(needs: everyday, prefs: prefs(escalationEnabled: false))
            suite.expect(off.map(\.provider) == [.ollama, .claude, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "with hand-off off an everyday ask still falls back through every cloud AI: \(off.map(\.provider))")
            suite.expect(off.first?.role == .primary && off[1].role == .fallback && off[1].reason == "fallback"
                         && off[1].model == "claude-haiku-5-5",
                         "with hand-off off cloud AIs are plain fallbacks with their own chosen models")
            let offHard = VOWaterfall.plan(needs: writing, prefs: prefs(escalationEnabled: false))
            suite.expect(offHard.map(\.provider) == off.map(\.provider) && offHard.first?.role == .primary,
                         "with hand-off off a harder ask starts locally and keeps every cloud AI behind it: \(offHard.map(\.provider))")
            let cloudBrain = VOWaterfall.plan(needs: everyday, prefs: prefs(primary: .chatgpt, primaryModel: "gpt-5-mini",
                                                                           escalationEnabled: false))
            suite.expect(cloudBrain.map(\.provider) == [.chatgpt, .claude, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "with hand-off off a cloud brain still has cloud backups and local last: \(cloudBrain.map(\.provider))")
        }

        suite.run("Waterfall capped escalation AI") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let capped = VOWaterfall.plan(needs: writing, prefs: prefs(requestsToday: [.claude: 25]))
            suite.expect(capped.map(\.provider) == [.chatgpt, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "an escalation AI past its daily limit steps out and the next cloud AI answers: \(capped.map(\.provider))")
            let cappedLocal = VOWaterfall.plan(needs: everyday, prefs: prefs(requestsToday: [.claude: 25]))
            suite.expect(cappedLocal.map(\.provider) == [.ollama, .chatgpt, .gemini, .openrouter, .groq, .mistral],
                         "a capped escalation AI is not used as a fallback either: \(cappedLocal.map(\.provider))")
            let under = VOWaterfall.plan(needs: everyday, prefs: prefs(requestsToday: [.claude: 24]))
            suite.expect(under.first { $0.provider == .claude }?.model == "haiku",
                         "a cloud AI under its daily limit stays in the waterfall")
        }

        suite.run("Waterfall daily limit and screen sight") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let screen = VOTaskNeeds(escalationReason: "needs to see your screen", needsScreen: true)
            let allCapped = prefs(requestsToday: everyCloudAtLimit)
            suite.expect(VOWaterfall.plan(needs: everyday, prefs: allCapped).map(\.provider) == [.ollama],
                         "with every cloud AI at its daily limit an everyday ask stays on the local model")
            suite.expect(VOWaterfall.plan(needs: writing, prefs: allCapped).map(\.provider) == [.ollama],
                         "with every cloud AI at its daily limit a harder ask falls back to the local model")
            let mainBrain = prefs(primary: .chatgpt, primaryModel: "gpt-5-mini", requestsToday: everyCloudAtLimit)
            let cappedBrain = VOWaterfall.plan(needs: everyday, prefs: mainBrain)
            suite.expect(cappedBrain.map(\.provider) == [.chatgpt, .ollama],
                         "the main brain is never capped while other cloud AIs step out: \(cappedBrain.map(\.provider))")

            suite.expect(!VOProviderID.groq.seesImages(model: "llama-3.3-70b-versatile")
                         && !VOProviderID.groq.seesImages(model: "openai/gpt-oss-120b")
                         && !VOProviderID.groq.seesImages(model: "llama-3.1-8b-instant"),
                         "Groq's text models cannot see images")
            suite.expect(VOProviderID.groq.seesImages(model: "meta-llama/llama-4-scout-17b-16e-instruct"),
                         "Groq's vision model can see images")
            suite.expect(VOProviderID.claude.seesImages(model: "claude-haiku-5-5")
                         && VOProviderID.chatgpt.seesImages(model: "gpt-5-mini")
                         && VOProviderID.gemini.seesImages(model: "gemini-2.5-flash")
                         && VOProviderID.mistral.seesImages(model: "mistral-small-latest")
                         && VOProviderID.openrouter.seesImages(model: "openrouter/auto"),
                         "the other cloud AIs see images")
            suite.expect(!VOProviderID.ollama.seesImages(model: "qwen2.5:1.5b"),
                         "the local model does not see images")

            let textOnly = VOWaterfall.plan(needs: VOTaskNeeds(escalationReason: "long writing", needsScreen: false), prefs: prefs())
            suite.expect(textOnly.contains { $0.provider == .groq },
                         "a text-only question still uses a text-only cloud AI")
            let seenLocal = VOWaterfall.plan(needs: screen, prefs: prefs())
            suite.expect(seenLocal.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .mistral, .ollama]
                         && !seenLocal.contains { $0.provider == .groq },
                         "a screen question skips cloud models that cannot see images: \(seenLocal.map(\.provider))")
            let blindBrain = prefs(primary: .groq, primaryModel: "llama-3.3-70b-versatile")
            let seenBlind = VOWaterfall.plan(needs: screen, prefs: blindBrain)
            suite.expect(seenBlind.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .mistral, .ollama],
                         "a blind cloud brain steps aside for a screen question: \(seenBlind.map(\.provider))")
            let seeingBrain = prefs(primary: .groq, primaryModel: "meta-llama/llama-4-scout-17b-16e-instruct")
            suite.expect(VOWaterfall.plan(needs: screen, prefs: seeingBrain).first?.provider == .groq,
                         "a cloud brain that can see starts a screen question")
            let seeingEscalation = prefs(escalationProvider: .groq,
                                         escalationModel: "meta-llama/llama-4-scout-17b-16e-instruct")
            suite.expect(VOWaterfall.plan(needs: screen, prefs: seeingEscalation).first?.provider == .groq,
                         "a hand-off AI that can see starts a screen question")
            let blindEscalation = prefs(escalationProvider: .groq, escalationModel: "llama-3.3-70b-versatile")
            let screenBlindEsc = VOWaterfall.plan(needs: screen, prefs: blindEscalation)
            suite.expect(screenBlindEsc.first?.provider == .claude && !screenBlindEsc.contains { $0.provider == .groq },
                         "a hand-off AI that cannot see is skipped for a screen question: \(screenBlindEsc.map(\.provider))")
        }

        suite.run("Waterfall with a cloud brain") {
            let everyday = VOTaskNeeds(escalationReason: nil, needsScreen: false)
            let writing = VOTaskNeeds(escalationReason: "long writing", needsScreen: false)
            let chatgpt = prefs(primary: .chatgpt, primaryModel: "gpt-5-mini")
            let normal = VOWaterfall.plan(needs: everyday, prefs: chatgpt)
            suite.expect(normal.map(\.provider) == [.chatgpt, .claude, .gemini, .openrouter, .groq, .mistral, .ollama],
                         "a cloud primary answers first and local is the last resort: \(normal.map(\.provider))")
            suite.expect(normal.first?.role == .primary && normal.first?.model == "gpt-5-mini" && normal.first?.reason == nil,
                         "the cloud primary keeps its chosen model")
            suite.expect(normal.last?.provider == .ollama && normal.last?.role == .fallback,
                         "local stands last behind a cloud primary")
            let hard = VOWaterfall.plan(needs: writing, prefs: chatgpt)
            suite.expect(hard.map(\.provider) == normal.map(\.provider) && hard.first?.reason == "long writing",
                         "a harder ask keeps the cloud primary first and says why")
            let same = VOWaterfall.plan(needs: everyday, prefs: prefs(primary: .claude, primaryModel: "claude-sonnet-5-5",
                                                                    escalationProvider: .claude))
            suite.expect(same.map(\.provider) == [.claude, .chatgpt, .gemini, .openrouter, .groq, .mistral, .ollama]
                         && same.first?.model == "claude-sonnet-5-5",
                         "an escalation AI that is also the primary never repeats")
        }

        suite.run("Waterfall runner falls through unavailable and failed AIs") {
            let stops = [
                VOWaterfallStop(provider: .ollama, model: "qwen2.5:1.5b", reason: nil, role: .primary),
                VOWaterfallStop(provider: .claude, model: "haiku", reason: "fallback", role: .escalation),
                VOWaterfallStop(provider: .chatgpt, model: "gpt-5-mini", reason: "fallback", role: .fallback),
            ]
            let tried = Box<[VOProviderID]>([])
            let answer = awaitRun { [tried] in
                try await VOWaterfallRunner.run(stops, unavailable: { stop in
                    stop.provider == .claude ? "no Claude API key is saved" : nil
                }, send: { stop in
                    tried.value = (tried.value ?? []) + [stop.provider]
                    if stop.provider == .ollama { throw VOError("Ollama isn't running") }
                    return .answered("from \(stop.provider.rawValue)")
                })
            }
            guard case .success(let run) = answer else {
                suite.expect(false, "the runner answers when a later AI works")
                return
            }
            suite.expect(run.result == "from chatgpt", "the next AI that works answers")
            suite.expect(run.stop.provider == .chatgpt, "the run names the AI that answered")
            suite.expect(tried.value == [.ollama, .chatgpt],
                         "an unavailable AI is skipped without being asked: \(String(describing: tried.value))")
            suite.expect(run.missed.map(\.provider) == [.ollama, .claude],
                         "every failed or skipped AI is remembered: \(run.missed.map(\.provider))")
            suite.expect(run.missed.first?.kind == .failed && run.missed.last?.kind == .unavailable
                         && run.missed.last?.message == "no Claude API key is saved",
                         "a failure and an unavailable AI are told apart")
        }

        suite.run("Waterfall runner hands a local request for help to the next AI") {
            let local = VOWaterfallStop(provider: .ollama, model: "qwen2.5:1.5b", reason: nil, role: .primary)
            let claude = VOWaterfallStop(provider: .claude, model: "haiku", reason: "fallback", role: .escalation)
            let gemini = VOWaterfallStop(provider: .gemini, model: "gemini-2.5-flash", reason: "fallback", role: .fallback)

            let helped = awaitRun {
                try await VOWaterfallRunner.run([local, claude], unavailable: { _ in nil }, send: { stop -> VOWaterfallOutcome<String> in
                    if stop.provider == .ollama { return .askedForHelp }
                    return .answered("from claude")
                })
            }
            guard case .success(let helpedRun) = helped else {
                suite.expect(false, "the cloud AI answers when the local model asks for help")
                return
            }
            suite.expect(helpedRun.stop.provider == .claude && helpedRun.result == "from claude",
                         "the cloud AI after the local model answers")
            suite.expect(helpedRun.reason == "the local model asked for help",
                         "the answer says the local model asked for help: \(helpedRun.reason ?? "nil")")
            suite.expect(helpedRun.missed.map(\.kind) == [.askedForHelp],
                         "the local model's ask is remembered as a request for help")

            let failedThenAnswered = awaitRun {
                try await VOWaterfallRunner.run([local, claude, gemini], unavailable: { _ in nil }, send: { stop -> VOWaterfallOutcome<String> in
                    switch stop.provider {
                    case .ollama: return .askedForHelp
                    case .claude: throw VOError("Claude timed out")
                    default: return .answered("from gemini")
                    }
                })
            }
            guard case .success(let run) = failedThenAnswered else {
                suite.expect(false, "the runner keeps going after a cloud AI fails")
                return
            }
            suite.expect(run.stop.provider == .gemini && run.result == "from gemini",
                         "the next cloud AI answers after one fails")
            suite.expect(run.reason == "fallback",
                         "only the AI right after the local ask says it answered for that reason: \(run.reason ?? "nil")")
            suite.expect(run.missed.map(\.kind) == [.askedForHelp, .failed],
                         "the local ask and the failed cloud AI are both remembered")
        }

        suite.run("Waterfall runner reports when no AI answers") {
            let claude = VOWaterfallStop(provider: .claude, model: "haiku", reason: nil, role: .primary)
            let local = VOWaterfallStop(provider: .ollama, model: "qwen2.5:1.5b", reason: "fallback", role: .fallback)
            let none: Result<VOWaterfallRunner.Run<String>, Error> = awaitRun {
                try await VOWaterfallRunner.run([claude, local], unavailable: { _ in nil }, send: { stop -> VOWaterfallOutcome<String> in
                    if stop.provider == .ollama { return .askedForHelp }
                    throw VOError("Claude is down")
                })
            }
            guard case .failure(let error) = none, let stopped = error as? VOWaterfallStopped else {
                suite.expect(false, "the runner throws when no AI answers")
                return
            }
            suite.expect(stopped.missed.map(\.kind) == [.failed, .askedForHelp],
                         "the failure remembers the cloud error and the local request for help")
            suite.expect(stopped.errorDescription?.contains("Claude: Claude is down") == true,
                         "the failure names the AI and its error: \(stopped.errorDescription ?? "nil")")

            let empty: Result<VOWaterfallRunner.Run<String>, Error> = awaitRun {
                try await VOWaterfallRunner.run([], unavailable: { _ in nil }, send: { _ -> VOWaterfallOutcome<String> in .answered("") })
            }
            guard case .failure(let emptyError) = empty, let emptyStopped = emptyError as? VOWaterfallStopped else {
                suite.expect(false, "an empty waterfall throws instead of hanging")
                return
            }
            suite.expect(emptyStopped.missed.isEmpty
                         && emptyStopped.errorDescription?.contains("No AI is set up to answer") == true,
                         "an empty waterfall says no AI is set up: \(emptyStopped.errorDescription ?? "nil")")
        }
    }
}
