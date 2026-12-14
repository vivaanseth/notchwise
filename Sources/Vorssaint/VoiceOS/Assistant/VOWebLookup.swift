// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Finds the page a lookup means, a person's profile, so the assistant opens
/// the profile itself rather than a list to pick from. It reads a search
/// engine's plain results page; only the words of the request leave the Mac,
/// as they would typed into the search engine. Bing, because DuckDuckGo's
/// plain page turns automated requests away.
enum VOWebLookup {
    struct Hit: Equatable {
        let url: URL
        let title: String
    }

    /// A site whose profiles a lookup can land on.
    struct Site {
        let name: String
        /// How it is said, as a regular expression.
        let spoken: String
        /// The site's own search for a name: where a lookup lands without a profile.
        let search: (String) -> URL
        let isProfile: (URL) -> Bool
        /// Its pages are videos rather than profiles.
        var isVideo = false

        /// What a result's title calls the page: the name before the site's
        /// own words, as MrBeast in "MrBeast - YouTube"; a video keeps its title.
        func shownName(_ title: String) -> String? {
            var name = title.replacingOccurrences(of: #"(?i)\s*[-|–—•]\s*(you\s*tube|tiktok|twitch|reddit|linkedin|instagram|github|x)\s*$"#,
                                                  with: "", options: .regularExpression)
            // A profile's name ends where the site's words begin; a video's
            // title where its channel's does.
            let cutAt = isVideo ? #"\s+[|•]\s*"# : #"\s+[-|–—•(]\s*"#
            if let cut = name.range(of: cutAt, options: .regularExpression) { name = String(name[..<cut.lowerBound]) }
            name = name.trimmingCharacters(in: .whitespaces)
            return name.isEmpty || name.count > (isVideo ? 60 : 70) ? nil : name
        }
    }

    static let sites: [Site] = [
        Site(name: "LinkedIn", spoken: #"linked\s*in"#,
             search: { url("https://www.linkedin.com/search/results/people/", "keywords", $0) },
             isProfile: { on($0, "linkedin.com") && $0.pathComponents.count >= 3 && $0.pathComponents[1] == "in" }),
        Site(name: "GitHub", spoken: #"git\s*hub"#,
             search: { url("https://github.com/search", "q", $0, ["type": "users"]) },
             isProfile: { on($0, "github.com") && $0.pathComponents.count == 2 }),
        Site(name: "Instagram", spoken: #"insta(?:gram)?"#,
             search: { url("https://www.instagram.com/explore/search/keyword/", "q", $0) },
             isProfile: { on($0, "instagram.com") && $0.pathComponents.count == 2
                 && !["explore", "p", "reel", "reels", "stories"].contains($0.pathComponents[1]) }),
        Site(name: "X", spoken: #"twitter|x\.com|on\s+x"#,
             search: { url("https://x.com/search", "q", $0, ["f": "user"]) },
             isProfile: { (on($0, "x.com") || on($0, "twitter.com")) && $0.pathComponents.count == 2
                 && !["search", "home", "explore", "i", "hashtag"].contains($0.pathComponents[1]) }),
        // A channel: its handle, or its older channel, custom and user addresses.
        Site(name: "YouTube", spoken: #"you\s*tube"#,
             search: { url("https://www.youtube.com/results", "search_query", $0) },
             isProfile: { on($0, "youtube.com") && $0.pathComponents.count >= 2
                 && ($0.pathComponents[1].hasPrefix("@") || ["channel", "c", "user"].contains($0.pathComponents[1])) }),
        Site(name: "TikTok", spoken: #"tik\s*tok"#,
             search: { url("https://www.tiktok.com/search/user", "q", $0) },
             isProfile: { on($0, "tiktok.com") && $0.pathComponents.count == 2 && $0.pathComponents[1].hasPrefix("@") }),
        Site(name: "Twitch", spoken: #"twitch"#,
             search: { url("https://www.twitch.tv/search", "term", $0) },
             isProfile: { on($0, "twitch.tv") && $0.pathComponents.count == 2
                 && !["directory", "search", "videos", "downloads", "settings"].contains($0.pathComponents[1]) }),
        Site(name: "Reddit", spoken: #"reddit|subreddit"#,
             search: { url("https://www.reddit.com/search/", "q", $0, ["type": "sr"]) },
             isProfile: { on($0, "reddit.com") && $0.pathComponents.count == 3 && ["r", "user", "u"].contains($0.pathComponents[1]) }),
    ]

    /// A video on YouTube, for "play" or "watch".
    static let youTubeVideo = Site(name: "YouTube", spoken: #"you\s*tube"#,
                                   search: { url("https://www.youtube.com/results", "search_query", $0) },
                                   isProfile: { (on($0, "youtube.com") && $0.path == "/watch") || on($0, "youtu.be") },
                                   isVideo: true)

    /// The page for `name` on the site named `siteName`, as a search engine
    /// finds it: a profile or channel there, a video when `video`, or with no
    /// site known the first result, which for a company or a brand is its
    /// own site. Without one, the site's own search.
    static func page(named name: String, site siteName: String, video: Bool = false) async -> URL? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let site = video ? youTubeVideo : sites.first {
            $0.name.caseInsensitiveCompare(siteName) == .orderedSame
                || siteName.range(of: #"(?i)^\s*(?:"# + $0.spoken + #")\s*$"#, options: .regularExpression) != nil
        }
        if let site {
            return await find(name, on: site).first?.url ?? site.search(name)
        }
        return await search([name, siteName].filter { !$0.isEmpty }.joined(separator: " ")).first?.url
    }

    /// The pages of `name` on `site`: the search engine asked plainly, then,
    /// when that names none, asked within the site alone ("ninja Twitch"
    /// finds kitchen blenders; "ninja site:twitch.tv" finds the streamer).
    static func find(_ name: String, on site: Site) async -> [Hit] {
        let plain = profiles(await search("\(name) \(site.name)"), on: site, named: name)
        guard plain.isEmpty else { return plain }
        // Bing reads only the name in some searches ("ninja Twitch" finds
        // kitchen blenders); DuckDuckGo reads the site too.
        let words = site.name == "Reddit" ? "subreddit" : site.name
        return profiles(await searchDuckDuckGo("\(name) \(words)"), on: site, named: name)
    }

    /// DuckDuckGo's results for `query`, from its page without scripts.
    static func searchDuckDuckGo(_ query: String, timeout: TimeInterval = 5) async -> [Hit] {
        var request = URLRequest(url: url("https://html.duckduckgo.com/html/", "q", query), timeoutInterval: timeout)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8) else { return [] }
        return parseDuckDuckGo(html)
    }

    /// Each result's heading link: the address itself, or behind DuckDuckGo's
    /// redirect in its `uddg` parameter.
    static func parseDuckDuckGo(_ html: String) -> [Hit] {
        guard let regex = try? NSRegularExpression(pattern: #"class="result__a"[^>]*?href="([^"]+)"[^>]*>(.*?)</a>"#,
                                                   options: [.dotMatchesLineSeparators]) else { return [] }
        let range = NSRange(html.startIndex..., in: html)
        return regex.matches(in: html, range: range).compactMap { match in
            guard let hrefRange = Range(match.range(at: 1), in: html),
                  let titleRange = Range(match.range(at: 2), in: html) else { return nil }
            var href = unescape(String(html[hrefRange]))
            if href.hasPrefix("//") { href = "https:" + href }
            if let link = URLComponents(string: href), link.host?.hasSuffix("duckduckgo.com") == true {
                guard let target = link.queryItems?.first(where: { $0.name == "uddg" })?.value else { return nil }
                href = target
            }
            let title = unescape(String(html[titleRange]).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let target = URL(string: href), target.scheme?.hasPrefix("http") == true, !title.isEmpty else { return nil }
            return Hit(url: target, title: title)
        }
    }

    /// The site a request names, if any.
    static func site(in text: String) -> Site? {
        sites.first { text.range(of: #"(?i)\b(?:"# + $0.spoken + #")\b"#, options: .regularExpression) != nil }
    }

    /// Profiles on `site` among `hits` whose title or address carries every
    /// word of `name`, in the search engine's order, each once.
    static func profiles(_ hits: [Hit], on site: Site, named name: String) -> [Hit] {
        // A video is asked for in more words than its title holds, as "by"
        // in "blinding lights by the weeknd".
        let filler: Set<String> = site.isVideo ? ["by", "the", "an", "of", "on", "from", "official", "video", "videos", "music",
                                                    "song", "and", "ft", "feat", "full", "new", "latest"] : []
        let words = fold(name).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            .filter { $0.count >= 2 && !filler.contains($0) }
        guard !words.isEmpty else { return [] }
        var seen = Set<String>()
        return hits.filter { hit in
            guard site.isProfile(hit.url) else { return false }
            let haystack = fold(hit.title + " " + hit.url.path)
            guard words.allSatisfy(haystack.contains) else { return false }
            // in.linkedin.com and www.linkedin.com show the same profile.
            return seen.insert(hit.url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))).inserted
        }
    }

    /// The search engine's results for `query`, or none when it cannot be
    /// reached in `timeout` seconds.
    static func search(_ query: String, timeout: TimeInterval = 5) async -> [Hit] {
        var request = URLRequest(url: url("https://www.bing.com/search", "q", query, ["setlang": "en"]), timeoutInterval: timeout)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8) else { return [] }
        return parseBing(html)
    }

    /// Each result's heading link. Bing puts the address behind a click
    /// redirect whose `u` parameter is "a1" and the address in URL-safe base64.
    static func parseBing(_ html: String) -> [Hit] {
        guard let regex = try? NSRegularExpression(pattern: #"<h2[^>]*>\s*<a[^>]*?href="([^"]+)"[^>]*>(.*?)</a>"#,
                                                   options: [.dotMatchesLineSeparators]) else { return [] }
        let range = NSRange(html.startIndex..., in: html)
        return regex.matches(in: html, range: range).compactMap { match in
            guard let hrefRange = Range(match.range(at: 1), in: html),
                  let titleRange = Range(match.range(at: 2), in: html) else { return nil }
            let href = unescape(String(html[hrefRange]))
            let title = unescape(String(html[titleRange]).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let target = destination(of: href), !title.isEmpty else { return nil }
            return Hit(url: target, title: title)
        }
    }

    private static func destination(of href: String) -> URL? {
        guard let link = URLComponents(string: href) else { return nil }
        if link.host?.hasSuffix("bing.com") == true {
            guard let encoded = link.queryItems?.first(where: { $0.name == "u" })?.value, encoded.hasPrefix("a1") else { return nil }
            var base64 = String(encoded.dropFirst(2)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
            guard let data = Data(base64Encoded: base64), let address = String(data: data, encoding: .utf8) else { return nil }
            return URL(string: address)
        }
        return link.scheme?.hasPrefix("http") == true ? link.url : nil
    }

    /// Named entities a results page uses, and numbered ones such as "&#183;".
    private static func unescape(_ text: String) -> String {
        var out = text
        for (entity, character) in [("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            out = out.replacingOccurrences(of: entity, with: character)
        }
        if let numbered = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);") {
            for match in numbered.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let whole = Range(match.range, in: out), let digits = Range(match.range(at: 2), in: out),
                      let hex = Range(match.range(at: 1), in: out),
                      let code = UInt32(out[digits], radix: out[hex].isEmpty ? 10 : 16),
                      let scalar = Unicode.Scalar(code) else { continue }
                out.replaceSubrange(whole, with: String(Character(scalar)))
            }
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func on(_ url: URL, _ domain: String) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == domain || host.hasSuffix("." + domain)
    }

    private static func url(_ base: String, _ key: String, _ value: String, _ extra: [String: String] = [:]) -> URL {
        var components = URLComponents(string: base)!
        components.queryItems = [URLQueryItem(name: key, value: value)]
            + extra.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url!
    }
}
