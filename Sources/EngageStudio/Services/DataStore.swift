import Foundation

public struct LoadedSnapshot: Sendable {
    public var settings: AppSettings
    public var platforms: [Platform]
    public var drafts: [Draft]
    public var seenNotifications: [String]
    public var warnings: [String]
}

public final class DataStore: @unchecked Sendable {
    public let baseDirectory: URL
    private let fileManager = FileManager.default
    private let lock = NSLock()

    public static var defaultDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("EngageStudio", isDirectory: true)
    }

    public init(baseDirectory: URL = DataStore.defaultDirectory) {
        self.baseDirectory = baseDirectory
    }

    public var settingsURL: URL { baseDirectory.appendingPathComponent("settings.json") }
    public var platformsURL: URL { baseDirectory.appendingPathComponent("platforms.json") }
    public var draftsURL: URL { baseDirectory.appendingPathComponent("drafts.json") }
    public var seenNotificationsURL: URL { baseDirectory.appendingPathComponent("seen-notifications.json") }
    public var backupsDirectory: URL { baseDirectory.appendingPathComponent("Backups", isDirectory: true) }

    public func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let string = try container.decode(String.self)
            let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            if let date = try? fractional.parse(string) {
                return date
            }
            let standard = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
            if let date = try? standard.parse(string) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO-8601 date string: \(string)"
            )
        }
        return decoder
    }

    public func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public func loadAll() -> LoadedSnapshot {
        lock.lock()
        defer { lock.unlock() }

        var warnings: [String] = []
        let settings = loadJSON(
            AppSettings.self,
            from: settingsURL,
            fallback: .defaultValue,
            label: "settings.json",
            warnings: &warnings
        )
        let loadedPlatforms = loadJSON(
            [Platform].self,
            from: platformsURL,
            fallback: Platform.builtInPlatforms,
            label: "platforms.json",
            warnings: &warnings
        )
        let platforms = loadedPlatforms.isEmpty ? Platform.builtInPlatforms : loadedPlatforms
        let drafts = loadJSON(
            [Draft].self,
            from: draftsURL,
            fallback: [],
            label: "drafts.json",
            warnings: &warnings
        )
        let seenNotifications = loadJSON(
            [String].self,
            from: seenNotificationsURL,
            fallback: [],
            label: "seen-notifications.json",
            warnings: &warnings
        )

        return LoadedSnapshot(
            settings: settings,
            platforms: platforms,
            drafts: drafts,
            seenNotifications: seenNotifications,
            warnings: warnings
        )
    }

    public func saveSettings(_ settings: AppSettings) throws {
        lock.lock()
        defer { lock.unlock() }
        try saveJSON(settings, to: settingsURL)
    }

    public func savePlatforms(_ platforms: [Platform]) throws {
        lock.lock()
        defer { lock.unlock() }
        try saveJSON(platforms, to: platformsURL)
    }

    public func saveDrafts(_ drafts: [Draft]) throws {
        lock.lock()
        defer { lock.unlock() }
        try saveJSON(drafts, to: draftsURL)
    }

    public func saveSeenNotifications(_ ids: [String]) throws {
        lock.lock()
        defer { lock.unlock() }
        try saveJSON(ids, to: seenNotificationsURL)
    }

    @discardableResult
    public func backupAll() throws -> URL {
        lock.lock()
        defer { lock.unlock() }

        let stamp = Self.timestampString()
        let destination = backupsDirectory.appendingPathComponent(stamp, isDirectory: true)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        for url in [settingsURL, platformsURL, draftsURL, seenNotificationsURL] where fileManager.fileExists(atPath: url.path) {
            let target = destination.appendingPathComponent(url.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: url, to: target)
        }
        return destination
    }

    private func loadJSON<T: Decodable>(
        _ type: T.Type,
        from url: URL,
        fallback: T,
        label: String,
        warnings: inout [String]
    ) -> T {
        guard fileManager.fileExists(atPath: url.path) else {
            return fallback
        }
        do {
            let data = try Data(contentsOf: url)
            return try makeDecoder().decode(T.self, from: data)
        } catch {
            let backupName = "\(url.deletingPathExtension().lastPathComponent).backup-\(Self.timestampString()).json"
            let backupURL = baseDirectory.appendingPathComponent(backupName)
            do {
                if !fileManager.fileExists(atPath: backupURL.path) {
                    try fileManager.copyItem(at: url, to: backupURL)
                }
                warnings.append("Failed to decode \(label): \(error.localizedDescription). Preserved backup at \(backupName).")
            } catch {
                warnings.append("Failed to decode \(label): \(error.localizedDescription). Could not create backup: \(error.localizedDescription).")
            }
            return fallback
        }
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(value)
        try data.write(to: url, options: .atomic)
    }

    private static func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: Date())
    }
}
