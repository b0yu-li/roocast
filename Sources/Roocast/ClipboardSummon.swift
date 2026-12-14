import Foundation

/// AC10–AC11. Opening the clipboard panel always lands on the newest row,
/// and bumps `scrollEpoch` even when the index was already 0 so the list
/// cannot keep a stale scroll offset or a stale highlight.
struct ClipboardSummon: Equatable {
    var query: String
    var selectedIndex: Int
    var scrollEpoch: Int

    static func apply(_ state: ClipboardSummon) -> ClipboardSummon {
        ClipboardSummon(query: "", selectedIndex: 0, scrollEpoch: state.scrollEpoch + 1)
    }
}
