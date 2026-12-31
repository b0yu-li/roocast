import XCTest
@testable import Roocast

/// S002 — Settings / onboarding chrome rules extracted from `SetupView`.
final class SetupChromeTests: XCTestCase {
    /// S002 AC2 — Up/Down moves between the two launcher shortcuts and clamps at the ends.
    func testAC2_ArrowMoveChangesHotKey() {
        XCTAssertEqual(SetupChrome.movedHotKey(.commandSpace, delta: 1), .optionSpace)
        XCTAssertEqual(SetupChrome.movedHotKey(.optionSpace, delta: -1), .commandSpace)
        XCTAssertEqual(SetupChrome.movedHotKey(.commandSpace, delta: -1), .commandSpace)
        XCTAssertEqual(SetupChrome.movedHotKey(.optionSpace, delta: 1), .optionSpace)
    }

    /// S002 AC4 / AC7 — immediate-apply Settings has no Done button.
    func testAC4_SettingsHasNoPrimaryButton() {
        XCTAssertNil(SetupChrome.primaryButtonTitle(for: .settings))
        XCTAssertTrue(SetupChrome.returnFinishes(mode: .settings))
    }

    /// S002 AC6 — the window title names the surface; content does not repeat it.
    func testAC6_WindowTitleIsTheOnlyHeading() {
        XCTAssertEqual(SetupChrome.windowTitle(for: .settings), "Roocast Settings")
        XCTAssertEqual(SetupChrome.windowTitle(for: .onboarding), "Set up Roocast")
        XCTAssertNil(SetupChrome.inContentTitle(for: .settings))
        XCTAssertNil(SetupChrome.inContentTitle(for: .onboarding))
        XCTAssertNil(SetupChrome.subtitle(for: .settings))
        XCTAssertNil(SetupChrome.subtitle(for: .onboarding))
    }

    /// S004 AC1 — short labels, no captions, no Settings subtitle, no Spotlight note.
    func testAC1_SettingsUsesShortLabelsAndNoCaptions() {
        XCTAssertEqual(SetupChrome.openAtLoginTitle, "Open at login")
        XCTAssertEqual(SetupChrome.timeExpanderTitle, "$time")
        XCTAssertNil(SetupChrome.openAtLoginCaption)
        XCTAssertNil(SetupChrome.timeExpanderCaption)
        XCTAssertNil(SetupChrome.subtitle(for: .settings))
        XCTAssertFalse(SetupChrome.showsShortcutDetail)
    }

    /// S004 AC3 — shortcut and format choices are quiet radio rows, not cards.
    func testAC3_ChoiceRowsAreQuietRadios() {
        XCTAssertFalse(SetupChrome.choiceRowUsesCard)
        XCTAssertEqual(LauncherHotKey.commandSpace.title, "⌘ Space")
        XCTAssertEqual(LauncherHotKey.optionSpace.title, "⌥ Space")
        XCTAssertEqual(TimeExpanderFormat.dateTime.title, "Date and time")
        XCTAssertEqual(TimeExpanderFormat.date.title, "Date")
        XCTAssertEqual(TimeExpanderFormat.time.title, "Time")
    }

    /// S004 AC5 — onboarding keeps Continue and does not show `$time`.
    func testAC5_OnboardingKeepsContinueAndHidesTime() {
        XCTAssertEqual(SetupChrome.primaryButtonTitle(for: .onboarding), "Continue")
        XCTAssertFalse(TimeExpanderSettings.showsToggle(mode: .onboarding))
        XCTAssertNil(SetupChrome.subtitle(for: .onboarding))
    }

    /// S002 AC8 — first-run setup keeps an explicit Continue action.
    func testAC8_OnboardingKeepsContinue() {
        XCTAssertEqual(SetupChrome.primaryButtonTitle(for: .onboarding), "Continue")
        XCTAssertTrue(SetupChrome.returnFinishes(mode: .onboarding))
    }
}
