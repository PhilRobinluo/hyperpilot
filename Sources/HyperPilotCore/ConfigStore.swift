import Foundation

public enum ConfigStoreError: Error, Equatable {
    case cannotCreateDirectory(String)
}

public struct ConfigStore: Sendable {
    public let configURL: URL

    public init(configURL: URL = ConfigStore.defaultConfigURL()) {
        self.configURL = configURL
    }

    public static func defaultConfigURL() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("hyperpilot", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public func loadOrCreateDefault() throws -> HyperPilotConfig {
        if FileManager.default.fileExists(atPath: configURL.path) {
            let data = try Data(contentsOf: configURL)
            return try JSONDecoder.hyperPilot.decode(HyperPilotConfig.self, from: data)
        }
        let config = HyperPilotConfig()
        try save(config)
        return config
    }

    public func save(_ config: HyperPilotConfig) throws {
        let directory = configURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw ConfigStoreError.cannotCreateDirectory(directory.path)
        }
        let data = try JSONEncoder.hyperPilot.encode(config)
        try data.write(to: configURL, options: [.atomic])
    }

    public func updateEnabled(_ enabled: Bool) throws -> HyperPilotConfig {
        var config = try loadOrCreateDefault()
        config.enabled = enabled
        try save(config)
        return config
    }
}

public extension JSONDecoder {
    static var hyperPilot: JSONDecoder {
        JSONDecoder()
    }
}

public extension JSONEncoder {
    static var hyperPilot: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
