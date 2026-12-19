import Foundation

enum DomainMatch {
    /// A user-typed rule: either a host with an optional path prefix such as "github.com/VaisalaCorp",
    /// or a regular expression between slashes such as "/yareeh@gmail.com/" that may match anywhere in the URL.
    enum Pattern {
        case hostPath(HostPath)
        case anywhere(Anywhere)

        init(_ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count > 2, trimmed.hasPrefix("/"), trimmed.hasSuffix("/") {
                self = .anywhere(Anywhere(String(trimmed.dropFirst().dropLast())))
            } else {
                self = .hostPath(HostPath(trimmed))
            }
        }

        /// Anywhere rules beat host rules; within each kind, longer rules are more specific.
        var specificity: Int {
            switch self {
            case let .hostPath(pattern): pattern.specificity
            case let .anywhere(pattern): 1_000_000 + pattern.source.count
            }
        }

        func matches(_ url: URL) -> Bool {
            switch self {
            case let .hostPath(pattern): pattern.matches(url)
            case let .anywhere(pattern): pattern.matches(url)
            }
        }
    }

    /// Matches a case-insensitive regular expression anywhere in the URL, with or without percent-decoding.
    /// Text that is not a valid regular expression is matched literally.
    struct Anywhere {
        var source: String
        private let regex: NSRegularExpression

        init(_ source: String) {
            self.source = source
            let pattern = (try? NSRegularExpression(pattern: source)) == nil
                ? NSRegularExpression.escapedPattern(for: source) : source
            regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        }

        func matches(_ url: URL) -> Bool {
            let raw = url.absoluteString
            return [raw, raw.removingPercentEncoding ?? raw].contains { text in
                regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
            }
        }
    }

    /// A host with an optional path prefix, such as "github.com/VaisalaCorp". Any query or fragment is ignored.
    struct HostPath: Equatable {
        var host: String
        /// Lowercased path segments the URL path must start with; empty matches any path.
        var pathSegments: [String]

        init(_ value: String) {
            var value = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let schemeEnd = value.range(of: "://") { value = String(value[schemeEnd.upperBound...]) }
            if let queryStart = value.firstIndex(where: { "?#".contains($0) }) { value = String(value[..<queryStart]) }
            var path = ""
            if let pathStart = value.firstIndex(of: "/") {
                path = String(value[pathStart...])
                value = String(value[..<pathStart])
            }
            host = DomainMatch.normalize(value)
            pathSegments = DomainMatch.segments(path)
        }

        /// Longer hosts and deeper paths are more specific.
        var specificity: Int { host.count + pathSegments.joined(separator: "/").count }

        func matches(_ url: URL) -> Bool {
            guard DomainMatch.host(url.host ?? "", isWithin: host) else { return false }
            let urlSegments = DomainMatch.segments(url.path.lowercased())
            return urlSegments.starts(with: pathSegments)
        }
    }

    /// True when `host` is `domain` itself or any subdomain of it.
    static func host(_ host: String, isWithin domain: String) -> Bool {
        let host = normalize(host)
        let domain = normalize(domain)
        guard !domain.isEmpty else { return false }
        return host == domain || host.hasSuffix("." + domain)
    }

    /// Reduces user input like "*.Example.com", "https://www.example.com/x" or "example.com/" to a bare host.
    static func normalize(_ value: String) -> String {
        var value = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let schemeEnd = value.range(of: "://") { value = String(value[schemeEnd.upperBound...]) }
        if let pathStart = value.firstIndex(where: { "/?#".contains($0) }) { value = String(value[..<pathStart]) }
        if value.hasPrefix("*.") { value.removeFirst(2) }
        if value.hasPrefix("www.") { value.removeFirst(4) }
        while value.hasSuffix(".") { value.removeLast() }
        return value
    }

    private static func segments(_ path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }
}
