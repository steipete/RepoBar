import Foundation

/// Persists simple user settings in UserDefaults.
public struct SettingsStore {
    private let defaults: UserDefaults
    static let storageKey = "com.steipete.repobar.settings"
    public static let mainAppSuiteName = "com.steipete.repobar"
    private let key = Self.storageKey
    private static let currentVersion = 3

    public init(defaults: UserDefaults = Self.defaultDefaults()) {
        self.defaults = defaults
    }

    public static func defaultDefaults() -> UserDefaults {
        .standard
    }

    public static func mainAppDefaults() -> UserDefaults {
        // A CLI launched directly inside RepoBar.app already uses the app's preferences domain.
        if Bundle.main.bundleIdentifier == self.mainAppSuiteName {
            return .standard
        }
        return UserDefaults(suiteName: self.mainAppSuiteName) ?? .standard
    }

    public func load() -> UserSettings {
        guard let data = defaults.data(forKey: key) else {
            return UserSettings()
        }

        let decoder = JSONDecoder()
        if let envelope = try? decoder.decode(SettingsEnvelope.self, from: data) {
            let settings = envelope.settings
            if envelope.version < Self.currentVersion {
                self.save(settings)
            }
            return settings
        }
        return UserSettings()
    }

    public func save(_ settings: UserSettings) {
        let envelope = SettingsEnvelope(version: Self.currentVersion, settings: settings)
        if let data = try? JSONEncoder().encode(envelope) {
            self.defaults.set(data, forKey: self.key)
        }
    }
}

private struct SettingsEnvelope: Codable {
    let version: Int
    let settings: UserSettings
}
