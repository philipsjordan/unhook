import Foundation

/// The contents of `rules.json`. Plain data, so other clients (a Raycast extension) can read the same file.
public struct Rules: Decodable, Sendable {
    public struct Global: Decodable, Sendable {
        public var params: [String]
        public var prefixes: [String]
    }

    public struct PathRewrite: Decodable, Sendable {
        /// Regular expression on the percent-encoded path; the first match is replaced by `replacement` ($1 = group 1)
        /// and everything else in the path is dropped.
        public var pattern: String
        public var replacement: String
    }

    /// Parameters that are tracking only on these sites (elsewhere `s`, `t` or `ref` can mean something real).
    public struct Site: Decodable, Sendable {
        public var id: String
        public var domains: [String]?
        public var hostPattern: String?
        public var params: [String]?
        public var prefixes: [String]?
        /// Can be switched off in settings (by `id`).
        public var optional: Bool?
        public var pathRewrite: PathRewrite?
    }

    /// A link wrapper whose query holds the real destination.
    public struct Redirect: Decodable, Sendable {
        public var id: String
        public var domains: [String]?
        public var hostPattern: String?
        /// Exact percent-encoded paths; nil/empty = any path.
        public var paths: [String]?
        public var pathPrefixes: [String]?
        /// Query parameters to look in, first match wins.
        public var params: [String]
        /// Stripped from the value before decoding (Bing's "a1").
        public var valuePrefix: String?
        /// "percent" (default) or "base64url".
        public var encoding: String?
    }

    public var version: Int
    public var stripTextFragments: Bool?
    public var global: Global
    public var sites: [Site]
    public var redirects: [Redirect]

    public init(json: Data) throws {
        self = try JSONDecoder().decode(Rules.self, from: json)
    }

    /// The `rules.json` bundled with UnhookCore.
    public static func bundled() throws -> Rules {
        guard let url = Bundle.module.url(forResource: "rules", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Rules(json: Data(contentsOf: url))
    }
}
