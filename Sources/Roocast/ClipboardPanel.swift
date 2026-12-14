import SwiftUI
import AppKit

final class ClipboardPanel: FloatingPanel {
    let menuModel = ClipboardActionsModel()
    let queryModel = ClipboardQueryModel()
    private let store: ClipboardStore
    private let navigationState: NavigationState

    init(store: ClipboardStore, navigationState: NavigationState, onPaste: @escaping (ClipboardItem) -> Void) {
        self.store = store
        self.navigationState = navigationState
        super.init(
            size: NSSize(width: ClipboardLayout.width, height: ClipboardLayout.height),
            willShowNotification: .clipboardWillShow,
            logPrefix: "clipboard "
        )

        installHostingController(
            ClipboardView(
                store: store,
                queryModel: queryModel,
                menuModel: menuModel,
                navigationState: navigationState,
                onPaste: onPaste,
                onDismiss: { [weak self] in
                    self?.hide(restoreFocus: false)
                }
            )
        )
        // ⌘K toggles the actions menu — deletes are menu-only, no chords.
        onCommandK = { [weak self] in
            self?.menuModel.toggle()
        }
        // While the menu (or its confirm) is up, keys route to the menu.
        onMenuKey = { [weak self] keyCode in
            guard let self else { return false }
            return self.menuModel.handleKey(keyCode)
        }
    }

    func show() {
        // Apply before the panel is ordered in. The hidden SwiftUI view can miss
        // `clipboardWillShow`, and a remembered index is no longer the newest row.
        let next = ClipboardSummon.apply(
            ClipboardSummon(
                query: queryModel.text,
                selectedIndex: navigationState.selectedIndex,
                scrollEpoch: navigationState.scrollEpoch
            )
        )
        queryModel.text = next.query
        navigationState.selectedIndex = next.selectedIndex
        navigationState.scrollEpoch = next.scrollEpoch
        navigationState.updateBounds(itemCount: store.items.count)
        menuModel.close()
        super.show(afterBecomeKey: { [weak self] in
            self?.focusSearchField()
        })
    }

    override func hide(restoreFocus: Bool) {
        // Drop large preview bitmaps; row tiles stay warm for the next open.
        ClipboardImageThumbnail.purgePreviews()
        super.hide(restoreFocus: restoreFocus)
    }

    private func focusSearchField() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let field = Self.findCustomTextField(in: self.contentView) {
                self.makeFirstResponder(field)
            }
        }
    }

    private static func findCustomTextField(in view: NSView?) -> CustomTextField? {
        guard let view else { return nil }
        if let field = view as? CustomTextField { return field }
        for sub in view.subviews {
            if let found = findCustomTextField(in: sub) { return found }
        }
        return nil
    }
}
