import Foundation

enum DomainMatch {
    /// A user-typed rule such as "github.com/VaisalaCorp", split into a bare host and an optional path prefix.
    struct Pattern: Equatable {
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
