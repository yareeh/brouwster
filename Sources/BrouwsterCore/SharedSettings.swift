import Foundation

/// Settings as stored in iCloud Drive.
public struct SharedSettings: Codable, Equatable, Sendable {
    public var modified: Date
    public var config: RoutingConfig

    public init(modified: Date, config: RoutingConfig) {
        self.modified = modified
        self.config = config
    }
}

/// Reads and writes the shared settings file. File coordination makes iCloud download it first if needed.
public struct SharedSettingsStore: Sendable {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `Brouwster/settings.json` in iCloud Drive, or nil when iCloud Drive is off.
    public static var iCloudDrive: SharedSettingsStore? {
        let drive = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        guard FileManager.default.fileExists(atPath: drive.path) else { return nil }
        return SharedSettingsStore(fileURL: drive.appendingPathComponent("Brouwster/settings.json"))
    }

    /// Nil when nothing is shared yet. Throws when the file exists but can't be read,
    /// so callers don't mistake that for "nothing shared" and overwrite it. May wait for a download.
    public func load() throws -> SharedSettings? {
        do {
            var coordinationError: NSError?
            var result: Result<Data, Error>?
            NSFileCoordinator().coordinate(readingItemAt: fileURL, error: &coordinationError) { url in
                result = Result { try Data(contentsOf: url) }
            }
            if let coordinationError { throw coordinationError }
            guard let data = try result?.get() else { throw CocoaError(.fileReadUnknown) }
            return try JSONDecoder().decode(SharedSettings.self, from: data)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    public func save(_ settings: SharedSettings) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinationError) { url in
            result = Result { try data.write(to: url, options: .atomic) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        try result.get()
    }
}

/// What to do to bring this Mac and iCloud in line. The newest change wins.
public enum SyncAction: Equatable, Sendable {
    case none, push, pull
    /// First sync on this Mac: combine both sides so no rules are lost.
    case merge

    /// - Parameters:
    ///   - shared: modification date of the settings in iCloud, nil when there are none.
    ///   - lastSynced: modification date of the shared settings this Mac last had, nil before the first sync.
    ///   - localChange: when this Mac's settings were last edited, nil when already shared.
    public init(shared: Date?, lastSynced: Date?, localChange: Date?) {
        guard let shared else { self = .push; return }
        guard let lastSynced else { self = .merge; return }
        if shared == lastSynced {
            self = localChange == nil ? .none : .push
        } else {
            self = localChange.map { $0 > shared } ?? false ? .push : .pull
        }
    }
}
