// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (Agent/AgentController.swift) into Vorssaint + VoiceOS.

import AppKit

enum VOAssistantPhase: Equatable {
    case collapsed, idle, listening, transcribing, thinking, answered
}

enum VOActionState: Equatable {
    case needsConfirm, running, done(String), failed(String), cancelled
}

struct VOAssistantActionItem: Identifiable, Equatable {
    var id: UUID { action.id }
    var action: VOAssistantAction
    var state: VOActionState
    var editing = false
    var files: [URL] = []
}

struct VOAssistantTurn: Identifiable, Equatable {
    let id = UUID()
    var query: String
    var provider: VOProviderID
    var say = ""
    var detail: String?
    var actions: [VOAssistantActionItem] = []
    var error: String?
    var thinking = true
    var usedScreen = false
    var via = ""          // which brain answered, and why if it wasn't the local one
    /// Next asks offered under the answer, one tap away.
    var followups: [String] = []
    /// Brought up by a check-in come due, not asked just now.
    var checkIn = false
}

/// Agent Mode: hold ⌘ (or type into the notch), say what you want, and VoiceOS answers out loud
/// and prepares actions — anything that sends or changes something waits for confirmation.
@MainActor
final class VOAssistantController: ObservableObject {
    static let shared = VOAssistantController()

    @Published var expanded = false
    @Published var phase: VOAssistantPhase = .collapsed
    @Published var input = ""
    @Published var live = ""
    @Published var level: Float = 0
    @Published var turns: [VOAssistantTurn] = []
    /// Whether the page shows the conversation rather than the island's home.
    /// Closing the island puts it away; the turns stay a while as context
    /// for a follow-up, and asking brings them back.
    @Published var showsConversation = false
    @Published var hint: String?
    @Published var focusToken = 0
    @Published var hovering = false {
        didSet { hovering ? cancelAutoCollapse() : scheduleAutoCollapse() }
    }

    private let settings = VOSettings.shared
    private var session: VOSpeechSession?
    private var screenshot: Task<URL?, Never>?
    private var context: VOFrontContext?
    /// Text selected in the app in front when the island opened, which the
    /// hub offers quick asks about.
    var frontSelection: String? { context?.selectedText }
    private var listenStarted = Date()
    private var collapseWork: DispatchWorkItem?
    private var lastActivity = Date.distantPast
    private var running: Task<Void, Never>?
    /// The island closed the page itself, so closing must not ask it again.
    private var closingFromIsland = false
    /// The local model thinking of follow-ups, after an answer.
    private var followupTask: Task<Void, Never>?

    // MARK: - Open / close

    func open(focus: Bool) {
        if Date().timeIntervalSince(lastActivity) > 300, !hasPendingWork { turns.removeAll(); showsConversation = false }
        if context == nil || !expanded { context = VOAccessibility.frontContext() }
        expanded = true
        if phase == .collapsed { phase = showsConversation ? .answered : .idle }
        cancelAutoCollapse()
        VOIsland.present(focus: focus)
        if focus {
            focusToken += 1
        }
    }

    func toggle() { expanded ? close() : open(focus: true) }

    /// The island showed the assistant's page by itself: the idle island
    /// clicked, its shortcut, a section picked, or a strip.
    func islandDidOpen(focus: Bool) {
        if !expanded {
            if Date().timeIntervalSince(lastActivity) > 300, !hasPendingWork { turns.removeAll(); showsConversation = false }
            if context == nil { context = VOAccessibility.frontContext() }
            expanded = true
            if phase == .collapsed { phase = showsConversation ? .answered : .idle }
            if focus { focusToken += 1 }
            scheduleAutoCollapse()
        }
    }

    /// The island closed, or moved to another page.
    func islandDidClose() {
        guard expanded else { return }
        closingFromIsland = true
        close()
        closingFromIsland = false
    }

    /// Listening, transcribing, thinking or waiting on a confirmation: the
    /// island keeps the page open through clicks away, as VoiceOS's notch did.
    var holdsIsland: Bool { phase == .listening || phase == .transcribing || hasPendingWork }

    /// What the closed island shows while the assistant works.
    var islandActivity: VOIslandActivity? {
        if phase == .listening { return .listening }
        if phase == .transcribing || turns.contains(where: \.thinking) { return .thinking }
        if turns.contains(where: { $0.actions.contains { $0.state == .needsConfirm } }) { return .confirming }
        if VOAssistantVoice.shared.speaking { return .speaking }
        return nil
    }

    func close() {
        session?.cancel()
        session = nil
        VOAssistantVoice.shared.stop()
        cancelAutoCollapse()
        expanded = false
        phase = .collapsed
        // Opened again, the island shows its home, not the last answer.
        if !hasPendingWork { showsConversation = false }
        hint = nil
        live = ""
        level = 0
        // Closed by the island itself, it keeps its keyboard for the page it
        // moved to, or has already given it back as it closed.
        if !closingFromIsland {
            VOIsland.releaseKeyFocus(reactivate: context?.pid)
            VOIsland.dismiss()
        }
        context = nil
    }

    var hasPendingWork: Bool {
        turns.contains { t in t.thinking || t.actions.contains { $0.state == .needsConfirm || $0.state == .running } }
    }

    // MARK: - Voice

    func startListening() {
        if VORuntime.microphoneIsMuted {
            open(focus: false)
            hint = VORuntime.microphoneMutedHint
            return
        }
        let perms = VOPermissions.shared
        perms.refresh()
        guard perms.microphone else {
            open(focus: false)
            hint = "Allow microphone access to talk to Notchwise."
            perms.requestMicrophone()
            return
        }
        if settings.speechEngine == .apple && !perms.speech {
            open(focus: false)
            hint = "Allow speech recognition to talk to Notchwise."
            perms.requestSpeech()
            return
        }
        VOAssistantVoice.shared.stop()
        // Kokoro loads while the question is asked, ready for the answer, and
        // a local model's Ollama opens now if it is closed.
        VOAssistantVoice.shared.warmUp()
        VOLocalModels.shared.startAhead(if: settings.agentProvider.isLocal && settings.isProviderEnabled(.ollama))
        VODictationController.shared.cancel()
        if !expanded { context = VOAccessibility.frontContext() }
        if Date().timeIntervalSince(lastActivity) > 300, !hasPendingWork { turns.removeAll(); showsConversation = false }
        expanded = true
        phase = .listening
        VOIsland.present(focus: false)
        hint = nil
        live = ""
        cancelAutoCollapse()
        screenshot = wantsScreenshot ? Task { await VOScreenGrab.captureAroundCursor() } : nil

        let s = VOSpeechSession(engine: settings.speechEngine)
        s.onPartial = { [weak self] t in self?.live = t }
        s.onLevel = { [weak self] l in self?.level = l }
        do {
            try s.start()
            session = s
            listenStarted = Date()
            VOSounds.start()
        } catch {
            phase = showsConversation ? .answered : .idle
            hint = error.localizedDescription
        }
    }

    func stopListening() {
        guard phase == .listening, let s = session else { return }
        session = nil
        VOSounds.stop()
        phase = .transcribing
        level = 0
        Task {
            let (text, _) = await s.stop()
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty {
                phase = showsConversation ? .answered : .idle
                hint = "Didn't catch that — hold \(settings.agentTrigger.label) and speak."
                scheduleAutoCollapse(after: 4)
            } else {
                submit(t, voice: true)
            }
        }
    }

    func cancelListening() {
        session?.cancel()
        session = nil
        level = 0
        if !showsConversation { close() } else { phase = .answered; scheduleAutoCollapse() }
    }

    private var wantsScreenshot: Bool { settings.isEnabled(.pointAndAsk) && VOScreenGrab.hasPermission }

    // MARK: - Asking

    /// `voice` when the words were heard rather than typed: typed, its names
    /// are learned as written; heard, the answer's spellings are.
    func submit(_ raw: String, voice: Bool = false, checkIn: VOCheckIn? = nil) {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        if !voice, checkIn == nil, !dryRun { VOVocabularyMemory.shared.learnTyped(query) }
        followupTask?.cancel()
        input = ""
        live = ""
        hint = nil
        lastActivity = Date()
        if context == nil { context = VOAccessibility.frontContext() }
        if checkIn == nil, screenshot == nil, wantsScreenshot { screenshot = Task { await VOScreenGrab.captureAroundCursor() } }
        let provider = settings.agentProvider
        VOLocalModels.shared.startAhead(if: provider.isLocal && settings.isProviderEnabled(.ollama))
        var turn = VOAssistantTurn(query: query, provider: provider)
        turn.checkIn = checkIn != nil
        let history = Array(turns.suffix(6))
        turns.append(turn)
        if turns.count > 20 { turns.removeFirst(turns.count - 20) }
        showsConversation = true
        phase = .thinking
        cancelAutoCollapse()

        let ctx = context ?? VOAccessibility.frontContext()
        let shotTask = screenshot
        screenshot = nil
        let spoken = Date().timeIntervalSince(listenStarted)
        // A check-in tells the model what it is for: the words that set it,
        // and that it is due now.
        let asked = checkIn.map { c in
            "(A check-in the user set at \(c.created.formatted(date: .omitted, time: .shortened)), saying \"\(c.asked)\". It is due now.) \(query)"
        } ?? query
        running = Task { await run(turnID: turn.id, query: asked, provider: provider, ctx: ctx, history: history, shot: shotTask,
                                   spoken: spoken, voice: voice, checkIn: checkIn != nil) }
    }

    /// A check-in come due: the island opens and the assistant takes it up
    /// as if just asked. Not while the person is talking, typing or waiting
    /// on an answer; it is tried again shortly.
    func checkIn(_ c: VOCheckIn) -> Bool {
        guard settings.isEnabled(.checkIns) else { return false }
        guard phase != .listening, phase != .transcribing, !turns.contains(where: \.thinking), !VOIsland.isTyping else { return false }
        if Date().timeIntervalSince(lastActivity) > 300, !hasPendingWork { turns.removeAll() }
        VOSounds.checkIn()
        open(focus: false)
        submit(c.prompt, checkIn: c)
        return true
    }

    /// Hands a question to Freebuff: copied, with Freebuff opened.
    func askFreebuff(_ turn: VOAssistantTurn) {
        Task {
            do { hint = try await VOFreebuff.handOff(turn.query) + "." } catch { hint = error.localizedDescription }
            lastActivity = Date()
            scheduleAutoCollapse()
        }
    }

    /// Under the last answer, an Ask Freebuff for a question that was
    /// answered (not one that only did something), while Freebuff is on.
    func offersFreebuff(for turn: VOAssistantTurn) -> Bool {
        settings.isEnabled(.freebuff) && !turn.checkIn && !turn.thinking && VOFreebuff.isInstalled
            && turn.actions.allSatisfy { $0.action.type == "web_search" }
    }

    /// The follow-ups shown under the last answer are let go of with it.
    func startNewConversation() {
        followupTask?.cancel()
        turns.removeAll()
        showsConversation = false
        phase = .idle
    }

    /// Screenshots add ~5–10s per request, so only send one when the request points at something on screen.
    static func refersToScreen(_ q: String) -> Bool {
        let pattern = #"(?i)\b(this|that|these|those|here|screen|page|window|tab|site|website|email|message|thread|document|doc|article|chart|graph|table|image|picture|photo|video|code|error|bug|him|her|his|hers|their|them|it's|selected|highlighted|above|below|pointing|looking|see|summari[sz]e|explain|translate|reply|respond|read|linkedin|who is|what is this|what's this)\b"#
        return q.range(of: pattern, options: .regularExpression) != nil
    }

    /// Stricter than `refersToScreen`: only phrasing that clearly points at something visible. Used to decide
    /// whether a local request must go to a cloud model that can see images.
    static func pointsAtScreen(_ q: String) -> Bool {
        let pattern = #"(?i)(\bon (my|the) screen\b|\bwhat am i looking at\b|\b(look|see) (at )?this\b|\bwhat('s| is) (this|that)\b|\bthis (page|email|e-mail|message|thread|doc|document|article|chart|graph|table|image|picture|photo|video|code|error|bug|site|website|tab|window|text|paragraph|sentence|person|guy|profile|product|item|slide|spreadsheet)\b|\b(summari[sz]e|explain|translate|read|proofread|rewrite) (this|that|it|the page|the email)\b|\breply to (this|him|her|them)\b|\bwho is (this|he|she)\b|\b(his|her|their) (linkedin|email|number|profile|website)\b|\bfind (his|her)\b)"#
        return q.range(of: pattern, options: .regularExpression) != nil
    }

    /// Developer self-test: never execute actions, only show them.
    var dryRun = false

    private func run(turnID: UUID, query: String, provider: VOProviderID, ctx: VOFrontContext, history: [VOAssistantTurn],
                     shot: Task<URL?, Never>?, spoken: Double, voice: Bool = false, checkIn: Bool = false) async {
        // "Ask Freebuff …" goes to Freebuff itself, with no model asked.
        let handoff = checkIn ? nil : freebuffHandoff(query, history: history)
        // A lookup opens a page or a search; with that action turned off in
        // Actions, the request goes to the AI instead.
        let foundLookup = handoff == nil && !checkIn ? VOBrainRouter.lookup(query) : nil
        let lookup = foundLookup.flatMap { found -> (say: String, action: VOAssistantAction,
                                                      person: (site: VOWebLookup.Site, name: String)?)? in
            let cap: VOAssistantCapability = found.action.type == "web_search" ? .webSearch : .openApps
            return settings.isEnabled(cap) ? found : nil
        }
        let direct = handoff != nil || lookup != nil
        // Whether this request points at the screen and a capture exists for it.
        let wantsScreen = !direct && (provider.isLocal ? Self.pointsAtScreen(query) : Self.refersToScreen(query)) && shot != nil
        // A capture that is not needed is thrown away without waiting for it.
        if let shot, !wantsScreen {
            Task.detached { if let url = await shot.value { try? FileManager.default.removeItem(at: url) } }
        }
        // What the task needs, read before any AI is asked: the waterfall
        // starts at local for everyday asks and at the cloud AI for ones that
        // need the screen, long writing or careful reasoning.
        let needs = direct ? VOTaskNeeds(escalationReason: nil, needsScreen: false)
            : VOBrainRouter.needs(query: query, hasImage: wantsScreen, selection: ctx.selectedText)
        var image: URL? = nil
        var shownLabel: String? = nil
        var localModelUsed: String? = nil
        defer {
            if let image { try? FileManager.default.removeItem(at: image) }
            else if wantsScreen, let shot {
                Task.detached { if let url = await shot.value { try? FileManager.default.removeItem(at: url) } }
            }
        }

        // The answer is spoken a sentence at a time as it is written.
        VOAssistantVoice.shared.beginStream()
        do {
            var parsed: Parsed
            if let handoff {
                update(turnID) { $0.provider = .ollama; $0.via = "Freebuff"; $0.say = "" }
                parsed = handoff
            } else if let found = lookup {
                // A lookup is a search, opened at once; no model is asked.
                update(turnID) { $0.provider = .ollama; $0.via = "Search"; $0.say = "" }
                parsed = await Self.resolve(found)
            } else {
                // The waterfall, top to bottom: try each AI planned for the
                // task; when one is unavailable or fails, the next answers.
                let stops = VOBrainRouter.waterfall(for: needs)
                let pm = VOProviderManager.shared
                var blocked: [VOProviderID: String] = [:]
                for stop in stops {
                    if let why = pm.unavailableReason(stop.provider, model: stop.model) { blocked[stop.provider] = why }
                }
                var attemptsStarted = 0
                let run: VOWaterfallRunner.Run<Parsed>
                do {
                    run = try await VOWaterfallRunner.run(stops, unavailable: { blocked[$0.provider] }, before: { stop, why in
                        // A failed attempt may have begun to speak; the next one starts clean.
                        if attemptsStarted > 0 { VOAssistantVoice.shared.beginStream() }
                        attemptsStarted += 1
                        let label = Self.label(stop.provider, model: stop.model, reason: why)
                        shownLabel = label
                        self.update(turnID) {
                            $0.provider = stop.provider
                            $0.say = ""
                            $0.usedScreen = false
                            $0.via = label
                        }
                    }, send: { stop in
                        if stop.provider.isLocal {
                            let p = try await askLocal(turnID: turnID, query: query, ctx: ctx, history: history, model: stop.model)
                            return p.escalate ? .askedForHelp : .answered(p)
                        }
                        if needs.needsScreen, image == nil, let shot { image = await shot.value }
                        let p = try await askCloud(turnID: turnID, provider: stop.provider, model: stop.model, query: query,
                                                   ctx: ctx, history: history, image: needs.needsScreen ? image : nil)
                        return .answered(p)
                    })
                } catch let stopped as VOWaterfallStopped {
                    throw VOError(Self.waterfallFailure(stopped.missed))
                }
                parsed = run.result
                if run.stop.provider.isLocal { localModelUsed = run.stop.model }
                if needs.needsScreen {
                    update(turnID) { $0.usedScreen = !run.stop.provider.isLocal && image != nil }
                }
            }
            // A lookup already looked; a model's answer gets the same care.
            if !direct { parsed.actions = await VOBrainRouter.refineOpens(parsed.actions, query: query) }
            // A check-in's time is the one the person said. One come due
            // never sets another, so it can't repeat on its own.
            parsed.actions = checkIn ? parsed.actions.filter { $0.type != "check_in" }
                : VOCheckIns.resolve(parsed.actions, query: query)

            let items: [VOAssistantActionItem] = parsed.actions.compactMap { a in
                guard VOActionKit.knownTypes.contains(a.type) else { return nil }
                let spec = VOActionKit.spec(a.type)
                if let cap = spec.capability, !settings.isEnabled(cap) { return nil }
                return VOAssistantActionItem(action: a, state: spec.confirm ? .needsConfirm : .running)
            }
            let offered = settings.isEnabled(.followups) && !direct ? Self.cleanFollowups(parsed.followups, query: query) : []
            update(turnID) {
                $0.say = parsed.say
                $0.detail = parsed.detail
                $0.actions = items
                $0.followups = offered
                $0.thinking = false
            }
            // What it understood the words to mean, as "mr beast" written
            // MrBeast, is how they are heard from now on.
            if voice, !dryRun {
                let meant = [parsed.say] + parsed.actions.flatMap { [$0["name"], $0["query"]] }.filter { !$0.isEmpty }
                VOVocabularyMemory.shared.learnSpellings(heard: query, answer: meant.joined(separator: ". "))
            }
            // Something to confirm brings the page back, as VoiceOS's notch
            // stayed open for it.
            if !expanded, items.contains(where: { $0.state == .needsConfirm }) { open(focus: false) }
            parsed.remember.forEach { settings.addMemory($0) }
            phase = .answered
            lastActivity = Date()
            // The local model thinks of follow-ups once the answer has been
            // said, so it never slows the answer or the voice.
            let suggest = localModelUsed != nil && !direct && offered.isEmpty && settings.isEnabled(.followups) && !parsed.say.isEmpty
            let followupModel = localModelUsed ?? settings.localModel
            let did = parsed.actions.map { a in [a.type, a["name"], a["site"], a["query"], a["title"]].filter { !$0.isEmpty }.joined(separator: " ") }
            let said = parsed.say
            VOAssistantVoice.shared.finishStream(said) { [weak self] in
                self?.scheduleAutoCollapse()
                if suggest { self?.suggestFollowups(turnID: turnID, query: query, say: said, did: did, model: followupModel) }
            }
            for item in items where item.state == .running {
                if dryRun { updateAction(turnID, item.id) { $0.state = .done("(dry run — not executed)") }; continue }
                await perform(turnID: turnID, actionID: item.id, secondary: false)
            }
            VOHistoryStore.shared.add(VOHistoryItem(mode: .agent, appName: ctx.appName, bundleID: ctx.bundleID, transcript: query,
                                                output: [parsed.say, parsed.detail ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n"),
                                                provider: handoff != nil ? "Freebuff" : lookup != nil ? "Search"
                                                    : (shownLabel ?? Self.label(provider, model: nil, reason: nil)), duration: min(spoken, 120),
                                                words: VOTextCleaner.wordCount(query), polished: true))
        } catch {
            VOAssistantVoice.shared.stop()
            update(turnID) {
                $0.thinking = false
                $0.error = error.localizedDescription
            }
            phase = .answered
            VOSounds.error()
            VOHistoryStore.shared.add(VOHistoryItem(mode: .agent, appName: ctx.appName, bundleID: ctx.bundleID, transcript: query,
                                                output: "", provider: shownLabel ?? Self.label(provider, model: nil, reason: nil),
                                                duration: min(spoken, 120), words: VOTextCleaner.wordCount(query), polished: false,
                                                error: error.localizedDescription))
        }
    }

    /// A person looked up on a site opens on their profile: the first one
    /// the search engine finds that carries every word of their name, with
    /// any others listed. Without one, the site's own search opens instead.
    private static func resolve(_ found: (say: String, action: VOAssistantAction,
                                          person: (site: VOWebLookup.Site, name: String)?)) async -> Parsed {
        guard let person = found.person else {
            return Parsed(say: found.say, detail: nil, actions: [found.action], remember: [])
        }
        let site = person.site
        let hits = await VOWebLookup.find(person.name, on: site)
        guard let best = hits.first else {
            let say = site.isVideo ? "Here's YouTube's results for \(person.name)."
                : "I couldn't pin down one profile, so here's \(site.name)'s search for \(person.name)."
            return Parsed(say: say, detail: nil, actions: [found.action], remember: [])
        }
        func link(_ hit: VOWebLookup.Hit) -> String {
            "[\(hit.title.replacingOccurrences(of: "]", with: ")"))](\(hit.url.absoluteString))"
        }
        var detail = link(best)
        let others = hits.dropFirst().prefix(3)
        if !others.isEmpty {
            detail += (site.isVideo ? "\n\nMore videos:\n" : "\n\nAlso named \(person.name):\n") + others.map { "- " + link($0) }.joined(separator: "\n")
                + (site.isVideo ? "\n- [All results on YouTube](\(found.action["url"]))" : "\n- [Everyone on \(site.name)](\(found.action["url"]))")
        }
        // The page's own name for it, as MrBeast for "mr beast", which the
        // vocabulary then learns to hear.
        let shown = site.shownName(best.title) ?? person.name
        let say = site.isVideo ? "Playing \(shown) on YouTube." : "Opening \(shown) on \(site.name)."
        return Parsed(say: say, detail: detail,
                      actions: [VOAssistantAction(type: "open_url", fields: ["url": best.url.absoluteString])], remember: [])
    }

    /// Small local model with a strict JSON schema, few-shot prompt and sanity checks.
    private func askLocal(turnID: UUID, query: String, ctx: VOFrontContext, history: [VOAssistantTurn], model: String) async throws -> Parsed {
        let calc = VOBrainRouter.calculatorHint(query)
        let raw = try await VOProviderManager.shared.complete(
            .ollama, system: VOLocalPrompts.agentSystem(),
            prompt: VOLocalPrompts.agentUser(query: query, ctx: ctx, history: history, calculator: calc),
            model: model, jsonSchema: VOLocalPrompts.agentSchema(), maxTokens: 220, timeout: 90
        ) { [weak self] partial in
            guard let self, let say = Self.partialSay(partial), !say.isEmpty else { return }
            self.update(turnID) { $0.say = say }
            VOAssistantVoice.shared.stream(say)
        }
        var parsed = Self.parse(raw)
        parsed.actions = VOBrainRouter.fixDates(parsed.actions.filter { VOBrainRouter.plausible($0.type, query: query) }, query: query)
        if let calc, let result = calc.split(separator: "=").last?.trimmingCharacters(in: .whitespaces),
           !parsed.escalate, !parsed.say.contains(result) {
            let expr = calc.split(separator: "=").first?.trimmingCharacters(in: .whitespaces) ?? ""
            parsed.say = [parsed.say, "\(expr) is \(result)."].filter { !$0.isEmpty }.joined(separator: " ")
        }
        return parsed
    }

    private func askCloud(turnID: UUID, provider: VOProviderID, model: String?, query: String, ctx: VOFrontContext,
                          history: [VOAssistantTurn], image: URL?) async throws -> Parsed {
        let raw = try await VOProviderManager.shared.complete(
            provider, system: systemPrompt(ctx: ctx, hasImage: image != nil),
            prompt: userPrompt(query: query, ctx: ctx, history: history),
            images: image.map { [$0] } ?? [], model: model
        ) { [weak self] partial in
            guard let self, let say = Self.partialSay(partial), !say.isEmpty else { return }
            self.update(turnID) { $0.say = say }
            VOAssistantVoice.shared.stream(say)
        }
        var parsed = Self.parse(raw)
        parsed.escalate = false
        return parsed
    }

    /// "Ask Freebuff how tides work": handed to Freebuff, copied to paste.
    /// "Ask Freebuff instead" hands over the question before it.
    private func freebuffHandoff(_ query: String, history: [VOAssistantTurn]) -> Parsed? {
        guard settings.isEnabled(.freebuff), let asked = VOFreebuff.question(in: query) else { return nil }
        let question = asked.isEmpty ? (history.last(where: { !$0.checkIn })?.query ?? "") : asked
        let say = question.isEmpty ? "Opening Freebuff." : "Over to Freebuff. Your question is copied, so just paste it in."
        return Parsed(say: say, detail: nil, actions: [VOAssistantAction(type: "ask_freebuff", fields: ["prompt": question])], remember: [])
    }

    /// Asks the local model for a few next asks, in the background; a new
    /// question cancels it.
    private func suggestFollowups(turnID: UUID, query: String, say: String, did: [String], model: String) {
        followupTask?.cancel()
        followupTask = Task { [weak self] in
            guard let raw = try? await VOProviderManager.shared.complete(
                .ollama, system: VOLocalPrompts.agentSystem(),
                prompt: VOLocalPrompts.followupsUser(query: query, say: say, did: did),
                model: model, jsonSchema: VOLocalPrompts.followupsSchema, maxTokens: 80, timeout: 40
            ), !Task.isCancelled, let self else { return }
            let list = Self.cleanFollowups(Self.jsonObjects(in: raw).last?["followups"], query: query)
            guard !list.isEmpty else { return }
            self.update(turnID) { $0.followups = list }
        }
    }

    /// At most three short asks, none the question itself or a repeat.
    nonisolated static func cleanFollowups(_ raw: Any?, query: String) -> [String] {
        let items: [String]
        if let strings = raw as? [String] { items = strings }
        else if let objects = raw as? [[String: Any]] { items = objects.compactMap { ($0["prompt"] ?? $0["label"]) as? String } }
        else { return [] }
        var out: [String] = []
        let asked = query.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        for item in items {
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = t.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
            guard !t.isEmpty, t.count <= 80, key != asked, !out.contains(where: { $0.lowercased() == t.lowercased() }) else { continue }
            out.append(t)
            if out.count == 3 { break }
        }
        return out
    }

    /// "Local · qwen2.5:1.5b" or "Claude haiku · long writing".
    static func label(_ p: VOProviderID, model: String?, reason: String?) -> String {
        let m = model ?? VOProviderManager.shared.model(for: p)
        let name = p.isLocal ? "Local" : p.displayName
        let base = m.isEmpty ? name : "\(name) · \(m)"
        return reason.map { "\(base) — \($0)" } ?? base
    }

    /// Why no AI in the waterfall answered, in plain words.
    static func waterfallFailure(_ missed: [VOWaterfallRunner.Miss]) -> String {
        if missed.count == 1, missed[0].kind == .askedForHelp {
            return "That needs a bigger model than the local one. \(VOBrainRouter.escalationBlockedReason)"
        }
        guard !missed.isEmpty else { return "No AI is set up to answer. Pick one in Settings → Assistant." }
        return "No AI could answer. " + missed.map(\.text).joined(separator: "; ") + "."
    }

    // MARK: - Actions

    func confirm(turnID: UUID, actionID: UUID, secondary: Bool = false) {
        updateAction(turnID, actionID) { $0.state = .running; $0.editing = false }
        Task { await perform(turnID: turnID, actionID: actionID, secondary: secondary) }
    }

    func cancelAction(turnID: UUID, actionID: UUID) {
        updateAction(turnID, actionID) { $0.state = .cancelled; $0.editing = false }
        scheduleAutoCollapse()
    }

    func toggleEdit(turnID: UUID, actionID: UUID) {
        updateAction(turnID, actionID) { $0.editing.toggle() }
        if let item = action(turnID, actionID), item.editing {
            VOIsland.focusInput()
        }
    }

    func setField(turnID: UUID, actionID: UUID, key: String, value: String) {
        updateAction(turnID, actionID) { $0.action[key] = value }
    }

    private func perform(turnID: UUID, actionID: UUID, secondary: Bool) async {
        guard let item = action(turnID, actionID) else { return }
        do {
            let outcome = try await VOActionKit.execute(item.action, secondary: secondary)
            updateAction(turnID, actionID) { $0.state = .done(outcome.message); $0.files = outcome.files }
        } catch {
            updateAction(turnID, actionID) { $0.state = .failed(error.localizedDescription) }
        }
        lastActivity = Date()
        scheduleAutoCollapse()
    }

    private func action(_ turnID: UUID, _ actionID: UUID) -> VOAssistantActionItem? {
        turns.first { $0.id == turnID }?.actions.first { $0.id == actionID }
    }

    private func update(_ id: UUID, _ change: (inout VOAssistantTurn) -> Void) {
        guard let i = turns.firstIndex(where: { $0.id == id }) else { return }
        change(&turns[i])
    }

    private func updateAction(_ turnID: UUID, _ actionID: UUID, _ change: (inout VOAssistantActionItem) -> Void) {
        update(turnID) { t in
            if let j = t.actions.firstIndex(where: { $0.id == actionID }) { change(&t.actions[j]) }
        }
    }

    // MARK: - Auto-collapse

    func scheduleAutoCollapse(after seconds: Double = 12) {
        cancelAutoCollapse()
        guard expanded, phase == .answered || phase == .idle else { return }
        let w = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.expanded, !self.hovering, !self.hasPendingWork, !VOAssistantVoice.shared.speaking,
                      self.phase == .answered || self.phase == .idle,
                      !VOIsland.isTyping else { return }
                // The pointer on the island holds it open, as hovering VoiceOS's notch did.
                if VOIsland.pointerInside { self.scheduleAutoCollapse(after: 3); return }
                self.close()
            }
        }
        collapseWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    private func cancelAutoCollapse() {
        collapseWork?.cancel()
        collapseWork = nil
    }

    // MARK: - Prompting

    private func systemPrompt(ctx: VOFrontContext, hasImage: Bool) -> String {
        let now = Date().formatted(.dateTime.weekday(.wide).month(.wide).day().year().hour().minute())
        var actions: [String] = []
        func add(_ cap: VOAssistantCapability?, _ line: String) {
            if let cap, !settings.isEnabled(cap) { return }
            actions.append("  " + line)
        }
        add(.messages, #"{"type":"send_message","to":"contact name, phone or email","body":"message text"}  — send an iMessage"#)
        add(.email, #"{"type":"send_email","to":"contact name or email","subject":"…","body":"full email body"}  — send an email via Apple Mail"#)
        add(.calendar, #"{"type":"create_event","title":"…","start":"2026-10-26T15:00:00","duration_minutes":"30","location":"optional"}  — add a calendar event"#)
        add(.reminders, #"{"type":"create_reminder","title":"…","due":"2026-10-26T17:00:00"}  — set a reminder (due optional)"#)
        add(.notes, #"{"type":"create_note","title":"…","body":"…"}  — save a note in Apple Notes"#)
        add(.webSearch, #"{"type":"web_search","query":"…"}  — open a web search in the browser"#)
        add(.openApps, #"{"type":"open_page","name":"MrBeast","site":"YouTube","kind":"video (optional)"}  — open someone's or something's own page: a channel, profile, subreddit or official site. Notchwise finds the exact page. site may be empty for an official website; kind "video" opens the top video instead"#)
        add(.openApps, #"{"type":"open_url","url":"https://…"}  — open a website whose exact address you know"#)
        add(.openApps, #"{"type":"open_app","name":"App Name"}  — open a Mac app"#)
        add(.findFiles, #"{"type":"find_files","query":"filename or keywords"}  — find files with Spotlight"#)
        add(.shortcuts, #"{"type":"run_shortcut","name":"Shortcut name","input":"optional"}  — run one of the user's Shortcuts"#)
        add(.claudeCode, #"{"type":"code_task","prompt":"coding task","folder":"~/path (optional)"}  — hand a coding task to Claude Code in Terminal"#)
        add(nil, #"{"type":"type_text","text":"…"}  — type text into the app the user is in (use when they ask you to write, draft or reply right here)"#)
        if ctx.selectedText != nil && settings.isEnabled(.editSelection) {
            add(nil, #"{"type":"replace_selection","text":"…"}  — replace the user's selected text (rewrite, translate, fix)"#)
        }
        add(nil, #"{"type":"copy_text","text":"…"}  — copy text to the clipboard"#)
        add(.checkIns, #"{"type":"check_in","minutes":"20","prompt":"what to do or ask then"}  — come back to the user later on your own (use "at" with an ISO time instead of "minutes" for a clock time). Use when they say check in, check back, follow up or come back to me; for "remind me", use create_reminder"#)
        add(.freebuff, #"{"type":"ask_freebuff","prompt":"the question"}  — hand the question to the Freebuff app, only when the user asks for Freebuff"#)

        let memory = !settings.memoryEnabled || settings.memories.isEmpty ? "" : "\nWhat you know about the user:\n" + settings.memories.map { "- \($0)" }.joined(separator: "\n")
        let screen = hasImage ? """

        A screenshot of the user's screen is attached. A red circle marks where their cursor is pointing — \
        "this", "that", "here", "him", "her" usually mean whatever is under or right next to it.
        """ : ""
        let learned = VOVocabularyMemory.shared.ranked(limit: 40, sources: ["typed", "assistant"])
        let vocabulary = learned.isEmpty ? "" : "\nNames the user often says, spelled the way they write them (speech recognition may mishear them): "
            + learned.joined(separator: ", ") + "."
        let promptTip = settings.isEnabled(.createPrompt)
            ? "\nIf the user asks you to write a prompt for another AI tool, produce a clear, well-structured prompt (use type_text to put it where they are)." : ""

        return """
        You are VoiceOS, a voice assistant that lives in the notch at the top of the user's Mac. The user talks to you while working in other apps, and your reply is read aloud.
        It is now \(now) (time zone \(TimeZone.current.identifier)). The user's name is \(settings.displayName).\(memory)

        You have no tools and must not write tool or function-call syntax (no <function_calls>, no XML). \
        VoiceOS performs the actions you list in the JSON itself.
        Respond with ONLY one JSON object — no code fences, no text before or after it:
        {"say": string, "detail": string (optional), "actions": array (optional), "remember": array of strings (optional), "followups": array of strings (optional)}

        - "say": what you say out loud. One or two short, natural, conversational sentences. No markdown, lists or URLs. \
        When you take an action, say what you did or prepared ("Drafted a reply to Maya — take a look.").
        - "detail": optional markdown shown under the spoken line for answers that need more than two sentences (steps, lists, summaries, code). Omit for simple replies.
        - "actions": things to do on the Mac. Use only these:
        \(actions.joined(separator: "\n"))
          Use ISO 8601 local times for dates and times. Use people's names exactly as the user said them — VoiceOS looks them up in Contacts. \
        Write message and email bodies in the user's voice, ready to send. Anything that sends or changes something is shown to the user for confirmation first, so propose it confidently.
        - "remember": optional short durable facts the user just revealed about themselves or their preferences (e.g. "Manager is Tommy"). Usually omit.
        - "followups": optional, up to 3 short next requests the user might say to you next, in their words ("Play MrBeast's latest video"). \
        Each one something you can do, naming things in full (never "it", "him" or "that"), not a task for the user and not a repeat of what was asked. Omit when nothing natural follows.\(screen)\(promptTip)
        Do exactly what was asked, the way a person at the keyboard would. "Open X", "go to X" or "pull up X on YouTube" means X's own page: use open_page, \
        never a search-results link and never web_search. "Play" or "watch" something means the video itself (open_page with kind "video"). \
        Use web_search only when the user asks to search or wants information you don't have. Don't ask a follow-up question when a sensible default exists.\(vocabulary)
        If you can't do something with these actions, say so briefly and help as best you can.
        """
    }

    private func userPrompt(query: String, ctx: VOFrontContext, history: [VOAssistantTurn]) -> String {
        var s = "<context>\nApp in front: \(ctx.appName)"
        if let w = ctx.windowTitle, !w.isEmpty { s += "\nWindow: \(w)" }
        if let sel = ctx.selectedText { s += "\nSelected text:\n\"\"\"\n\(sel.prefix(6000))\n\"\"\"" }
        s += "\n</context>\n"
        let past = history.filter { !$0.thinking }
        if !past.isEmpty {
            s += "<conversation>\n"
            for t in past {
                s += "User: \(t.query)\n"
                let reply = [t.say, t.detail ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
                s += "Notchwise: \(t.error == nil ? reply : "(failed)")\n"
            }
            s += "</conversation>\n"
        }
        s += "User request: \(query)\n\nReply with the single JSON object only."
        return s
    }

    struct Parsed {
        var say: String
        var detail: String?
        var actions: [VOAssistantAction]
        var remember: [String]
        var escalate = false
        var followups: [Any] = []
    }

    /// Every balanced top-level {...} in the text (string-aware), in order.
    nonisolated static func jsonObjects(in text: String) -> [[String: Any]] {
        var out: [[String: Any]] = []
        var depth = 0, inString = false, escaped = false
        var start: String.Index?
        for i in text.indices {
            let c = text[i]
            if inString {
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inString = false }
                continue
            }
            switch c {
            case "\"": inString = depth > 0
            case "{":
                if depth == 0 { start = i }
                depth += 1
            case "}":
                guard depth > 0 else { continue }
                depth -= 1
                if depth == 0, let s = start, let data = String(text[s...i]).data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    out.append(obj)
                }
            default: break
            }
        }
        return out
    }

    static func parse(_ raw: String) -> Parsed {
        let t = VODictationController.stripWrapping(raw)
        let objects = jsonObjects(in: t)
        if let obj = objects.last(where: { $0["say"] != nil }) ?? objects.last(where: { $0["actions"] != nil }) {
            let detail = (obj["detail"] as? String).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            let actions = (obj["actions"] as? [[String: Any]] ?? []).compactMap(VOAssistantAction.init(json:))
            var say = (obj["say"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let escalate = obj["escalate"] as? Bool ?? false
            if say.isEmpty && detail == nil && !escalate { say = actions.isEmpty ? "Done." : "Here's what I've got." }
            return Parsed(say: say, detail: detail, actions: actions, remember: obj["remember"] as? [String] ?? [], escalate: escalate,
                          followups: obj["followups"] as? [Any] ?? [])
        }
        // Truncated or malformed JSON: salvage the spoken line rather than showing raw JSON.
        if t.hasPrefix("{") {
            let escalate = t.range(of: #""escalate"\s*:\s*true"#, options: .regularExpression) != nil
            let say = partialSay(t) ?? ""
            return Parsed(say: escalate ? "" : (say.isEmpty ? "Sorry, I couldn't put that together." : say),
                          detail: nil, actions: [], remember: [], escalate: escalate)
        }
        return Parsed(say: t, detail: nil, actions: [], remember: [])
    }

    /// Pulls the growing "say" string out of half-finished JSON so it can stream into the notch.
    static func partialSay(_ s: String) -> String? {
        guard let r = s.range(of: #""say"\s*:\s*""#, options: .regularExpression) else { return nil }
        var out = ""
        var escape = false
        for ch in s[r.upperBound...] {
            if escape {
                out.append(ch == "n" ? "\n" : ch)
                escape = false
            } else if ch == "\\" {
                escape = true
            } else if ch == "\"" {
                break
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
