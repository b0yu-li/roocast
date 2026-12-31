import Foundation

/// Resolves the two names a launcher must know for an `.app` bundle.
///
/// macOS display name is what Finder / LaunchServices show (`Grok Build`).
/// The `.app` filename stem is the compatibility name (`Cursor`). Either may
/// be what the user types; a blank display name falls back to the filename.
enum AppBundleName {
    /// Filename stem: `/Applications/Cursor.app` → `Cursor`.
    nonisolated static func fileName(from path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    /// Trim whitespace and a trailing `.app` so labels stay human-readable.
    nonisolated static func normalizedDisplayName(_ raw: String?) -> String {
        guard var name = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return ""
        }
        if name.lowercased().hasSuffix(".app") {
            name = String(name.dropLast(4)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name
    }

    /// Prefer the localized macOS display name; otherwise use the filename stem.
    nonisolated static func resolvedDisplayName(fileName: String, localizedName: String?) -> String {
        let display = normalizedDisplayName(localizedName)
        return display.isEmpty ? fileName : display
    }
}
