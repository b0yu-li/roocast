import Foundation

/// Spotlight’s “Show Spotlight search” entry in `com.apple.symbolichotkeys`.
struct SymbolicHotKey: Equatable {
    var enabled: Bool
    /// `(character, virtual key, modifiers)`. Modifiers here are the symbolic-hotkey
    /// bitfield (⌘ is 1<<20), not Carbon’s `cmdKey`.
    var parameters: [Int]
}

/// AC4. ⌘Space turns Spotlight’s shortcut off. ⌥Space turns it back on.
/// A missing key 64 still has to be written — the system default is not stored until then.
enum SpotlightShortcutPlan {
    static let showSpotlightKey = 64
    /// ASCII space, kVK_Space, NSEvent command (1<<20).
    static let standardCommandSpaceParameters = [32, 49, 1_048_576]

    static func applying(_ choice: LauncherHotKey, to current: SymbolicHotKey?) -> SymbolicHotKey {
        let parameters = preservedParameters(current)
        switch choice {
        case .commandSpace:
            return SymbolicHotKey(enabled: false, parameters: parameters)
        case .optionSpace:
            return SymbolicHotKey(enabled: true, parameters: parameters)
        }
    }

    private static func preservedParameters(_ current: SymbolicHotKey?) -> [Int] {
        guard let current, current.parameters.count == 3 else {
            return standardCommandSpaceParameters
        }
        return current.parameters
    }
}
