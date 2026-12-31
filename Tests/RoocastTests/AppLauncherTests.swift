import XCTest
@testable import Roocast

final class AppLauncherTests: XCTestCase {

    // MARK: - AppItem

    func testAppItemWithProfile() {
        let url = URL(fileURLWithPath: "/Applications/Firefox.app")
        let appItem = AppItem(url: url, isRunning: true, profile: "work")

        XCTAssertEqual(appItem.name, "Firefox")
        XCTAssertEqual(appItem.profile, "work")
        XCTAssertTrue(appItem.isRunning)
        XCTAssertEqual(appItem.kind, .app)
    }

    func testAppItemWithoutProfile() {
        let url = URL(fileURLWithPath: "/Applications/Safari.app")
        let appItem = AppItem(url: url, isRunning: false)

        XCTAssertEqual(appItem.name, "Safari")
        XCTAssertNil(appItem.profile)
        XCTAssertFalse(appItem.isRunning)
    }

    func testAppItemSearchTextWithProfile() {
        let url = URL(fileURLWithPath: "/Applications/Firefox.app")
        let appItem = AppItem(url: url, isRunning: true, profile: "work")

        XCTAssertTrue(appItem.searchText.contains("Firefox"))
        XCTAssertTrue(appItem.searchText.contains("work"))
    }

    func testAppItemSearchTextWithoutProfile() {
        let url = URL(fileURLWithPath: "/Applications/Safari.app")
        let appItem = AppItem(url: url, isRunning: false)

        XCTAssertEqual(appItem.searchText, "Safari")
    }

    func testAppItemStub() {
        let item = AppItem.stub(name: "Notes", profile: nil, isRunning: true)
        XCTAssertEqual(item.name, "Notes")
        XCTAssertNil(item.icon)
        XCTAssertTrue(item.isRunning)
        XCTAssertEqual(item.searchText, "Notes")
    }

    /// S001 AC4 — live Cursor.app is labeled with the macOS display name.
    func testAC4_IndexedCursorAppUsesGrokBuildDisplayName() throws {
        let path = "/Applications/Cursor.app"
        try XCTSkipIf(
            !FileManager.default.fileExists(atPath: path),
            "No Cursor.app in /Applications on this machine"
        )
        let displayName = FileManager.default.displayName(atPath: path)
        try XCTSkipIf(
            displayName.localizedCaseInsensitiveCompare("Grok Build") != .orderedSame
                && displayName.localizedCaseInsensitiveCompare("Grok Build.app") != .orderedSame,
            "Cursor.app display name is \(displayName), not Grok Build"
        )

        let item = AppItem(url: URL(fileURLWithPath: path))
        XCTAssertEqual(item.name, "Grok Build")
        XCTAssertTrue(item.searchText.localizedCaseInsensitiveContains("Grok Build"))
        XCTAssertTrue(item.searchText.localizedCaseInsensitiveContains("Cursor"))
    }

    /// S001 AC5 — Safari’s display name and `.app` name still match.
    func testAC5_SafariKeepsMatchingDisplayAndFileName() throws {
        let path = "/Applications/Safari.app"
        try XCTSkipIf(
            !FileManager.default.fileExists(atPath: path),
            "No Safari.app in /Applications on this machine"
        )
        let item = AppItem(url: URL(fileURLWithPath: path))
        XCTAssertEqual(item.name, "Safari")
        XCTAssertEqual(item.searchText, "Safari")
    }

    // MARK: - Quit command (via AppIndex facade)

    func testQuitCommandMatchesPrefixes() {
        XCTAssertTrue(AppIndex.matchesQuitCommand("q"))
        XCTAssertTrue(AppIndex.matchesQuitCommand("quit"))
        XCTAssertFalse(AppIndex.matchesQuitCommand("quite"))
    }

    func testQuitCommandItemKind() {
        XCTAssertEqual(AppItem.quitRoocast.kind, .quit)
        XCTAssertEqual(AppItem.quitRoocast.name, "Quit Roocast")
    }

    @MainActor
    func testSearchReturnsQuitCommand() {
        let index = AppIndex()
        let results = index.search("quit")
        XCTAssertTrue(results.contains { $0.kind == .quit })
        XCTAssertEqual(results.first?.kind, .quit)
    }

    // MARK: - Layout / version

    func testLauncherLayoutIsCompact() {
        XCTAssertEqual(LauncherLayout.width, 640)
        XCTAssertEqual(LauncherLayout.height, 400 + LauncherLayout.footerHeight)
        XCTAssertEqual(LauncherLayout.footerHeight, 32)
        XCTAssertGreaterThan(LauncherLayout.cornerRadius, 0)
    }

    func testAppVersionString() {
        XCTAssertEqual(AppVersion.string, "0.18.1")
        XCTAssertEqual(AppVersion.major, 0)
        XCTAssertEqual(AppVersion.minor, 18)
        XCTAssertEqual(AppVersion.patch, 1)
        XCTAssertEqual(AppVersion.build, 8)
    }

    /// Reindex must reuse the same id or the switcher ForEach rebuilds every row (visible jump).
    func testAppItemIDStableAcrossRunningFlag() {
        let a = AppItem.stub(name: "Notes", path: "/Applications/Notes.app", isRunning: true)
        let b = AppItem.stub(name: "Notes", path: "/Applications/Notes.app", isRunning: false)
        XCTAssertEqual(a.id, b.id)
        XCTAssertEqual(a.id, AppItem.stableID(path: "/Applications/Notes.app"))
    }

    func testAppItemIDDiffersByProfile() {
        let work = AppItem.stub(
            name: "Firefox",
            profile: "work",
            path: "/Applications/Firefox.app"
        )
        let personal = AppItem.stub(
            name: "Firefox",
            profile: "personal",
            path: "/Applications/Firefox.app"
        )
        XCTAssertNotEqual(work.id, personal.id)
    }

    func testAppItemSearchTextIncludesProfileAndAliases() {
        let profiled = AppItem.stub(
            name: "Firefox",
            profile: "work",
            path: "/Applications/Firefox.app"
        )
        XCTAssertEqual(profiled.searchText, "Firefox work")

        let folder = AppItem.folderStub(name: "Downloads", aliases: ["dl", "download"])
        XCTAssertEqual(folder.searchText, "Downloads dl download")
    }
}
