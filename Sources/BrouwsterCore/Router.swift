import Foundation

/// Picks the browser target for a URL from the routing rules.
public struct Router: Sendable {
    public var config: RoutingConfig

    public init(config: RoutingConfig) {
        self.config = config
    }

    /// The target of the most specific matching rule, else the default target.
    public func target(for url: URL) -> BrowserTarget? {
        config.rules
            .map { (pattern: DomainMatch.Pattern($0.domain), target: $0.target) }
            .filter { $0.pattern.matches(url) }
            .max { $0.pattern.specificity < $1.pattern.specificity }?
            .target
            ?? config.defaultTarget
    }
}
