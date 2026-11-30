import Darwin
import Foundation

/// Built-in light / dark / toggle commands.
///
/// `target(isDark:)` is the whole decision. The SkyLight call site only
/// reads the current theme and writes the bool this returns.
enum AppearanceCommand: Equatable {
    case setDark
    case setLight
    case toggle

    /// `true` is dark mode.
    nonisolated func target(isDark: Bool) -> Bool {
        switch self {
        case .setDark:
            return true
        case .setLight:
            return false
        case .toggle:
            return !isDark
        }
    }

    nonisolated var logName: String {
        switch self {
        case .setDark: return "dark"
        case .setLight: return "light"
        case .toggle: return "toggle"
        }
    }
}

/// Read and set the system appearance. Tests pass a fake client.
struct AppearanceThemeClient: Sendable {
    var isDark: @Sendable () -> Bool?
    var setDark: @Sendable (Bool) -> Void
}

/// System appearance. No AppleScript, so this path asks for no Automation grant.
///
/// Proven on macOS 26.7 with `SLSSetAppearanceThemeNotifying` (hardened runtime):
/// the getter flipped immediately and `AppleInterfaceStyle` followed, then the
/// original theme was restored. Writing the pref alone does not change the theme.
enum AppearanceTheme {
    /// Apply `command`. Returns false when the theme cannot be read or the
    /// read-back does not match the requested mode.
    @discardableResult
    nonisolated static func apply(_ command: AppearanceCommand) -> Bool {
        guard let symbols = SkyLightAppearance.symbols else {
            print("[appearance] \(command.logName) SkyLight symbols unavailable")
            return false
        }
        return apply(command, using: symbols.client())
    }

    @discardableResult
    nonisolated static func apply(
        _ command: AppearanceCommand,
        using client: AppearanceThemeClient
    ) -> Bool {
        guard let isDark = client.isDark() else {
            print("[appearance] \(command.logName) read failed")
            return false
        }
        let target = command.target(isDark: isDark)
        if target == isDark {
            print("[appearance] \(command.logName) already \(isDark ? "dark" : "light")")
            return true
        }
        print("[appearance] \(command.logName) \(isDark ? "dark" : "light") -> \(target ? "dark" : "light")")
        client.setDark(target)
        guard let after = client.isDark() else {
            print("[appearance] \(command.logName) readback failed")
            return false
        }
        let ok = after == target
        print("[appearance] \(command.logName) after=\(after ? "dark" : "light") ok=\(ok)")
        return ok
    }
}

/// SkyLight symbols, resolved on first use so launch does not pay for dlopen.
private enum SkyLightAppearance {
    typealias GetFn = @convention(c) () -> UInt8
    typealias SetLegacyFn = @convention(c) (UInt8) -> Void
    typealias SetNotifyFn = @convention(c) (UInt8, UInt8) -> Void

    struct Symbols: @unchecked Sendable {
        let get: GetFn
        let set: @Sendable (Bool) -> Void

        func client() -> AppearanceThemeClient {
            AppearanceThemeClient(
                isDark: { self.get() != 0 },
                setDark: { dark in self.set(dark) }
            )
        }
    }

    static let symbols: Symbols? = load()

    static func load() -> Symbols? {
        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            RTLD_LAZY
        ) else {
            let message = dlerror().map { String(cString: $0) } ?? "unknown"
            print("[appearance] dlopen failed \(message)")
            return nil
        }
        guard let getSym = dlsym(handle, "SLSGetAppearanceThemeLegacy") else {
            print("[appearance] SLSGetAppearanceThemeLegacy missing")
            return nil
        }
        let get = unsafeBitCast(getSym, to: GetFn.self)
        // notify=1 posts the same appearance notification Control Center uses,
        // so other apps update. Legacy is the fallback if that symbol is gone.
        if let setSym = dlsym(handle, "SLSSetAppearanceThemeNotifying") {
            let setNotify = unsafeBitCast(setSym, to: SetNotifyFn.self)
            print("[appearance] using SLSSetAppearanceThemeNotifying")
            return Symbols(
                get: get,
                set: { dark in setNotify(dark ? 1 : 0, 1) }
            )
        }
        if let setSym = dlsym(handle, "SLSSetAppearanceThemeLegacy") {
            let setLegacy = unsafeBitCast(setSym, to: SetLegacyFn.self)
            print("[appearance] using SLSSetAppearanceThemeLegacy")
            return Symbols(
                get: get,
                set: { dark in setLegacy(dark ? 1 : 0) }
            )
        }
        print("[appearance] appearance setter missing")
        return nil
    }
}
