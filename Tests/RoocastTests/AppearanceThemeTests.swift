import XCTest
@testable import Roocast

final class AppearanceThemeTests: XCTestCase {
    func testSetDarkTargetsDark() {
        XCTAssertTrue(AppearanceCommand.setDark.target(isDark: false))
        XCTAssertTrue(AppearanceCommand.setDark.target(isDark: true))
    }

    func testSetLightTargetsLight() {
        XCTAssertFalse(AppearanceCommand.setLight.target(isDark: true))
        XCTAssertFalse(AppearanceCommand.setLight.target(isDark: false))
    }

    func testToggleFlips() {
        XCTAssertTrue(AppearanceCommand.toggle.target(isDark: false))
        XCTAssertFalse(AppearanceCommand.toggle.target(isDark: true))
    }

    func testApplySetDarkWritesWhenLight() {
        let fake = FakeAppearance(dark: false)
        XCTAssertTrue(AppearanceTheme.apply(.setDark, using: fake.client))
        XCTAssertEqual(fake.sets, [true])
        XCTAssertEqual(fake.dark, true)
    }

    func testApplySetDarkIsNoOpWhenAlreadyDark() {
        let fake = FakeAppearance(dark: true)
        XCTAssertTrue(AppearanceTheme.apply(.setDark, using: fake.client))
        XCTAssertEqual(fake.sets, [])
        XCTAssertEqual(fake.dark, true)
    }

    func testApplySetLightWritesWhenDark() {
        let fake = FakeAppearance(dark: true)
        XCTAssertTrue(AppearanceTheme.apply(.setLight, using: fake.client))
        XCTAssertEqual(fake.sets, [false])
        XCTAssertEqual(fake.dark, false)
    }

    func testApplyToggleFlipsAndReadback() {
        let fake = FakeAppearance(dark: true)
        XCTAssertTrue(AppearanceTheme.apply(.toggle, using: fake.client))
        XCTAssertEqual(fake.sets, [false])
        XCTAssertEqual(fake.dark, false)
    }

    func testApplyFailsWhenThemeCannotBeRead() {
        let fake = FakeAppearance(dark: nil)
        XCTAssertFalse(AppearanceTheme.apply(.toggle, using: fake.client))
        XCTAssertEqual(fake.sets, [])
    }

    func testApplyFailsWhenReadbackDisagrees() {
        let fake = FakeAppearance(dark: false, ignoreSet: true)
        XCTAssertFalse(AppearanceTheme.apply(.setDark, using: fake.client))
        XCTAssertEqual(fake.sets, [true])
        XCTAssertEqual(fake.dark, false)
    }
}

private final class FakeAppearance: @unchecked Sendable {
    var dark: Bool?
    var sets: [Bool] = []
    var ignoreSet: Bool

    init(dark: Bool?, ignoreSet: Bool = false) {
        self.dark = dark
        self.ignoreSet = ignoreSet
    }

    var client: AppearanceThemeClient {
        AppearanceThemeClient(
            isDark: { self.dark },
            setDark: { value in
                self.sets.append(value)
                if !self.ignoreSet {
                    self.dark = value
                }
            }
        )
    }
}
