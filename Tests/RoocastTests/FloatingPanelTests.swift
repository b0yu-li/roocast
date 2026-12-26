import XCTest
@testable import Roocast

final class FloatingPanelTests: XCTestCase {

    func testKeyCodesMatchCarbonVirtualKeys() {
        XCTAssertEqual(KeyCode.returnKey, 36)
        XCTAssertEqual(KeyCode.keypadEnter, 76)
        XCTAssertEqual(KeyCode.escape, 53)
        XCTAssertEqual(KeyCode.upArrow, 126)
        XCTAssertEqual(KeyCode.downArrow, 125)
    }

    func testHotKeyIDsAreDistinct() {
        XCTAssertEqual(HotKeyID.launcher.rawValue, 1)
        XCTAssertEqual(HotKeyID.clipboard.rawValue, 2)
        XCTAssertNotEqual(HotKeyID.launcher, HotKeyID.clipboard)
    }

    func testClipboardLayoutIsCompact() {
        XCTAssertEqual(ClipboardLayout.width, 680)
        XCTAssertEqual(ClipboardLayout.listWidth, 290)
        XCTAssertEqual(ClipboardLayout.height, 420)
        XCTAssertGreaterThan(ClipboardLayout.cornerRadius, 0)
    }

    func testLauncherAndClipboardLayoutsDiffer() {
        // Panels share FloatingPanel chrome but keep distinct sizes.
        XCTAssertNotEqual(LauncherLayout.width, ClipboardLayout.width)
        XCTAssertNotEqual(LauncherLayout.height, ClipboardLayout.height)
    }

    func testDefaultOriginCentersHorizontallyNearTop() {
        let visible = CGRect(x: 0, y: 0, width: 1920, height: 1050)
        let size = CGSize(width: LauncherLayout.width, height: LauncherLayout.height)
        let origin = FloatingPanelLayout.defaultOrigin(visibleFrame: visible, panelSize: size)

        XCTAssertEqual(origin.x, visible.midX - size.width / 2, accuracy: 0.5)
        XCTAssertEqual(origin.y, visible.maxY - size.height - FloatingPanelLayout.topInset, accuracy: 0.5)
        XCTAssertEqual(origin.x + size.width / 2, visible.midX, accuracy: 0.5)
    }

    func testDefaultOriginRespectsVisibleFrameOffset() {
        // Secondary display whose visible frame does not start at the origin.
        let visible = CGRect(x: 1920, y: 40, width: 1512, height: 900)
        let size = CGSize(width: 640, height: 432)
        let origin = FloatingPanelLayout.defaultOrigin(visibleFrame: visible, panelSize: size)

        XCTAssertEqual(origin.x, 1920 + (1512 - 640) / 2, accuracy: 0.5)
        XCTAssertEqual(origin.y, 40 + 900 - 432 - FloatingPanelLayout.topInset, accuracy: 0.5)
    }
}
