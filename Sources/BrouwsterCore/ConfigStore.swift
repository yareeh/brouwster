import Foundation

/// Persists the routing config as JSON.
public struct ConfigStore: Sendable {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `~/Library/Application Support/Brouwster/config.json`
    public static var standard: ConfigStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ConfigStore(fileURL: support.appendingPathComponent("Brouwster/config.json"))
    }

    public func load() -> RoutingConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let config = try? JSONDecoder().decode(RoutingConfig.self, from: data) else { return RoutingConfig() }
        return config
    }

    /// Keeps a copy of the current file as `config.backup.json` next to it, replacing the previous copy.
    public func backUp() throws {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let backup = fileURL.deletingLastPathComponent().appendingPathComponent("config.backup.json")
        try data.write(to: backup, options: .atomic)
    }

    public func save(_ config: RoutingConfig) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: fileURL, options: .atomic)
    }
}
