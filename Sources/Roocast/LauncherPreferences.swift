import Foundation

/// Setup choices persisted under Application Support.
struct LauncherPreferences: Codable, Equatable {
    var onboardingCompleted: Bool
    var launcherHotKey: LauncherHotKey
    /// Last requested login-item state. The live switch is `SMAppService` status.
    var openAtLogin: Bool
    /// `$time` expansion. Missing keys in older files stay on.
    var timeExpanderEnabled: Bool
    var timeExpanderFormat: TimeExpanderFormat

    /// AC6. The setup screen starts here. Nothing is written until Continue.
    static let setupDefaults = LauncherPreferences(
        onboardingCompleted: false,
        launcherHotKey: .commandSpace,
        openAtLogin: true
    )

    init(
        onboardingCompleted: Bool,
        launcherHotKey: LauncherHotKey,
        openAtLogin: Bool,
        timeExpanderEnabled: Bool = TimeExpanderSettings.defaultEnabled,
        timeExpanderFormat: TimeExpanderFormat = TimeExpanderSettings.defaultFormat
    ) {
        self.onboardingCompleted = onboardingCompleted
        self.launcherHotKey = launcherHotKey
        self.openAtLogin = openAtLogin
        self.timeExpanderEnabled = timeExpanderEnabled
        self.timeExpanderFormat = timeExpanderFormat
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        onboardingCompleted = try container.decode(Bool.self, forKey: .onboardingCompleted)
        launcherHotKey = try container.decode(LauncherHotKey.self, forKey: .launcherHotKey)
        openAtLogin = try container.decode(Bool.self, forKey: .openAtLogin)
        timeExpanderEnabled = try container.decodeIfPresent(Bool.self, forKey: .timeExpanderEnabled)
            ?? TimeExpanderSettings.defaultEnabled
        timeExpanderFormat = try container.decodeIfPresent(
            TimeExpanderFormat.self,
            forKey: .timeExpanderFormat
        ) ?? TimeExpanderSettings.defaultFormat
    }
}

/// JSON file `launcher-preferences.json`. Missing or unreadable files use setup defaults.
@MainActor
final class LauncherPreferencesStore: ObservableObject {
    @Published private(set) var preferences: LauncherPreferences

    private let fileURL: URL

    nonisolated static var defaultFileURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent("Library/Application Support/Roocast", isDirectory: true)
            .appendingPathComponent("launcher-preferences.json", isDirectory: false)
    }

    init(fileURL: URL = LauncherPreferencesStore.defaultFileURL) {
        self.fileURL = fileURL
        preferences = Self.load(from: fileURL)
    }

    func save(hotKey: LauncherHotKey, openAtLogin: Bool, onboardingCompleted: Bool) {
        preferences = LauncherPreferences(
            onboardingCompleted: onboardingCompleted,
            launcherHotKey: hotKey,
            openAtLogin: openAtLogin,
            timeExpanderEnabled: preferences.timeExpanderEnabled,
            timeExpanderFormat: preferences.timeExpanderFormat
        )
        persist()
    }

    func saveTimeExpander(enabled: Bool, format: TimeExpanderFormat) {
        preferences.timeExpanderEnabled = enabled
        preferences.timeExpanderFormat = format
        persist()
    }

    nonisolated static func load(from url: URL) -> LauncherPreferences {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LauncherPreferences.self, from: data)
        else {
            return .setupDefaults
        }
        return decoded
    }

    private func persist() {
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(preferences)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            FocusRestorer.log("prefs: failed to persist \(error.localizedDescription)")
        }
    }
}
