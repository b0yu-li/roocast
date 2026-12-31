import SwiftUI
import AppKit

@main
struct Roocast {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // No Dock icon
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: LauncherPanel?
    private var clipboardPanel: ClipboardPanel?
    private var countdownIsland: CountdownIslandPanel?
    private var hotKeyManager: HotKeyManager?
    private var textExpander: TextExpander?
    private var appToggleMonitor: AppToggleMonitor?
    private var navigationState = NavigationState()
    private var clipboardNavigationState = NavigationState()
    private let clipboardStore = ClipboardStore()
    private let preferencesStore = LauncherPreferencesStore()
    private var setupWindow: SetupWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupPanel()
        setupClipboardPanel()
        setupHotKey()
        if preferencesStore.preferences.onboardingCompleted {
            reconcileLoginItem()
        }
        clipboardStore.startMonitoring()
        reconcileTextExpander()
        let toggles = AppToggleMonitor()
        toggles.start()
        appToggleMonitor = toggles
        presentStartupSurface()
    }

    func applicationWillTerminate(_ notification: Notification) {
        countdownIsland?.cancel()
        countdownIsland = nil
        appToggleMonitor?.stop()
        appToggleMonitor = nil
        textExpander?.stop()
        textExpander = nil
        clipboardStore.stopMonitoring()
    }

    private func presentStartupSurface() {
        let login = LoginLaunch.isCurrentProcess()
        let surface = StartupPresentation.surface(
            isLoginLaunch: login,
            onboardingCompleted: preferencesStore.preferences.onboardingCompleted
        )
        FocusRestorer.log(
            "launch: surface=\(surface) onboarded=\(preferencesStore.preferences.onboardingCompleted)"
        )
        switch surface {
        case .hidden:
            break
        case .onboarding:
            showSetup(mode: .onboarding)
        case .launcher:
            panel?.show()
        }
    }

    private func reconcileLoginItem() {
        do {
            try LoginItemController.setEnabled(preferencesStore.preferences.openAtLogin)
        } catch {
            FocusRestorer.log("login-item: reconcile \(error.localizedDescription)")
        }
    }

    private func showSetup(mode: SetupMode) {
        let controller = setupWindow ?? SetupWindowController()
        setupWindow = controller
        let prefs = preferencesStore.preferences
        let openAtLogin = mode == .onboarding ? true : LoginItemController.isOn
        controller.show(
            mode: mode,
            hotKey: prefs.launcherHotKey,
            openAtLogin: openAtLogin,
            timeExpanderEnabled: prefs.timeExpanderEnabled,
            timeExpanderFormat: prefs.timeExpanderFormat,
            onApply: { [weak self] hotKey, openAtLogin, finishOnboarding in
                self?.applySetup(
                    hotKey: hotKey,
                    openAtLogin: openAtLogin,
                    finishOnboarding: finishOnboarding
                ) ?? SetupFailure.loginItem
            },
            onTimeExpanderChange: { [weak self] enabled, format in
                self?.applyTimeExpander(enabled: enabled, format: format)
            },
            onFinished: { [weak self] in
                guard mode == .onboarding else { return }
                self?.panel?.show()
            }
        )
    }

    /// Applies the shortcut and login item together. A failure puts both back.
    private func applySetup(
        hotKey: LauncherHotKey,
        openAtLogin: Bool,
        finishOnboarding: Bool
    ) -> String? {
        guard let hotKeyManager else { return "Roocast isn’t ready yet." }
        let previousHotKey = hotKeyManager.launcherHotKey
        let spotlightBefore = SpotlightShortcutStore.readShowSpotlight()
        SpotlightShortcutStore.writeShowSpotlight(
            SpotlightShortcutPlan.applying(hotKey, to: spotlightBefore)
        )
        let status = hotKeyManager.setLauncherHotKey(hotKey)
        if status != noErr {
            restoreSpotlight(spotlightBefore)
            return SetupFailure.hotKeyInUse(hotKey)
        }
        do {
            try LoginItemController.setEnabled(openAtLogin)
        } catch {
            _ = hotKeyManager.setLauncherHotKey(previousHotKey)
            restoreSpotlight(spotlightBefore)
            FocusRestorer.log("login-item: \(error.localizedDescription)")
            return SetupFailure.loginItem
        }
        let completed = finishOnboarding || preferencesStore.preferences.onboardingCompleted
        preferencesStore.save(
            hotKey: hotKey,
            openAtLogin: openAtLogin,
            onboardingCompleted: completed
        )
        return nil
    }

    private func applyTimeExpander(enabled: Bool, format: TimeExpanderFormat) {
        preferencesStore.saveTimeExpander(enabled: enabled, format: format)
        reconcileTextExpander()
    }

    /// Start the expander tap only while `$time` is on. Off tears the listener down.
    private func reconcileTextExpander() {
        let prefs = preferencesStore.preferences
        guard TimeExpanderSettings.shouldListen(enabled: prefs.timeExpanderEnabled) else {
            textExpander?.stop()
            textExpander = nil
            return
        }
        let expander = textExpander ?? TextExpander()
        expander.format = prefs.timeExpanderFormat
        expander.start()
        textExpander = expander
    }

    private func restoreSpotlight(_ snapshot: SymbolicHotKey?) {
        if let snapshot {
            SpotlightShortcutStore.writeShowSpotlight(snapshot)
        } else {
            SpotlightShortcutStore.removeShowSpotlight()
        }
    }

    private func openSettings() {
        panel?.hide(restoreFocus: false)
        clipboardPanel?.hide(restoreFocus: false)
        showSetup(mode: .settings)
    }

    private func setupPanel() {
        let panel = LauncherPanel(navigationState: navigationState)
        panel.onCountdown = { [weak self] seconds in
            self?.startCountdown(seconds: seconds)
        }
        panel.onCommandComma = { [weak self] in
            self?.openSettings()
        }
        wireNavigation(panel, state: navigationState, enterNotification: .launchSelectedApp)
        self.panel = panel
    }

    private func startCountdown(seconds: Int) {
        let island = countdownIsland ?? CountdownIslandPanel()
        countdownIsland = island
        island.start(seconds: seconds)
    }

    private func setupClipboardPanel() {
        let clipboardPanel = ClipboardPanel(
            store: clipboardStore,
            navigationState: clipboardNavigationState,
            onPaste: { [weak self] item in
                self?.pasteClipboardItem(item)
            }
        )
        clipboardPanel.onCommandComma = { [weak self] in
            self?.openSettings()
        }
        wireNavigation(
            clipboardPanel,
            state: clipboardNavigationState,
            enterNotification: .pasteSelectedClipboardItem
        )
        self.clipboardPanel = clipboardPanel
    }

    private func wireNavigation(
        _ panel: FloatingPanel,
        state: NavigationState,
        enterNotification: Notification.Name
    ) {
        panel.onArrowUp = { [weak state] in
            state?.moveUp()
        }
        panel.onArrowDown = { [weak state] in
            state?.moveDown()
        }
        panel.onEnter = {
            NotificationCenter.default.post(name: enterNotification, object: nil)
        }
    }

    private func setupHotKey() {
        // Carbon hotkey callbacks may arrive off the main actor — hop explicitly.
        // Register the saved chord now. Spotlight and the login item wait for Continue.
        hotKeyManager = HotKeyManager(
            launcherHotKey: preferencesStore.preferences.launcherHotKey,
            onLauncherToggle: { [weak self] in
                Task { @MainActor in
                    self?.togglePanel()
                }
            },
            onClipboardToggle: { [weak self] in
                Task { @MainActor in
                    self?.toggleClipboardPanel()
                }
            }
        )
    }

    private func togglePanel() {
        guard let panel else { return }
        if clipboardPanel?.isVisible == true {
            clipboardPanel?.hide(restoreFocus: false)
        }
        if panel.isVisible {
            panel.hide(restoreFocus: true)
        } else {
            panel.show()
        }
    }

    private func toggleClipboardPanel() {
        guard let clipboardPanel else { return }
        if panel?.isVisible == true {
            panel?.hide(restoreFocus: false)
        }
        if clipboardPanel.isVisible {
            clipboardPanel.hide(restoreFocus: true)
        } else {
            FocusRestorer.log("clipboard: ⌘Esc toggle → show")
            clipboardPanel.show()
        }
    }

    private func pasteClipboardItem(_ item: ClipboardItem) {
        FocusRestorer.log(
            "clipboard: paste selected kind=\(item.kind.rawValue) len=\(item.text.count)"
        )
        // At most one Accessibility sheet per process — never on every Enter.
        _ = FocusRestorer.ensureTrusted(prompt: true)
        clipboardStore.copyToPasteboard(item)
        let target = clipboardPanel?.hideForPaste()
        // Target needs a moment to become key before synthetic ⌘V lands.
        let delay: TimeInterval = target == nil ? 0.2 : 0.15
        ClipboardPaster.pasteCommandV(after: delay)
    }
}

extension Notification.Name {
    static let launchSelectedApp = Notification.Name("launchSelectedApp")
    static let launcherWillShow = Notification.Name("launcherWillShow")
    static let pasteSelectedClipboardItem = Notification.Name("pasteSelectedClipboardItem")
    static let clipboardWillShow = Notification.Name("clipboardWillShow")
}
