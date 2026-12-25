// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// What a request needs from its brain, read before any AI is asked.
struct VOTaskNeeds: Equatable {
    /// Why the local model can't handle this request, or nil when local fits.
    var escalationReason: String?
    /// The request points at the screen, which the local model can't see.
    var needsScreen: Bool

    /// The request should start with a cloud AI when one is allowed.
    var prefersCloud: Bool { escalationReason != nil || needsScreen }
}

/// Where a stop sits in the waterfall.
enum VOWaterfallRole: Equatable {
    /// The AI chosen as the assistant's brain.
    case primary
    /// The cloud AI chosen for harder requests, first in line after local.
    case escalation
    /// Any other AI, tried when the ones before it are unavailable or fail.
    case fallback
}

/// One brain in the waterfall: a provider and the model it answers with.
struct VOWaterfallStop: Equatable {
    let provider: VOProviderID
    let model: String
    /// Why this stop answers ("long writing", "fallback"), shown on the answer.
    let reason: String?
    let role: VOWaterfallRole
}

/// The choices the waterfall is planned from.
struct VOWaterfallPreferences: Equatable {
    var primary: VOProviderID
    var primaryModel: String
    var localModel: String
    /// Each cloud provider's chosen model.
    var models: [VOProviderID: String]
    /// Harder requests start with the escalation AI first.
    var escalationEnabled: Bool
    var escalationProvider: VOProviderID
    var escalationModel: String
    /// Requests each provider has answered today.
    var todayRequests: [VOProviderID: Int]
    /// The number of requests one AI may answer for the assistant in a day
    /// before it steps out of the waterfall. The primary brain is never capped.
    var dailyLimit: Int
    /// AIs the user turned off. They stay out of every waterfall, including
    /// as the primary brain, the hand-off AI and the local last resort.
    var disabledProviders: Set<VOProviderID> = []
}

/// Plans the order in which brains answer a request, top to bottom. The task
/// decides where the waterfall starts: the local model for everyday asks, the
/// escalation AI (then every other cloud AI) for screen questions, long
/// writing and careful reasoning. If an AI is unavailable or fails, the next
/// stop answers. Every connected AI is in the chain and the local model is the
/// last resort, so there is always at least one stop and a task always has a
/// brain to try.
enum VOWaterfall {
    /// The cloud AIs in the order fallbacks are tried.
    static let cloudOrder: [VOProviderID] = VOProviderID.allCases.filter { !$0.isLocal }

    static func plan(needs: VOTaskNeeds, prefs: VOWaterfallPreferences) -> [VOWaterfallStop] {
        let taskReason = needs.escalationReason ?? (needs.needsScreen ? "needs to see your screen" : nil)
        func model(_ p: VOProviderID) -> String {
            if p.isLocal { return prefs.localModel }
            return p == prefs.primary ? prefs.primaryModel : (prefs.models[p] ?? "")
        }
        // One AI's daily limit; the user's main brain is never capped. A
        // screen question only goes to a cloud AI whose model can see images.
        // An AI turned off in Settings → Apps is never tried.
        func usable(_ p: VOProviderID, _ m: String) -> Bool {
            if prefs.disabledProviders.contains(p) { return false }
            if p != prefs.primary, (prefs.todayRequests[p] ?? 0) >= prefs.dailyLimit { return false }
            if needs.needsScreen, !p.seesImages(model: m) { return false }
            return true
        }
        let local = VOWaterfallStop(provider: .ollama, model: prefs.localModel, reason: nil, role: .primary)
        // The local model is the last resort even for a screen question it
        // cannot see: it is left out only when the user turns it off.
        let localAllowed = !prefs.disabledProviders.contains(.ollama)

        // The cloud hand-off for harder asks: first in line after local for an
        // everyday ask, and first overall for a harder one.
        let escalationAllowed = prefs.escalationEnabled && !prefs.escalationProvider.isLocal
            && prefs.escalationProvider != prefs.primary
            && usable(prefs.escalationProvider, prefs.escalationModel)
        let escalation = escalationAllowed
            ? VOWaterfallStop(provider: prefs.escalationProvider, model: prefs.escalationModel,
                              reason: needs.prefersCloud ? taskReason : "fallback", role: .escalation)
            : nil

        var clouds: [VOWaterfallStop] = []
        if let escalation { clouds.append(escalation) }
        for p in cloudOrder where p != prefs.primary {
            if p == prefs.escalationProvider, escalation != nil { continue }
            let m = model(p)
            guard usable(p, m) else { continue }
            clouds.append(VOWaterfallStop(provider: p, model: m, reason: "fallback", role: .fallback))
        }

        if prefs.primary.isLocal {
            // The local AI turned off: the cloud AIs answer alone.
            guard localAllowed else { return clouds }
            // Harder asks start with the cloud AIs when escalation is on. With
            // it off, or for everyday asks, the local model starts; either way
            // every cloud AI stands behind it and local answers last.
            if needs.prefersCloud, prefs.escalationEnabled, !clouds.isEmpty {
                return clouds + [VOWaterfallStop(provider: .ollama, model: prefs.localModel,
                                                 reason: "fallback", role: .fallback)]
            }
            return [local] + clouds
        }

        // A cloud AI is the chosen brain. It answers first when it can do the
        // task; the other cloud AIs follow and the local model is the last resort.
        var stops: [VOWaterfallStop] = []
        if usable(prefs.primary, prefs.primaryModel) {
            stops.append(VOWaterfallStop(provider: prefs.primary, model: prefs.primaryModel,
                                         reason: needs.prefersCloud ? taskReason : nil, role: .primary))
        }
        stops.append(contentsOf: clouds)
        if localAllowed {
            stops.append(VOWaterfallStop(provider: .ollama, model: prefs.localModel, reason: "fallback", role: .fallback))
        }
        return stops
    }
}

// MARK: - Running the waterfall

/// What one stop gave back: an answer, or (from the local model) a request
/// for a bigger AI.
enum VOWaterfallOutcome<Result> {
    case answered(Result)
    case askedForHelp
}

/// Why one stop in the waterfall did not answer.
enum VOWaterfallRunner {
    struct Miss: Equatable {
        enum Kind: Equatable { case unavailable, failed, askedForHelp }
        let provider: VOProviderID
        let kind: Kind
        /// The reason it was unavailable, or the error it failed with.
        let message: String?

        var text: String {
            switch kind {
            case .askedForHelp: return "\(provider.displayName): asked for a bigger model"
            case .unavailable, .failed: return "\(provider.displayName): \(message ?? "couldn't answer")"
            }
        }
    }

    struct Run<Result> {
        let result: Result
        let stop: VOWaterfallStop
        /// Why this stop answered ("long writing", "fallback", "the local
        /// model asked for help"), shown in the answer's caption.
        let reason: String?
        let missed: [Miss]
    }

    /// Tries each stop in order until one answers. A stop that is surely
    /// unavailable is skipped; a stop that fails is left for the next one;
    /// the local model asking for help hands the request to the next brain.
    static func run<Result>(
        _ stops: [VOWaterfallStop],
        unavailable: (VOWaterfallStop) -> String?,
        before: (@MainActor (VOWaterfallStop, String?) -> Void)? = nil,
        send: (VOWaterfallStop) async throws -> VOWaterfallOutcome<Result>
    ) async throws -> Run<Result> {
        var missed: [Miss] = []
        var localAskedForHelp = false
        for stop in stops {
            if Task.isCancelled { throw CancellationError() }
            if let why = unavailable(stop) {
                missed.append(Miss(provider: stop.provider, kind: .unavailable, message: why))
                continue
            }
            let why = localAskedForHelp && stop.reason == "fallback" ? "the local model asked for help" : stop.reason
            localAskedForHelp = false
            if let before { await before(stop, why) }
            do {
                switch try await send(stop) {
                case .answered(let result):
                    return Run(result: result, stop: stop, reason: why, missed: missed)
                case .askedForHelp:
                    localAskedForHelp = true
                    missed.append(Miss(provider: stop.provider, kind: .askedForHelp, message: nil))
                }
            } catch {
                if Task.isCancelled { throw CancellationError() }
                missed.append(Miss(provider: stop.provider, kind: .failed, message: error.localizedDescription))
            }
        }
        throw VOWaterfallStopped(missed: missed)
    }
}

/// The whole waterfall was tried and no AI answered.
struct VOWaterfallStopped: LocalizedError {
    let missed: [VOWaterfallRunner.Miss]
    var errorDescription: String? {
        guard !missed.isEmpty else { return "No AI is set up to answer. Pick one in Settings → Assistant." }
        return "No AI could answer. " + missed.map(\.text).joined(separator: "; ") + "."
    }
}
