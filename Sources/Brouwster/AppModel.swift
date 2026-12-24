import AppKit
import BrouwsterCore
import Observation

@MainActor @Observable
final class AppModel {
    private(set) var browsers: [InstalledBrowser] = []
    private(set) var isDefaultBrowser = false
    var config: RoutingConfig {
        didSet {
            try? store.save(config)
            if !applyingSyncedConfig { localConfigChanged() }
        }
    }

    // iCloud sync, see SettingsSync.swift.
    var syncEnabled: Bool
    var syncStatus: String?
    @ObservationIgnored let syncState = SyncState()
    @ObservationIgnored var pendingSync: Task<Void, Never>?
    @ObservationIgnored private var applyingSyncedConfig = false

    private let store: ConfigStore
    private let cleaner = URLCleaner()
    private let fallback = LinkOpener.fallback

    static let routerBundleIdentifier = "yareeh.brouwster.router"
    /// The embedded router; missing when run outside the app bundle, e.g. with `swift run`.
    var routerURL: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Brouwster Router.app")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    init(store: ConfigStore = .standard) {
        self.store = store
        config = store.load()
        syncEnabled = syncState.enabled
        rescan()
    }

    /// Replaces the config without treating it as an edit made on this Mac.
    func replaceConfig(_ new: RoutingConfig) {
        try? store.backUp()
        applyingSyncedConfig = true
        config = new
        applyingSyncedConfig = false
    }

    func rescan() {
        browsers = BrowserCatalog.scan()
        refreshDefaultBrowserStatus()
    }

    // MARK: Routing

    func preview(_ text: String) -> (cleaned: URL, target: BrowserTarget?)? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespaces)), url.host != nil else { return nil }
        let cleaned = cleaner.clean(url)
        return (cleaned, Router(config: config).target(for: cleaned))
    }

    // MARK: Rules

    func addRule() {
        let target = config.defaultTarget ?? browsers.first.map { BrowserTarget(bundleIdentifier: $0.bundleIdentifier) } ?? fallback
        config.rules.append(DomainRule(domain: "", target: target))
    }

    func removeRule(_ id: DomainRule.ID) {
        config.rules.removeAll { $0.id == id }
    }

    // MARK: Targets

    /// Every selectable target: each browser, plus each of its profiles.
    var targets: [BrowserTarget] {
        browsers.flatMap { browser in
            [BrowserTarget(bundleIdentifier: browser.bundleIdentifier)]
                + browser.profiles.map { BrowserTarget(bundleIdentifier: browser.bundleIdentifier, profileDirectory: $0.directory) }
        }
    }

    func label(for target: BrowserTarget) -> String {
        guard let browser = browsers.first(where: { $0.bundleIdentifier == target.bundleIdentifier }) else {
            return "Not installed: \(target.bundleIdentifier)"
        }
        if let profile = target.unmatchedProfile {
            return "\(browser.name) — no profile here for \(profile.email ?? profile.name ?? profile.directory)"
        }
        guard let directory = target.profileDirectory else {
            return browser.profiles.isEmpty ? browser.name : "\(browser.name) — last used profile"
        }
        guard let profile = browser.profiles.first(where: { $0.directory == directory }) else {
            // Blocked: the profile is likely fine, we just can't read its name.
            return browser.profilesBlocked ? "\(browser.name) — \(directory)" : "\(browser.name) — missing profile \(directory)"
        }
        return "\(browser.name) — \(profile.name)" + (profile.email.map { " (\($0))" } ?? "")
    }

    // MARK: Privacy

    /// Browsers whose profiles macOS hides from Brouwster until it is allowed to read other apps' data.
    var browsersWithBlockedProfiles: [InstalledBrowser] { browsers.filter(\.profilesBlocked) }

    func openPrivacySettings() {
        // Full Disk Access reliably covers other apps' data folders.
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    // MARK: System default browser

    func refreshDefaultBrowserStatus() {
        let handler = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        isDefaultBrowser = handler.flatMap { Bundle(url: $0)?.bundleIdentifier } == Self.routerBundleIdentifier
    }

    func makeDefaultBrowser() {
        guard let routerURL else { return }
        NSWorkspace.shared.setDefaultApplication(at: routerURL, toOpenURLsWithScheme: "http") { _ in
            Task { @MainActor in self.refreshDefaultBrowserStatus() }
        }
    }
}
