import XCTest
@testable import Roocast

/// S005 — calculator result copy chrome and pasteboard text.
final class CalculatorCopyTests: XCTestCase {
    private var calculatorItem: AppItem {
        AppItem.calculator(Calculator.evaluate("1000*1000")!)
    }

    private var appItem: AppItem {
        AppItem.stub(name: "Notes")
    }

    /// S005 AC1 — Return copies the plain answer and dismisses the launcher.
    func testAC1_ReturnCopiesPlainAnswerAndCloses() {
        let plan = CalculatorCopy.returnPlan(for: calculatorItem)
        XCTAssertEqual(plan?.pasteboardText, "1000000")
        XCTAssertEqual(plan?.dismissesLauncher, true)
    }

    /// S005 AC2 — footer primary action is Copy on a calculator row.
    func testAC2_FooterSaysCopyOnCalculatorRow() {
        XCTAssertEqual(CalculatorCopy.footerTitle(for: calculatorItem), "Copy")
    }

    /// S005 AC3 — ⌘K lists Copy first on a calculator row.
    func testAC3_ActionsOfferCopyFirstOnCalculatorRow() {
        XCTAssertEqual(
            LauncherActionsModel.actions(for: calculatorItem, isDemoted: false).first,
            .copy
        )
        XCTAssertFalse(
            LauncherActionsModel.actions(for: calculatorItem, isDemoted: false).contains(.open)
        )
    }

    /// S005 AC4 — copied text is the plain answer, not the grouped display.
    func testAC4_CopiedTextIsPlainAnswer() {
        XCTAssertEqual(calculatorItem.name, "1,000,000")
        XCTAssertEqual(CalculatorCopy.pasteboardText(for: calculatorItem), "1000000")
    }

    /// S005 AC5 — app rows keep Open.
    func testAC5_AppRowStaysOpen() {
        XCTAssertEqual(CalculatorCopy.footerTitle(for: appItem), "Open")
        XCTAssertEqual(
            LauncherActionsModel.actions(for: appItem, isDemoted: false).first,
            .open
        )
        XCTAssertNil(CalculatorCopy.returnPlan(for: appItem))
    }
}
