import Foundation

/// Identifies a profile across Macs. Directory names such as "Profile 1" are assigned per Mac,
/// so profiles are matched by account email and name instead.
public struct ProfileIdentity: Codable, Hashable, Sendable {
    /// Directory on the Mac that chose the profile; only informative elsewhere.
    public var directory: String
    public var name: String?
    public var email: String?

    public init(directory: String, name: String? = nil, email: String? = nil) {
        self.directory = directory
        self.name = name
        self.email = email
    }

    /// The same profile on this Mac, or nil when there is none or the match is ambiguous.
    public func match(in profiles: [BrowserProfile]) -> BrowserProfile? {
        if let email {
            let sameEmail = profiles.filter { $0.email?.lowercased() == email.lowercased() }
            if !sameEmail.isEmpty {
                return Self.only(sameEmail) ?? Self.only(sameEmail.filter { $0.name == name })
            }
        }
        // Two different accounts are different profiles even when their names are equal.
        return Self.only(profiles.filter { $0.name == name && ($0.email == nil || email == nil) })
    }

    private static func only(_ profiles: [BrowserProfile]) -> BrowserProfile? {
        profiles.count == 1 ? profiles[0] : nil
    }
}

/// Profiles on this Mac by browser bundle identifier.
public typealias ProfilesByBrowser = [String: [BrowserProfile]]

extension BrowserTarget {
    /// Replaces this Mac's profile directory with an identity other Macs can match.
    func shared(using profiles: ProfilesByBrowser) -> BrowserTarget {
        guard let profileDirectory else { return self }
        let profile = profiles[bundleIdentifier]?.first { $0.directory == profileDirectory }
        var target = BrowserTarget(bundleIdentifier: bundleIdentifier)
        target.unmatchedProfile = ProfileIdentity(directory: profileDirectory, name: profile?.name, email: profile?.email)
        return target
    }

    /// Resolves the identity to a profile directory on this Mac, keeping the identity if nothing matches.
    func localized(using profiles: ProfilesByBrowser) -> BrowserTarget {
        guard let match = unmatchedProfile?.match(in: profiles[bundleIdentifier] ?? []) else { return self }
        return BrowserTarget(bundleIdentifier: bundleIdentifier, profileDirectory: match.directory)
    }
}

extension RoutingConfig {
    /// The form stored in iCloud, free of this Mac's profile directories.
    public func shared(using profiles: ProfilesByBrowser) -> RoutingConfig { mapTargets { $0.shared(using: profiles) } }

    /// The form used on this Mac.
    public func localized(using profiles: ProfilesByBrowser) -> RoutingConfig { mapTargets { $0.localized(using: profiles) } }

    /// This config plus the rules of `other` for domains it has no rule for.
    public func merging(_ other: RoutingConfig) -> RoutingConfig {
        func key(_ rule: DomainRule) -> String { rule.domain.trimmingCharacters(in: .whitespaces).lowercased() }
        let domains = Set(rules.map(key))
        return RoutingConfig(
            rules: rules + other.rules.filter { !domains.contains(key($0)) },
            defaultTarget: defaultTarget ?? other.defaultTarget
        )
    }

    /// Browsers whose profile list is needed to convert this config between Macs.
    public var browsersWithProfiles: Set<String> {
        Set((rules.map(\.target) + [defaultTarget].compactMap { $0 })
            .filter { $0.profileDirectory != nil || $0.unmatchedProfile != nil }
            .map(\.bundleIdentifier))
    }

    private func mapTargets(_ transform: (BrowserTarget) -> BrowserTarget) -> RoutingConfig {
        var config = self
        config.defaultTarget = defaultTarget.map(transform)
        config.rules = rules.map { DomainRule(id: $0.id, domain: $0.domain, target: transform($0.target)) }
        return config
    }
}
