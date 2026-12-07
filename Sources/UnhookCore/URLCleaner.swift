import Foundation

/// What cleaning did to a link.
public struct CleanResult: Equatable, Sendable {
    /// The clean link.
    public var url: String
    /// Trackers removed: one per parameter, redirect wrapper, rewritten path or text fragment.
    public var removed: Int

    /// "youtube.com" for display (no "www.").
    public var displayHost: String? {
        guard let h = URLComponents(string: url)?.host?.lowercased() else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}

/// Strips tracking from a link with the rules from `rules.json`: utm_* and friends everywhere, si/feature/… only on
/// the sites that use them, redirect wrappers (SafeLinks, google.com/url…) unwrapped to their destination, Amazon
/// shortened to /dp/ASIN. Every other parameter keeps its order and its original encoding. No network, ever.
public struct URLCleaner: @unchecked Sendable { // immutable after init; NSRegularExpression is thread-safe for matching
    /// The cleaner with the bundled rules.
    public static let bundled: URLCleaner = {
        do { return try URLCleaner(rules: .bundled()) } catch { fatalError("rules.json is missing or invalid: \(error)") }
    }()

    public let rules: Rules
    private let globalParams: Set<String>
    private let globalPrefixes: [String]
    private let sites: [CompiledSite]
    private let redirects: [CompiledRedirect]

    public init(rules: Rules) throws {
        self.rules = rules
        globalParams = Set(rules.global.params.map { $0.lowercased() })
        globalPrefixes = rules.global.prefixes.map { $0.lowercased() }
        sites = try rules.sites.map(CompiledSite.init)
        redirects = try rules.redirects.map(CompiledRedirect.init)
    }

    /// Ids of the sites that settings can switch off (`"optional": true`).
    public var optionalSiteIDs: [String] { rules.sites.filter { $0.optional == true }.map(\.id) }

    // MARK: Clipboard

    /// The whole (trimmed) text if it's one http(s) link that has something to clean; nil to leave it alone.
    /// `disabled`: ids of optional sites to skip (e.g. "figma").
    public func cleanClipboardText(_ text: String, disabled: Set<String> = []) -> CleanResult? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isHTTP(s), s.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let out = clean(s, disabled: disabled), out.url != s, out.removed > 0 else { return nil }
        return out
    }

    // MARK: Cleaning

    /// The cleaned link (possibly unchanged, with `removed == 0`), or nil when it isn't an http(s) URL.
    public func clean(_ link: String, disabled: Set<String> = []) -> CleanResult? {
        let (target, unwrapped) = unwrap(link)
        guard var c = URLComponents(string: target), let scheme = c.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = c.host?.lowercased(), !host.isEmpty else { return nil }
        var removed = unwrapped
        let active = sites.filter { $0.host.matches(host) && !($0.optional && disabled.contains($0.id)) }
        let siteParams = active.reduce(into: Set<String>()) { $0.formUnion($1.params) }
        let sitePrefixes = active.flatMap(\.prefixes)

        if let q = c.percentEncodedQuery {
            let kept = q.split(separator: "&", omittingEmptySubsequences: false).filter { pair in
                let rawName = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
                let name = (rawName.removingPercentEncoding ?? rawName).lowercased()
                let drop = globalParams.contains(name) || globalPrefixes.contains(where: name.hasPrefix)
                    || siteParams.contains(name) || sitePrefixes.contains(where: name.hasPrefix)
                if drop { removed += 1 }
                return !drop
            }
            c.percentEncodedQuery = kept.isEmpty ? nil : kept.joined(separator: "&")
        }
        for site in active {
            guard let (re, template) = site.pathRewrite else { continue }
            let path = c.percentEncodedPath
            let ns = path as NSString
            guard let m = re.firstMatch(in: path, range: NSRange(location: 0, length: ns.length)) else { continue }
            let newPath = re.replacementString(for: m, in: path, offset: 0, template: template)
            if newPath != path { c.percentEncodedPath = newPath; removed += 1 }
        }
        // text fragments (#:~:text=…), also after a normal anchor (#section:~:text=…)
        if rules.stripTextFragments ?? true, let f = c.percentEncodedFragment, let r = f.range(of: ":~:") {
            let rest = String(f[..<r.lowerBound])
            c.percentEncodedFragment = rest.isEmpty ? nil : rest
            removed += 1
        }
        guard let out = c.string else { return nil }
        return CleanResult(url: out, removed: removed)
    }

    /// Follows known redirect wrappers to the real destination (a few levels deep). Returns the link and how many
    /// wrappers were removed.
    public func unwrap(_ link: String) -> (String, Int) {
        var url = link
        var levels = 0
        for _ in 0..<3 {
            guard let c = URLComponents(string: url), let host = c.host?.lowercased(),
                  let rule = redirects.first(where: { $0.matches(host: host, path: c.percentEncodedPath) }) else { break }
            let items = c.percentEncodedQueryItems ?? []
            let lowered = Dictionary(items.map { ($0.name.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
            guard let raw = rule.params.lazy.compactMap({ lowered[$0] ?? nil }).first,
                  let target = rule.decode(raw), Self.isHTTP(target) else { break }
            url = target
            levels += 1
        }
        return (url, levels)
    }

    static func isHTTP(_ s: String) -> Bool {
        let l = s.lowercased()
        return l.hasPrefix("http://") || l.hasPrefix("https://")
    }

    // MARK: Rich clipboard content

    /// Is this HTML just the link itself (what Chromium puts next to the text when you copy a URL)? Only links and
    /// neutral wrappers, visible text equal to the URL, every href equal to the URL. Anything else is real rich text.
    public static func htmlIsJustLink(_ html: String, url: String) -> Bool {
        let neutral: Set<String> = ["a", "meta", "html", "head", "body", "span", "div", "p", "br"]
        var hrefs: [String] = []
        let ns = html as NSString
        let all = NSRange(location: 0, length: ns.length)
        for m in tagRE.matches(in: html, range: all) {
            let name = ns.substring(with: m.range(at: 1)).lowercased()
            guard neutral.contains(name) else { return false }
            let attrs = ns.substring(with: m.range(at: 2))
            if name == "a", let r = attrs.range(of: #"href\s*=\s*["']([^"']*)["']"#, options: .regularExpression) {
                let attr = attrs[r]
                let value = attr.split(separator: attr.contains("\"") ? "\"" : "'", maxSplits: 2).dropFirst().first.map(String.init) ?? ""
                hrefs.append(decodeEntities(value))
            }
        }
        let visible = decodeEntities(anyTagRE.stringByReplacingMatches(in: html, range: all, withTemplate: ""))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        return visible == u && hrefs.allSatisfy { $0 == u }
    }

    private static let tagRE = try! NSRegularExpression(pattern: #"<\s*/?\s*([a-zA-Z0-9]+)([^>]*)>"#)
    private static let anyTagRE = try! NSRegularExpression(pattern: #"<[^>]*>"#)

    static func decodeEntities(_ s: String) -> String {
        var out = s
        for (e, c) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"),
                       ("&apos;", "'"), ("&nbsp;", " "), ("&#x2F;", "/"), ("&#47;", "/"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: e, with: c)
        }
        return out
    }
}

// MARK: - Compiled rules

struct HostMatcher {
    let domains: [String]
    let pattern: NSRegularExpression?

    init(domains: [String]?, pattern: String?) throws {
        self.domains = (domains ?? []).map { $0.lowercased() }
        self.pattern = try pattern.map { try NSRegularExpression(pattern: $0) }
    }

    func matches(_ host: String) -> Bool {
        if domains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return true }
        guard let pattern else { return false }
        return pattern.firstMatch(in: host, range: NSRange(location: 0, length: (host as NSString).length)) != nil
    }
}

struct CompiledSite {
    let id: String
    let host: HostMatcher
    let params: Set<String>
    let prefixes: [String]
    let optional: Bool
    let pathRewrite: (NSRegularExpression, String)?

    init(_ s: Rules.Site) throws {
        id = s.id
        host = try HostMatcher(domains: s.domains, pattern: s.hostPattern)
        params = Set((s.params ?? []).map { $0.lowercased() })
        prefixes = (s.prefixes ?? []).map { $0.lowercased() }
        optional = s.optional ?? false
        pathRewrite = try s.pathRewrite.map { (try NSRegularExpression(pattern: $0.pattern), $0.replacement) }
    }
}

struct CompiledRedirect {
    let host: HostMatcher
    let paths: Set<String>
    let pathPrefixes: [String]
    let params: [String]
    let valuePrefix: String?
    let base64: Bool

    init(_ r: Rules.Redirect) throws {
        host = try HostMatcher(domains: r.domains, pattern: r.hostPattern)
        paths = Set(r.paths ?? [])
        pathPrefixes = r.pathPrefixes ?? []
        params = r.params.map { $0.lowercased() }
        valuePrefix = r.valuePrefix
        base64 = r.encoding == "base64url"
    }

    func matches(host h: String, path: String) -> Bool {
        guard host.matches(h) else { return false }
        if paths.isEmpty && pathPrefixes.isEmpty { return true }
        return paths.contains(path) || pathPrefixes.contains(where: path.hasPrefix)
    }

    /// The destination in a (percent-encoded) query value.
    func decode(_ raw: String) -> String? {
        guard var v = raw.removingPercentEncoding else { return nil }
        if let p = valuePrefix {
            guard v.hasPrefix(p) else { return nil }
            v.removeFirst(p.count)
        }
        guard base64 else { return v }
        var b = v.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        return Data(base64Encoded: b).flatMap { String(data: $0, encoding: .utf8) }
    }
}
