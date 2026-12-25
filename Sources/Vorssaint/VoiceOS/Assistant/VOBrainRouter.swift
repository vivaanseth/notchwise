// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (Agent/Router.swift) into Vorssaint + VoiceOS.

import Foundation

/// Decides what a request needs from its brain and builds the waterfall of AIs
/// that may answer it: the local model first for everyday asks, a cloud AI first
/// for screen questions, long or careful writing and big selections, and the
/// local model always as the last resort.
@MainActor
enum VOBrainRouter {
    /// Why this request needs the bigger model, or nil if local can handle it.
    static func reasonToEscalate(query: String, hasImage: Bool, selection: String?) -> String? {
        if hasImage { return "needs to see your screen" }
        if let sel = selection, sel.count > 2500 { return "long selected text" }
        let q = query.lowercased()
        let writing = #"\b(write|draft|compose|prepare|create)\b.*\b(proposal|essay|report|article|blog|post|plan|strategy|letter|cover letter|outline|speech|story|documentation|spec|summary)\b"#
        let lengthCue = #"\b(detailed|in detail|thorough|comprehensive|long|full|step[- ]by[- ]step|\d+[- ]page|pages|paragraphs)\b"#
        let analysis = #"\b(analy[sz]e|compare|contrast|pros and cons|evaluate|critique|review this|debug|refactor|explain why)\b"#
        if q.range(of: writing, options: .regularExpression) != nil { return "long writing" }
        if q.range(of: lengthCue, options: .regularExpression) != nil && q.split(separator: " ").count > 6 { return "a detailed answer" }
        if q.range(of: analysis, options: .regularExpression) != nil { return "careful reasoning" }
        return nil
    }

    /// What a request needs from its brain, read before any AI is asked.
    static func needs(query: String, hasImage: Bool, selection: String?) -> VOTaskNeeds {
        VOTaskNeeds(escalationReason: reasonToEscalate(query: query, hasImage: hasImage, selection: selection),
                    needsScreen: hasImage)
    }

    /// The waterfall for a task: every AI that may answer it, best first.
    /// The task picks where it starts; the next stop takes over when one is
    /// unavailable or fails, with the local model as the last resort.
    static func waterfall(for needs: VOTaskNeeds) -> [VOWaterfallStop] {
        let s = VOSettings.shared
        let pm = VOProviderManager.shared
        let localModel = availableLocalModel(preferred: s.localModel)
        var models: [VOProviderID: String] = [:]
        var today: [VOProviderID: Int] = [:]
        for p in VOProviderID.allCases where !p.isLocal {
            models[p] = pm.model(for: p)
            today[p] = pm.todayRequests(p)
        }
        // The Haiku or Sonnet choice names Claude Code's models; with API
        // keys, Claude answers with the model chosen for its keys.
        let viaClaudeCode = s.escalationProvider == .claude && s.mode(for: .claude) == .subscription
        let escalationModel = viaClaudeCode ? s.escalationModel : pm.model(for: s.escalationProvider)
        let prefs = VOWaterfallPreferences(
            primary: s.agentProvider,
            primaryModel: s.agentProvider.isLocal ? localModel : pm.model(for: s.agentProvider),
            localModel: localModel,
            models: models,
            escalationEnabled: s.escalationEnabled,
            escalationProvider: s.escalationProvider,
            escalationModel: escalationModel,
            todayRequests: today,
            dailyLimit: s.escalationDailyLimit,
            disabledProviders: Set(VOProviderID.allCases.filter { !s.isProviderEnabled($0) })
        )
        return VOWaterfall.plan(needs: needs, prefs: prefs)
    }

    /// The local model that answers: the chosen one when it is here, else
    /// one that is installed (best first), so a missing download does not
    /// leave the local step of the waterfall with nothing to try.
    static func availableLocalModel(preferred: String) -> String {
        let lm = VOLocalModels.shared
        guard !lm.installed.isEmpty, !lm.has(preferred) else { return preferred }
        for pick in VOLocalModelCatalog.recommended.map(\.name) where lm.has(pick) { return pick }
        return lm.installed.first?.name ?? preferred
    }

    /// The cloud AI to fall back to, or nil if escalation is off, over the limit, or unavailable.
    static func escalationTarget() -> (provider: VOProviderID, model: String)? {
        let s = VOSettings.shared
        guard s.escalationEnabled, !s.escalationProvider.isLocal,
              s.isProviderEnabled(s.escalationProvider) else { return nil }
        let pm = VOProviderManager.shared
        guard pm.todayRequests(s.escalationProvider) < s.escalationDailyLimit else { return nil }
        if case .notInstalled = pm.status[s.escalationProvider] ?? .unknown { return nil }
        // The Haiku or Sonnet choice names Claude Code's models; with API
        // keys, Claude answers with the model chosen for its keys.
        let viaClaudeCode = s.escalationProvider == .claude && s.mode(for: .claude) == .subscription
        let model = viaClaudeCode ? s.escalationModel : pm.model(for: s.escalationProvider)
        return (s.escalationProvider, model)
    }

    static var escalationBlockedReason: String {
        let s = VOSettings.shared
        if !s.escalationEnabled { return "Using \(s.escalationProvider.displayName) for harder requests is turned off (Assistant → Assistant brain)." }
        if !s.isProviderEnabled(s.escalationProvider) { return "\(s.escalationProvider.displayName) is turned off (Settings → Apps)." }
        if VOProviderManager.shared.todayRequests(s.escalationProvider) >= s.escalationDailyLimit {
            return "Today's \(s.escalationProvider.displayName) limit (\(s.escalationDailyLimit)) is used up."
        }
        return "\(s.escalationProvider.displayName) isn't available."
    }

    /// Small models invent extra actions; keep only ones the user plausibly asked for.
    static func plausible(_ type: String, query: String) -> Bool {
        let q = query.lowercased()
        func has(_ pattern: String) -> Bool { q.range(of: pattern, options: .regularExpression) != nil }
        switch type {
        case "send_message": return has(#"\b(text|message|imessage|tell|let .* know|send)\b"#)
        case "send_email": return has(#"\b(e-?mail|mail)\b"#)
        case "create_event": return has(#"\b(calendar|meeting|schedule|event|book|lunch|dinner|breakfast|appointment|call with)\b"#)
        case "create_reminder": return has(#"\b(remind|reminder|don't let me forget|dont let me forget)\b"#)
        case "create_note": return has(#"\b(note|jot|write down)\b"#)
        case "web_search": return has(#"\b(search|look up|google|find out|look for)\b"#)
        case "open_app", "open_url", "open_page": return has(#"\b(open|launch|start|go to|show me|pull up|take me to|bring up|visit|play|watch|navigate)\b"#)
        case "find_files": return has(#"\b(find|where is|locate|look for)\b.*\b(file|pdf|doc|document|deck|folder|photo|screenshot|spreadsheet)s?\b"#)
        case "type_text": return has(#"\b(type|write|draft|reply|respond|insert|paste|put)\b"#)
        case "check_in": return has(#"\b(check (in|back|on)|follow(-| )?up|come back|get back to me|ask me|nudge me|ping me)\b"#)
        case "ask_freebuff": return has(#"\bfree\s?buff"#)
        default: return true
        }
    }

    /// Asked to open, play or go to something, a model still often answers
    /// with a page of search results for it ("open MrBeast on YouTube" as
    /// YouTube's search for MrBeast). Unless the person asked to search,
    /// such a link, or a web search, becomes the page itself.
    nonisolated static func refineOpens(_ actions: [VOAssistantAction], query: String) async -> [VOAssistantAction] {
        let q = query.lowercased()
        let opening = q.range(of: #"\b(open|go to|take me to|show me|pull up|bring up|visit|navigate to|play|watch|put on)\b"#,
                              options: .regularExpression) != nil
        let searching = q.range(of: #"\b(search|look up|google|results)\b"#, options: .regularExpression) != nil
        guard opening, !searching else { return actions }
        let video = q.range(of: #"\b(play|watch|put on|video)\b"#, options: .regularExpression) != nil
        // A web search becomes a page only for a plain "open" or "go to".
        let going = q.range(of: #"\b(open|go to|take me to|visit|navigate to)\b"#, options: .regularExpression) != nil
        var refined: [VOAssistantAction] = []
        for action in actions {
            if action.type == "web_search", going, !action["query"].isEmpty {
                refined.append(VOAssistantAction(type: "open_page", fields: ["name": action["query"], "site": "", "kind": video ? "video" : ""]))
                continue
            }
            guard action.type == "open_url", let found = searchedFor(action["url"]) else { refined.append(action); continue }
            let isYouTube = found.site == "YouTube"
            refined.append(VOAssistantAction(type: "open_page",
                                             fields: ["name": found.name, "site": found.site, "kind": isYouTube && video ? "video" : ""]))
        }
        return refined
    }

    /// The site and the words of a search-results address, as YouTube's
    /// `results?search_query=` or Google's `search?q=`; nil for any other page.
    nonisolated static func searchedFor(_ address: String) -> (site: String, name: String)? {
        guard let components = URLComponents(string: address.contains("://") ? address : "https://" + address),
              let host = components.host?.lowercased() else { return nil }
        func value(_ names: String...) -> String? {
            components.queryItems?.first { names.contains($0.name) }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        let path = components.path.lowercased()
        if host.hasSuffix("youtube.com"), path.hasPrefix("/results"), let v = value("search_query", "q") { return ("YouTube", v) }
        if host.hasSuffix("tiktok.com"), path.hasPrefix("/search"), let v = value("q") { return ("TikTok", v) }
        if host.hasSuffix("twitch.tv"), path.hasPrefix("/search"), let v = value("term") { return ("Twitch", v) }
        if host.hasSuffix("reddit.com"), path.hasPrefix("/search"), let v = value("q") { return ("Reddit", v) }
        if host.hasSuffix("instagram.com"), path.contains("search"), let v = value("q", "query") { return ("Instagram", v) }
        if host.hasSuffix("linkedin.com"), path.contains("search"), let v = value("keywords") { return ("LinkedIn", v) }
        if (host.hasSuffix("x.com") || host.hasSuffix("twitter.com")), path.hasPrefix("/search"), let v = value("q") { return ("X", v) }
        if host.contains("google."), path.hasPrefix("/search"), let v = value("q") { return ("", v) }
        if host.hasSuffix("bing.com"), path.hasPrefix("/search"), let v = value("q") { return ("", v) }
        if host.hasSuffix("duckduckgo.com"), let v = value("q") { return ("", v) }
        return nil
    }

    /// Small models fumble dates and stuff them into titles. Apple's date detector reads "tomorrow at 5pm"
    /// deterministically, so its answer wins for reminders and events, and the title is tidied.
    static func fixDates(_ actions: [VOAssistantAction], query: String) -> [VOAssistantAction] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return actions }
        let range = NSRange(query.startIndex..., in: query)
        let found = detector.firstMatch(in: query, options: [], range: range)?.date
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd'T'HH:mm:00"
        return actions.map { a in
            guard a.type == "create_reminder" || a.type == "create_event" else { return a }
            var a = a
            let key = a.type == "create_reminder" ? "due" : "start"
            if let found {
                let current = VODateParse.parse(a[key])
                if current == nil || abs(current!.timeIntervalSince(found)) > 60 { a[key] = iso.string(from: found) }
            }
            var title = a["title"].replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            let tr = NSRange(title.startIndex..., in: title)
            if let m = detector.firstMatch(in: title, options: [], range: tr), let r = Range(m.range, in: title) {
                title.removeSubrange(r)
            }
            title = title.replacingOccurrences(of: #"\s+(at|on|by|for)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            if !title.isEmpty { a["title"] = title }
            return a
        }
    }

    /// Finding a person, a profile or a page is a search the assistant opens,
    /// never something the local model may claim it did: such a request goes
    /// straight to the search, with nothing for the model to make up. A
    /// person on a site comes with `person`, so the assistant can look for
    /// the profile itself before settling for the site's own search.
    nonisolated static func lookup(_ query: String)
        -> (say: String, action: VOAssistantAction, person: (site: VOWebLookup.Site, name: String)?)? {
        let lead = #"(?i)^\s*(?:hey\s+\w+[,\s]+)?(?:please\s+)?(?:(?:can|could|would)\s+you\s+)?"#
        func captured(_ pattern: String) -> String? {
            guard let regex = try? NSRegularExpression(pattern: lead + pattern),
                  let result = regex.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)),
                  let range = Range(result.range(at: 1), in: query) else { return nil }
            return String(query[range]).trimmingCharacters(in: .whitespaces)
        }
        // "Play" or "watch" something on YouTube opens the video itself.
        if let what = captured(#"(?:play|watch|put\s+on)\s+(?:me\s+)?(.+?)\s+(?:on|from)\s+you\s*tube[\s?.!]*$"#),
           !what.isEmpty {
            let search = VOWebLookup.youTubeVideo.search(what)
            return ("Playing \(what) on YouTube.", VOAssistantAction(type: "open_url", fields: ["url": search.absoluteString]),
                    (VOWebLookup.youTubeVideo, what))
        }
        // "Open" or "go to" someone on a site opens their page there, never
        // the site's search for them.
        if let subject = captured(#"(?:open(?:\s+up)?|go\s+to|take\s+me\s+to|show\s+me|bring\s+up|navigate\s+to|visit)\s+(.+?)[\s?.!]*$"#),
           let site = VOWebLookup.site(in: subject) {
            let named = subject.replacingOccurrences(of: #"(?i)\b("# + site.spoken + #"|channel|profile|page|account|handle|on|the|a)\b"#,
                                                   with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)['’]s\b"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            let who2 = named.replacingOccurrences(of: #"(?i)^(for|of)\s+"#, with: "", options: .regularExpression)
            if site.name == "YouTube", subject.range(of: #"(?i)\bvideos?\b"#, options: .regularExpression) != nil {
                let what = who2.replacingOccurrences(of: #"(?i)\bvideos?\b"#, with: " ", options: .regularExpression)
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                if !what.isEmpty {
                    return ("Opening \(what) on YouTube.",
                            VOAssistantAction(type: "open_url", fields: ["url": VOWebLookup.youTubeVideo.search(what).absoluteString]),
                            (VOWebLookup.youTubeVideo, what))
                }
            }
            // The person's own pages, as "my subscriptions", are the site's to
            // show, and a question is the model's to answer.
            let who = who2
            // "Open YouTube and play lofi" is two requests, the model's to read.
            if who.range(of: #"(?i)\b(and|then)\b"#, options: .regularExpression) != nil { return nil }
            if !who.isEmpty,
               who.range(of: #"(?i)^(my|our|your|what|whats|what's|how|why|when|where|who|which|trending|popular|latest|new)\b"#,
                         options: .regularExpression) == nil {
                return ("Opening \(who) on \(site.name).",
                        VOAssistantAction(type: "open_url", fields: ["url": site.search(who).absoluteString]), (site, who))
            }
            return nil
        }
        guard var subject = captured(#"(?:find|look\s*up|search(?:\s+for)?|google|pull\s+up)\s+(?:me\s+)?(.+?)[\s?.!]*$"#)
        else { return nil }
        let searching = query.range(of: #"(?i)\bsearch\b"#, options: .regularExpression) != nil
        // "His LinkedIn" or "this person" points at the screen, which a
        // search for the pronoun would not find.
        if subject.range(of: #"(?i)\b(his|her|hers|their|this|that|these|those|him|them|it)\b"#,
                         options: .regularExpression) != nil { return nil }
        // Files and the Mac's own things belong to their own actions.
        if subject.range(of: #"(?i)\b(file|files|folder|document|pdf|download|downloads|screenshot|my\s+(?:mac|calendar|notes|reminders|messages))\b"#,
                         options: .regularExpression) != nil { return nil }
        func strip(_ words: String) -> String {
            subject.replacingOccurrences(of: #"(?i)\b("# + words + #")\b"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)['’]s\b"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        func encoded(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
        }
        // Searching YouTube shows its results; finding someone there opens their channel.
        if let site = VOWebLookup.site(in: subject), !(searching && site.name == "YouTube") {
            let who = strip(site.spoken + #"|profile|page|account|handle|on|the|a"#)
            guard !who.isEmpty else { return nil }
            // Names are said as names, however they were typed.
            let name = who.capitalized
            return ("Searching \(site.name) for \(name).",
                    VOAssistantAction(type: "open_url", fields: ["url": site.search(who).absoluteString]),
                    (site, name))
        }
        if subject.range(of: #"(?i)\byou\s*tube\b"#, options: .regularExpression) != nil {
            let what = strip(#"you\s*tube|video|videos|on|the|a"#)
            guard !what.isEmpty else { return nil }
            return ("Searching YouTube for \(what).",
                    VOAssistantAction(type: "open_url",
                                      fields: ["url": "https://www.youtube.com/results?search_query=\(encoded(what))"]), nil)
        }
        subject = strip("online|on the web|on google")
        guard !subject.isEmpty else { return nil }
        return ("Searching the web for \(subject).", VOAssistantAction(type: "web_search", fields: ["query": subject]), nil)
    }

    /// Does arithmetic the small model would get wrong: "15% of 240", "12 times 7", "3.5 + 2".
    static func calculatorHint(_ query: String) -> String? {
        let q = query.lowercased().replacingOccurrences(of: ",", with: "")
        if let m = q.firstMatch(of: #/(\d+(?:\.\d+)?)\s*(?:%|percent)\s+of\s+(\d+(?:\.\d+)?)/#),
           let p = Double(m.1), let n = Double(m.2) {
            return "\(fmt(p))% of \(fmt(n)) = \(fmt(p * n / 100))"
        }
        let words = q.replacingOccurrences(of: "multiplied by", with: "*").replacingOccurrences(of: "times", with: "*")
            .replacingOccurrences(of: "divided by", with: "/").replacingOccurrences(of: "plus", with: "+")
            .replacingOccurrences(of: "minus", with: "-").replacingOccurrences(of: " x ", with: " * ")
        if let m = words.firstMatch(of: #/(\d+(?:\.\d+)?)\s*([+\-*\/])\s*(\d+(?:\.\d+)?)/#),
           let a = Double(m.1), let b = Double(m.3) {
            let r: Double
            switch m.2 {
            case "+": r = a + b
            case "-": r = a - b
            case "*": r = a * b
            default: guard b != 0 else { return nil }; r = a / b
            }
            return "\(fmt(a)) \(m.2) \(fmt(b)) = \(fmt(r))"
        }
        return nil
    }

    private static func fmt(_ d: Double) -> String {
        d.rounded() == d ? String(Int(d)) : String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), d).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }
}
