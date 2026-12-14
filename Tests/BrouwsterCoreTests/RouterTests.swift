import Foundation
import Testing
import BrouwsterCore

@Suite struct RouterTests {
    let chromeWork = BrowserTarget(bundleIdentifier: "com.google.Chrome", profileDirectory: "Profile 1")
    let edge = BrowserTarget(bundleIdentifier: "com.microsoft.edgemac", profileDirectory: nil)
    let safari = BrowserTarget(bundleIdentifier: "com.apple.Safari", profileDirectory: nil)

    func route(_ url: String, rules: [DomainRule], default fallback: BrowserTarget? = nil) -> BrowserTarget? {
        Router(config: RoutingConfig(rules: rules, defaultTarget: fallback)).target(for: URL(string: url)!)
    }

    @Test(arguments: [
        "https://linkedin.com/feed",
        "https://www.linkedin.com/in/someone",
        "https://fi.linkedin.com/jobs",
        "https://WWW.LinkedIn.com/",
    ])
    func domainRuleMatchesDomainAndSubdomains(url: String) {
        #expect(route(url, rules: [DomainRule(domain: "linkedin.com", target: chromeWork)]) == chromeWork)
    }

    @Test(arguments: ["https://notlinkedin.com/", "https://linkedin.com.evil.io/"])
    func domainRuleIgnoresLookalikeHosts(url: String) {
        #expect(route(url, rules: [DomainRule(domain: "linkedin.com", target: chromeWork)], default: safari) == safari)
    }

    @Test func mostSpecificRuleWinsRegardlessOfOrder() {
        let rules = [
            DomainRule(domain: "google.com", target: edge),
            DomainRule(domain: "mail.google.com", target: chromeWork),
        ]
        #expect(route("https://mail.google.com/u/0", rules: rules) == chromeWork)
        #expect(route("https://inbox.mail.google.com/", rules: rules) == chromeWork)
        #expect(route("https://docs.google.com/", rules: rules) == edge)
        #expect(route("https://mail.google.com/", rules: rules.reversed()) == chromeWork)
    }

    @Test(arguments: [
        "https://github.com/VaisalaCorp",
        "https://github.com/vaisalacorp/",
        "https://www.github.com/VaisalaCorp/repo/issues/1",
        "https://github.com/VaisalaCorp?tab=repositories",
    ])
    func pathRuleMatchesPathAndBelow(url: String) {
        #expect(route(url, rules: [DomainRule(domain: "github.com/VaisalaCorp", target: chromeWork)], default: safari) == chromeWork)
    }

    @Test(arguments: [
        "https://github.com/skyeclaw/skyebot/issues",
        "https://github.com/VaisalaCorpX",
        "https://github.com/",
        "https://gist.github.com/someone/VaisalaCorp",
    ])
    func pathRuleIgnoresOtherPaths(url: String) {
        #expect(route(url, rules: [DomainRule(domain: "github.com/VaisalaCorp", target: chromeWork)], default: safari) == safari)
    }

    @Test func pathRuleBeatsHostRule() {
        let rules = [
            DomainRule(domain: "github.com/VaisalaCorp", target: chromeWork),
            DomainRule(domain: "github.com", target: edge),
        ]
        #expect(route("https://github.com/VaisalaCorp/x", rules: rules) == chromeWork)
        #expect(route("https://github.com/skyeclaw/skyebot", rules: rules) == edge)
    }

    @Test func sameHostPathRulesPickTheMatchingPathRegardlessOfOrder() {
        let rules = [
            DomainRule(domain: "github.com/VaisalaCorp", target: chromeWork),
            DomainRule(domain: "github.com/skyeclaw", target: edge),
        ]
        for ordered in [rules, rules.reversed()] {
            #expect(route("https://github.com/skyeclaw/skyebot", rules: ordered, default: safari) == edge)
            #expect(route("https://github.com/VaisalaCorp/repo", rules: ordered, default: safari) == chromeWork)
            #expect(route("https://github.com/someoneelse", rules: ordered, default: safari) == safari)
        }
    }

    @Test(arguments: ["*.linkedin.com", " LinkedIn.com ", "https://www.linkedin.com/", "linkedin.com/"])
    func toleratesHowUsersTypeDomains(domain: String) {
        #expect(route("https://linkedin.com/", rules: [DomainRule(domain: domain, target: chromeWork)]) == chromeWork)
    }

    @Test func fallsBackToDefaultOrNothing() {
        let rules = [DomainRule(domain: "linkedin.com", target: chromeWork)]
        #expect(route("https://example.com/", rules: rules, default: safari) == safari)
        #expect(route("https://example.com/", rules: rules) == nil)
    }
}
