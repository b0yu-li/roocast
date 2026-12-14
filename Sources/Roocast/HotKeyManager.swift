import Carbon
import AppKit

/// Carbon hotkey IDs registered by `HotKeyManager`.
enum HotKeyID: UInt32 {
    case launcher = 1
    case clipboard = 2
}

/// Launcher summon chord. Clipboard stays ⌘Esc.
enum LauncherHotKey: String, Codable, Equatable, CaseIterable {
    case commandSpace
    case optionSpace

    var carbonKeyCode: UInt32 { UInt32(kVK_Space) }

    var carbonModifiers: UInt32 {
        switch self {
        case .commandSpace: UInt32(cmdKey)
        case .optionSpace: UInt32(optionKey)
        }
    }

    var title: String {
        switch self {
        case .commandSpace: "⌘ Space"
        case .optionSpace: "⌥ Space"
        }
    }

    var detail: String {
        switch self {
        case .commandSpace: "Replace Spotlight"
        case .optionSpace: "Keep Spotlight on ⌘ Space"
        }
    }
}

// Global event handler for hotkeys (cannot be a closure due to C function pointer requirement)
private func hotKeyEventHandler(_: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event = event else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    GetEventParameter(
        event,
        EventParamType(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )

    switch HotKeyID(rawValue: hotKeyID.id) {
    case .launcher:
        HotKeyManager.activeManager?.onLauncherToggle()
    case .clipboard:
        HotKeyManager.activeManager?.onClipboardToggle()
    case .none:
        break
    }

    return noErr
}

/// Registers global Carbon hotkeys: the launcher chord and ⌘Esc (clipboard).
final class HotKeyManager {
    private var launcherHotKeyRef: EventHotKeyRef?
    private var clipboardHotKeyRef: EventHotKeyRef?
    private(set) var launcherHotKey: LauncherHotKey
    let onLauncherToggle: () -> Void
    let onClipboardToggle: () -> Void
    static var activeManager: HotKeyManager?

    private static let signature = OSType(0x524F4F54) // "ROOT"

    init(
        launcherHotKey: LauncherHotKey,
        onLauncherToggle: @escaping () -> Void,
        onClipboardToggle: @escaping () -> Void
    ) {
        self.launcherHotKey = launcherHotKey
        self.onLauncherToggle = onLauncherToggle
        self.onClipboardToggle = onClipboardToggle
        HotKeyManager.activeManager = self
        installHandlerIfNeeded()
        registerClipboardHotKey()
        _ = registerLauncherHotKey(launcherHotKey)
    }

    deinit {
        unregisterHotKeys()
        HotKeyManager.activeManager = nil
    }

    /// Swap the launcher chord. On failure the previous chord stays registered.
    @discardableResult
    func setLauncherHotKey(_ chord: LauncherHotKey) -> OSStatus {
        let previous = launcherHotKey
        unregisterLauncher()
        let status = registerLauncherHotKey(chord)
        if status != noErr {
            _ = registerLauncherHotKey(previous)
            FocusRestorer.log("hotkey: register \(chord.rawValue) failed status=\(status); restored \(previous.rawValue)")
            return status
        }
        launcherHotKey = chord
        FocusRestorer.log("hotkey: launcher=\(chord.rawValue)")
        return noErr
    }

    private static var didInstallHandler = false

    private func installHandlerIfNeeded() {
        guard !Self.didInstallHandler else { return }
        var eventType = EventTypeSpec()
        eventType.eventClass = OSType(kEventClassKeyboard)
        eventType.eventKind = UInt32(kEventHotKeyPressed)
        InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventHandler,
            1,
            [eventType],
            nil,
            nil
        )
        Self.didInstallHandler = true
    }

    @discardableResult
    private func registerLauncherHotKey(_ chord: LauncherHotKey) -> OSStatus {
        unregisterLauncher()
        var launcherID = EventHotKeyID()
        launcherID.signature = Self.signature
        launcherID.id = HotKeyID.launcher.rawValue
        let status = RegisterEventHotKey(
            chord.carbonKeyCode,
            chord.carbonModifiers,
            launcherID,
            GetApplicationEventTarget(),
            0,
            &launcherHotKeyRef
        )
        if status != noErr {
            launcherHotKeyRef = nil
        }
        return status
    }

    private func registerClipboardHotKey() {
        var clipboardID = EventHotKeyID()
        clipboardID.signature = Self.signature
        clipboardID.id = HotKeyID.clipboard.rawValue
        // ⌘Esc — Carbon claims the combo while Roocast runs.
        let status = RegisterEventHotKey(
            UInt32(kVK_Escape),
            UInt32(cmdKey),
            clipboardID,
            GetApplicationEventTarget(),
            0,
            &clipboardHotKeyRef
        )
        if status != noErr {
            clipboardHotKeyRef = nil
            FocusRestorer.log("hotkey: clipboard ⌘Esc failed status=\(status)")
        }
    }

    private func unregisterLauncher() {
        if let ref = launcherHotKeyRef {
            UnregisterEventHotKey(ref)
            launcherHotKeyRef = nil
        }
    }

    private func unregisterHotKeys() {
        unregisterLauncher()
        if let ref = clipboardHotKeyRef {
            UnregisterEventHotKey(ref)
            clipboardHotKeyRef = nil
        }
    }
}
