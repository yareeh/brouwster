import BrouwsterCore
import Foundation

/// Remembers this Mac's side of the iCloud sync between launches.
@MainActor
struct SyncState {
    private let defaults = UserDefaults.standard

    var enabled: Bool {
        get { defaults.bool(forKey: "syncEnabled") }
        nonmutating set { defaults.set(newValue, forKey: "syncEnabled") }
    }
    var lastSynced: Date? {
        get { defaults.object(forKey: "syncLastSynced") as? Date }
        nonmutating set { defaults.set(newValue, forKey: "syncLastSynced") }
    }
    var localChange: Date? {
        get { defaults.object(forKey: "syncLocalChange") as? Date }
        nonmutating set { defaults.set(newValue, forKey: "syncLocalChange") }
    }
}

extension AppModel {
    func setSyncEnabled(_ enabled: Bool) {
        syncEnabled = enabled
        syncState.enabled = enabled
        syncStatus = nil
        // Turning sync on again merges, as the two sides may have drifted apart.
        syncState.lastSynced = nil
        if enabled { Task { await sync() } }
    }

    /// Called on every edit: remembers it and shares it once typing pauses.
    func localConfigChanged() {
        guard syncEnabled else { return }
        syncState.localChange = Date()
        pendingSync?.cancel()
        pendingSync = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await sync() }
        }
    }

    func sync() async {
        guard syncEnabled else { return }
        guard let shared = SharedSettingsStore.iCloudDrive else {
            syncStatus = "iCloud Drive is turned off on this Mac."
            return
        }
        do {
            // Off the main thread: iCloud may have to download the file.
            let remote = try await Task.detached { try shared.load() }.value
            guard syncEnabled else { return }
            let needed = config.browsersWithProfiles.union(remote?.config.browsersWithProfiles ?? [])
            guard !isBlocked(needed) else { return }

            switch SyncAction(shared: remote?.modified, lastSynced: syncState.lastSynced, localChange: syncState.localChange) {
            case .none:
                applySynced(config)
            case .push:
                // An empty Mac has nothing to share, and iCloud may not have listed the file yet.
                if remote == nil, config == RoutingConfig() {
                    syncStatus = "Nothing in iCloud yet."
                    return
                }
                try push(to: shared)
            case .pull:
                guard let remote else { return }
                applySynced(remote.config)
                markSynced(remote.modified)
            case .merge:
                guard let remote else { return }
                applySynced(remote.config.localized(using: profilesByBrowser).merging(config))
                try push(to: shared)
            }
            syncStatus = "Synced with iCloud."
        } catch {
            syncStatus = "Sync failed: \(error.localizedDescription)"
        }
    }

    /// Shares an edit made just before quitting. Before the first sync it waits for the next launch, to merge.
    func flushSync() {
        guard syncEnabled, syncState.localChange != nil, syncState.lastSynced != nil,
              let shared = SharedSettingsStore.iCloudDrive, !isBlocked(config.browsersWithProfiles) else { return }
        try? push(to: shared)
    }

    private func push(to shared: SharedSettingsStore) throws {
        let modified = Date()
        try shared.save(SharedSettings(modified: modified, config: config.shared(using: profilesByBrowser)))
        markSynced(modified)
    }

    private func markSynced(_ modified: Date) {
        syncState.lastSynced = modified
        syncState.localChange = nil
    }

    /// Without the profile list, profiles can't be matched between Macs, so sync waits.
    private func isBlocked(_ needed: Set<String>) -> Bool {
        let blocked = browsersWithBlockedProfiles.filter { needed.contains($0.bundleIdentifier) }
        guard !blocked.isEmpty else { return false }
        syncStatus = "Sync is paused: macOS blocks reading profiles of "
            + blocked.map(\.name).formatted(.list(type: .and)) + ". See the Browsers tab."
        return true
    }

    private var profilesByBrowser: ProfilesByBrowser {
        Dictionary(uniqueKeysWithValues: browsers.map { ($0.bundleIdentifier, $0.profiles) })
    }

    private func applySynced(_ new: RoutingConfig) {
        let local = new.localized(using: profilesByBrowser)
        if local != config { replaceConfig(local) }
    }
}
