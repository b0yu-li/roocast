import XCTest
@testable import Roocast

final class ClipboardSummonTests: XCTestCase {

    /// AC10–AC11. A later summon must not keep the index from the previous one.
    func testSummonSelectsNewestRowNotPreviousIndex() {
        let before = ClipboardSummon(query: "old", selectedIndex: 4, scrollEpoch: 2)
        let after = ClipboardSummon.apply(before)
        XCTAssertEqual(after.query, "")
        XCTAssertEqual(after.selectedIndex, 0)
        XCTAssertEqual(after.scrollEpoch, 3)
    }

    /// AC11. Already on row 0 still has to scroll — the offset can outlive the index.
    func testSummonBumpsEpochWhenAlreadyAtTop() {
        let before = ClipboardSummon(query: "", selectedIndex: 0, scrollEpoch: 7)
        let after = ClipboardSummon.apply(before)
        XCTAssertEqual(after.query, "")
        XCTAssertEqual(after.selectedIndex, 0)
        XCTAssertEqual(after.scrollEpoch, 8)
    }
}
