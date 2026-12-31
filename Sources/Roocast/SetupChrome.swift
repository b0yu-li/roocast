import Foundation

/// Pure chrome rules for Settings and first-run setup.
///
/// The window title names the surface. Content does not repeat that title.
/// Settings applies immediately, so it has no Done button. Onboarding keeps Continue.
enum SetupChrome {
    static let openAtLoginTitle = "Open at login"
    static let timeExpanderTitle = "$time"
    static let openAtLoginCaption: String? = nil
    static let timeExpanderCaption: String? = nil
    static let showsShortcutDetail = false
    static let choiceRowUsesCard = false

    nonisolated static func windowTitle(for mode: SetupMode) -> String {
        switch mode {
        case .onboarding: "Set up Roocast"
        case .settings: "Roocast Settings"
        }
    }

    /// Always nil: the window title is the heading.
    nonisolated static func inContentTitle(for _: SetupMode) -> String? {
        nil
    }

    /// Settings and onboarding rely on the window title and the controls themselves.
    nonisolated static func subtitle(for _: SetupMode) -> String? {
        nil
    }

    /// Settings dismisses with close / Escape / Return. Onboarding finishes with Continue.
    nonisolated static func primaryButtonTitle(for mode: SetupMode) -> String? {
        switch mode {
        case .onboarding: "Continue"
        case .settings: nil
        }
    }

    nonisolated static func returnFinishes(mode: SetupMode) -> Bool {
        true
    }

    /// Move the selected launcher shortcut by `delta`, clamping at the ends.
    nonisolated static func movedHotKey(_ current: LauncherHotKey, delta: Int) -> LauncherHotKey {
        let all = Array(LauncherHotKey.allCases)
        guard let index = all.firstIndex(of: current) else { return current }
        let nextIndex = min(max(0, index + delta), all.count - 1)
        return all[nextIndex]
    }
}
