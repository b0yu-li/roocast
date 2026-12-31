import Carbon
import XCTest
@testable import Roocast

final class LauncherSetupPolicyTests: XCTestCase {

    // MARK: - AC1–AC3 startup

    func testUserLaunchWithoutOnboardingShowsSetup() {
        XCTAssertEqual(
            StartupPresentation.surface(isLoginLaunch: false, onboardingCompleted: false),
            .onboarding
        )
    }

    func testLoginLaunchStaysHidden() {
        XCTAssertEqual(
            StartupPresentation.surface(isLoginLaunch: true, onboardingCompleted: false),
            .hidden
        )
        XCTAssertEqual(
            StartupPresentation.surface(isLoginLaunch: true, onboardingCompleted: true),
            .hidden
        )
    }

    func testUserLaunchAfterOnboardingShowsLauncher() {
        XCTAssertEqual(
            StartupPresentation.surface(isLoginLaunch: false, onboardingCompleted: true),
            .launcher
        )
    }

    // MARK: - Launcher hotkey chords

    func testCommandSpaceUsesCarbonCommandModifier() {
        XCTAssertEqual(LauncherHotKey.commandSpace.carbonKeyCode, UInt32(kVK_Space))
        XCTAssertEqual(LauncherHotKey.commandSpace.carbonModifiers, UInt32(cmdKey))
    }

    func testOptionSpaceUsesCarbonOptionModifier() {
        XCTAssertEqual(LauncherHotKey.optionSpace.carbonKeyCode, UInt32(kVK_Space))
        XCTAssertEqual(LauncherHotKey.optionSpace.carbonModifiers, UInt32(optionKey))
        XCTAssertNotEqual(
            LauncherHotKey.commandSpace.carbonModifiers,
            LauncherHotKey.optionSpace.carbonModifiers
        )
    }

    // MARK: - AC4 Spotlight shortcut

    func testCommandSpaceDisablesSpotlightAndKeepsParameters() {
        let current = SymbolicHotKey(enabled: true, parameters: [32, 49, 1_048_576])
        let next = SpotlightShortcutPlan.applying(.commandSpace, to: current)
        XCTAssertFalse(next.enabled)
        XCTAssertEqual(next.parameters, [32, 49, 1_048_576])
    }

    func testOptionSpaceReenablesSpotlightAndKeepsCustomParameters() {
        let current = SymbolicHotKey(enabled: false, parameters: [32, 49, 999])
        let next = SpotlightShortcutPlan.applying(.optionSpace, to: current)
        XCTAssertTrue(next.enabled)
        XCTAssertEqual(next.parameters, [32, 49, 999])
    }

    func testMissingSpotlightRecordUsesStandardCommandSpaceParameters() {
        let disabled = SpotlightShortcutPlan.applying(.commandSpace, to: nil)
        XCTAssertFalse(disabled.enabled)
        XCTAssertEqual(disabled.parameters, SpotlightShortcutPlan.standardCommandSpaceParameters)
        XCTAssertEqual(disabled.parameters, [32, 49, 1_048_576])

        let enabled = SpotlightShortcutPlan.applying(.optionSpace, to: nil)
        XCTAssertTrue(enabled.enabled)
        XCTAssertEqual(enabled.parameters, [32, 49, 1_048_576])
    }

    func testIncompleteSpotlightParametersAreReplaced() {
        let current = SymbolicHotKey(enabled: true, parameters: [32])
        let next = SpotlightShortcutPlan.applying(.commandSpace, to: current)
        XCTAssertEqual(next.parameters, SpotlightShortcutPlan.standardCommandSpaceParameters)
        XCTAssertFalse(next.enabled)
    }

    // MARK: - AC9 uninstall

    func testUninstallRestoresSpotlightOnlyWhenRoocastTookCommandSpace() {
        XCTAssertTrue(
            UninstallSideEffects.shouldRestoreSpotlight(
                LauncherPreferences(
                    onboardingCompleted: true,
                    launcherHotKey: .commandSpace,
                    openAtLogin: true
                )
            )
        )
        XCTAssertFalse(
            UninstallSideEffects.shouldRestoreSpotlight(
                LauncherPreferences(
                    onboardingCompleted: true,
                    launcherHotKey: .optionSpace,
                    openAtLogin: false
                )
            )
        )
        XCTAssertFalse(
            UninstallSideEffects.shouldRestoreSpotlight(
                LauncherPreferences(
                    onboardingCompleted: false,
                    launcherHotKey: .commandSpace,
                    openAtLogin: true
                )
            )
        )
        XCTAssertFalse(UninstallSideEffects.shouldRestoreSpotlight(nil))
    }
}

@MainActor
final class LauncherPreferencesStoreTests: XCTestCase {
    func testMissingFileUsesSetupDefaults() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("roocast-prefs-missing-\(UUID().uuidString).json")
        let loaded = LauncherPreferencesStore.load(from: url)
        XCTAssertEqual(loaded, .setupDefaults)
        XCTAssertFalse(loaded.onboardingCompleted)
        XCTAssertEqual(loaded.launcherHotKey, .commandSpace)
        XCTAssertTrue(loaded.openAtLogin)
        XCTAssertTrue(loaded.timeExpanderEnabled)
        XCTAssertEqual(loaded.timeExpanderFormat, .dateTime)
    }

    /// S003 AC6 — toggle and format survive a save / reload.
    func testAC6_TimeExpanderPrefsRoundTrip() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("roocast-prefs-expander-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = LauncherPreferencesStore(fileURL: url)
        store.save(hotKey: .commandSpace, openAtLogin: true, onboardingCompleted: true)
        store.saveTimeExpander(enabled: false, format: .time)
        let loaded = LauncherPreferencesStore.load(from: url)
        XCTAssertTrue(loaded.onboardingCompleted)
        XCTAssertFalse(loaded.timeExpanderEnabled)
        XCTAssertEqual(loaded.timeExpanderFormat, .time)
    }

    /// S003 AC6 — a preferences file from before this story still loads, expander on.
    func testAC6_LegacyPrefsDefaultExpanderOn() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("roocast-prefs-legacy-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let legacy = """
        {"onboardingCompleted":true,"launcherHotKey":"commandSpace","openAtLogin":false}
        """
        try legacy.data(using: .utf8)!.write(to: url)
        let loaded = LauncherPreferencesStore.load(from: url)
        XCTAssertTrue(loaded.onboardingCompleted)
        XCTAssertEqual(loaded.launcherHotKey, .commandSpace)
        XCTAssertFalse(loaded.openAtLogin)
        XCTAssertTrue(loaded.timeExpanderEnabled)
        XCTAssertEqual(loaded.timeExpanderFormat, .dateTime)
    }

    func testSaveRoundTrip() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("roocast-prefs-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = LauncherPreferencesStore(fileURL: url)
        store.save(hotKey: .optionSpace, openAtLogin: false, onboardingCompleted: true)
        let loaded = LauncherPreferencesStore.load(from: url)
        XCTAssertTrue(loaded.onboardingCompleted)
        XCTAssertEqual(loaded.launcherHotKey, .optionSpace)
        XCTAssertFalse(loaded.openAtLogin)
    }
}
