import Foundation
import Testing
import BrouwsterCore

@Suite struct SettingsSyncTests {
    let chrome = "com.google.Chrome"
    let macA: ProfilesByBrowser = ["com.google.Chrome": [
        BrowserProfile(directory: "Default", name: "Home", email: "me@home.example"),
        BrowserProfile(directory: "Profile 1", name: "Work", email: "me@work.example"),
    ]]
    /// Same profiles, opposite directories.
    let macB: ProfilesByBrowser = ["com.google.Chrome": [
        BrowserProfile(directory: "Default", name: "Office", email: "Me@work.example"),
        BrowserProfile(directory: "Profile 1", name: "Home", email: "me@home.example"),
    ]]

    func config(_ directory: String?) -> RoutingConfig {
        RoutingConfig(
            rules: [DomainRule(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, domain: "a.com",
                               target: BrowserTarget(bundleIdentifier: chrome, profileDirectory: directory))],
            defaultTarget: BrowserTarget(bundleIdentifier: chrome, profileDirectory: directory))
    }

    @Test func profileFollowsAccountToItsDirectoryOnOtherMac() {
        #expect(config("Profile 1").shared(using: macA).localized(using: macB) == config("Default"))
    }

    @Test func missingProfileIsNotReplacedByUnrelatedOneAndSurvivesRoundTrip() {
        let other: ProfilesByBrowser = [chrome: [BrowserProfile(directory: "Profile 1", name: "Kids", email: nil)]]
        let onOther = config("Profile 1").shared(using: macA).localized(using: other)
        #expect(onOther.rules[0].target.profileDirectory == nil)
        #expect(onOther.shared(using: other).localized(using: macA) == config("Profile 1"))
    }

    @Test func targetWithoutProfileIsUnchanged() {
        #expect(config(nil).shared(using: macA).localized(using: macB) == config(nil))
    }

    @Test func matchesByNameOnlyWithoutConflictingAccounts() {
        let work = ProfileIdentity(directory: "Profile 1", name: "Work", email: "me@work.example")
        #expect(work.match(in: [BrowserProfile(directory: "X", name: "Work", email: nil)])?.directory == "X")
        #expect(work.match(in: [BrowserProfile(directory: "X", name: "Work", email: "you@else.example")]) == nil)
    }

    @Test func ambiguousMatchIsRefused() {
        let work = ProfileIdentity(directory: "Profile 1", name: "Work")
        #expect(work.match(in: ["X", "Y"].map { BrowserProfile(directory: $0, name: "Work", email: nil) }) == nil)
    }

    @Test func mergeKeepsSharedRuleForSameDomainAndAddsLocalOnes() {
        let safari = BrowserTarget(bundleIdentifier: "com.apple.Safari")
        let local = RoutingConfig(rules: [DomainRule(domain: "a.com", target: safari), DomainRule(domain: "b.com", target: safari)])
        let merged = config(nil).merging(local)
        #expect(merged.rules.map(\.domain) == ["a.com", "b.com"])
        #expect(merged.rules[0].target.bundleIdentifier == chrome)
    }

    /// Sync is turned on first on a Mac with few rules, then on the Mac that has the real settings.
    @Test func turningSyncOnSecondKeepsAllRulesOfThatMac() {
        func rule(_ domain: String, _ directory: String) -> DomainRule {
            DomainRule(domain: domain, target: BrowserTarget(bundleIdentifier: chrome, profileDirectory: directory))
        }
        let first = RoutingConfig(rules: [rule("new.com", "Default")]) // work on macB
        let second = RoutingConfig(rules: [rule("x.com", "Default"), rule("y.com", "Profile 1")], defaultTarget: rule("", "Default").target)
        let inICloud = first.shared(using: macB)
        #expect(SyncAction(shared: Date(), lastSynced: nil, localChange: nil) == .merge)

        let merged = inICloud.localized(using: macA).merging(second)
        #expect(merged.rules.map(\.domain) == ["new.com", "x.com", "y.com"])
        #expect(merged.rules.map(\.target.profileDirectory) == ["Profile 1", "Default", "Profile 1"])
        #expect(merged.defaultTarget == second.defaultTarget)

        // The first Mac then pulls everything, with its own directories.
        let pulled = merged.shared(using: macA).localized(using: macB)
        #expect(pulled.rules.map(\.target.profileDirectory) == ["Default", "Profile 1", "Default"])
    }

    @Test func newestChangeWins() {
        let (t1, t2, t3) = (Date(timeIntervalSince1970: 1), Date(timeIntervalSince1970: 2), Date(timeIntervalSince1970: 3))
        #expect(SyncAction(shared: nil, lastSynced: nil, localChange: nil) == .push)
        #expect(SyncAction(shared: t1, lastSynced: nil, localChange: t2) == .merge)
        #expect(SyncAction(shared: t1, lastSynced: t1, localChange: nil) == .none)
        #expect(SyncAction(shared: t1, lastSynced: t1, localChange: t2) == .push)
        #expect(SyncAction(shared: t2, lastSynced: t1, localChange: nil) == .pull)
        #expect(SyncAction(shared: t2, lastSynced: t1, localChange: t3) == .push)
        #expect(SyncAction(shared: t3, lastSynced: t1, localChange: t2) == .pull)
    }

    @Test func storeRoundTripsAndTellsMissingFromUnreadable() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("SettingsSyncTests-\(UUID().uuidString)/settings.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = SharedSettingsStore(fileURL: file)
        #expect(try store.load() == nil)
        let settings = SharedSettings(modified: Date(), config: config("Profile 1").shared(using: macA))
        try store.save(settings)
        #expect(try store.load() == settings)
        try Data("broken".utf8).write(to: file)
        #expect(throws: (any Error).self) { try store.load() }
    }
}
