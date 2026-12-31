import Foundation

/// Copy rules for a calculator lead row.
enum CalculatorCopy {
    struct ReturnPlan: Equatable, Sendable {
        let pasteboardText: String
        let dismissesLauncher: Bool
    }

    nonisolated static func pasteboardText(for item: AppItem) -> String? {
        if case .calculator(let copyText) = item.kind {
            return copyText
        }
        return nil
    }

    nonisolated static func footerTitle(for item: AppItem?) -> String {
        guard let item, pasteboardText(for: item) != nil else { return "Open" }
        return "Copy"
    }

    nonisolated static func returnPlan(for item: AppItem) -> ReturnPlan? {
        guard let text = pasteboardText(for: item) else { return nil }
        return ReturnPlan(pasteboardText: text, dismissesLauncher: true)
    }
}
