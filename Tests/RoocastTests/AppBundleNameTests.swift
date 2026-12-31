import XCTest
@testable import Roocast

/// S001 — pure display-name / `.app` name resolution.
final class AppBundleNameTests: XCTestCase {
    /// S001 AC4 — a localized macOS name wins over the `.app` filename stem.
    func testAC4_ResolvedDisplayNamePrefersLocalizedName() {
        XCTAssertEqual(
            AppBundleName.resolvedDisplayName(fileName: "Cursor", localizedName: "Grok Build"),
            "Grok Build"
        )
        XCTAssertEqual(
            AppBundleName.resolvedDisplayName(fileName: "Cursor", localizedName: "Grok Build.app"),
            "Grok Build"
        )
    }

    /// S001 AC6 — blank or missing localized names fall back to the filename stem.
    func testAC6_BlankLocalizedNameFallsBackToFileName() {
        XCTAssertEqual(
            AppBundleName.resolvedDisplayName(fileName: "Cursor", localizedName: nil),
            "Cursor"
        )
        XCTAssertEqual(
            AppBundleName.resolvedDisplayName(fileName: "Cursor", localizedName: "   "),
            "Cursor"
        )
        XCTAssertEqual(
            AppBundleName.resolvedDisplayName(fileName: "Safari", localizedName: "Safari"),
            "Safari"
        )
    }

    func testFileNameStemFromBundlePath() {
        XCTAssertEqual(AppBundleName.fileName(from: "/Applications/Cursor.app"), "Cursor")
        XCTAssertEqual(AppBundleName.fileName(from: "/Applications/Safari.app"), "Safari")
    }
}
