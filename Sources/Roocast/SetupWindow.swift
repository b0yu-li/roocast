import AppKit
import SwiftUI

enum SetupMode: Equatable {
    case onboarding
    case settings
}

enum SetupFailure {
    static func hotKeyInUse(_ hotKey: LauncherHotKey) -> String {
        switch hotKey {
        case .commandSpace:
            return "Couldn’t register ⌘Space. Spotlight may still be using it — log out once, then try again. Or choose ⌥Space."
        case .optionSpace:
            return "Couldn’t register ⌥Space. Another app is using that shortcut."
        }
    }

    static let loginItem = "Couldn’t change open at login. Check System Settings → General → Login Items."
}

/// Shared setup form. Onboarding applies on Continue. Settings applies as the controls change.
struct SetupView: View {
    let mode: SetupMode
    @State var hotKey: LauncherHotKey
    @State var openAtLogin: Bool
    @State var timeExpanderEnabled: Bool
    @State var timeExpanderFormat: TimeExpanderFormat
    /// `(hotKey, openAtLogin, finishOnboarding) -> error message`
    let onApply: (LauncherHotKey, Bool, Bool) -> String?
    let onTimeExpanderChange: (Bool, TimeExpanderFormat) -> Void
    let onFinished: () -> Void
    let onCancel: () -> Void

    @State private var errorMessage: String?
    @FocusState private var keyboardActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let subtitle = SetupChrome.subtitle(for: mode) {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(LauncherHotKey.allCases, id: \.self) { choice in
                    shortcutRow(choice)
                }
            }

            switchRow(title: SetupChrome.openAtLoginTitle, isOn: openAtLoginBinding)

            if TimeExpanderSettings.showsToggle(mode: mode) {
                switchRow(title: SetupChrome.timeExpanderTitle, isOn: timeExpanderEnabledBinding)

                if TimeExpanderSettings.showsFormatPicker(enabled: timeExpanderEnabled) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(TimeExpanderFormat.allCases, id: \.self) { choice in
                            formatRow(choice)
                        }
                    }
                    .padding(.leading, 2)
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let primaryTitle = SetupChrome.primaryButtonTitle(for: mode) {
                HStack {
                    Spacer()
                    Button(primaryTitle) {
                        submit()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 420)
        // Keep keyboard control without painting a focus ring around the whole form.
        .focusable()
        .focusEffectDisabled()
        .focused($keyboardActive)
        .onAppear { keyboardActive = true }
        .onKeyPress(.upArrow) {
            move(-1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            move(1)
            return .handled
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
        .onKeyPress(.return) {
            finishFromKeyboard()
            return .handled
        }
    }

    private func switchRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortcutRow(_ choice: LauncherHotKey) -> some View {
        let selected = hotKey == choice
        return Button {
            select(choice)
        } label: {
            HStack(spacing: 8) {
                radioMark(selected: selected)
                Text(choice.title)
                    .font(.system(size: 13))
                if SetupChrome.showsShortcutDetail {
                    Text(choice.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func formatRow(_ choice: TimeExpanderFormat) -> some View {
        let selected = timeExpanderFormat == choice
        return Button {
            selectFormat(choice)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                radioMark(selected: selected)
                Text(choice.title)
                    .font(.system(size: 13))
                Text(choice.example())
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("\(choice.title), \(choice.example())")
    }

    private func radioMark(selected: Bool) -> some View {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
            .font(.system(size: 13))
            .foregroundStyle(selected ? Color.accentColor : .secondary)
            .frame(width: 16, alignment: .center)
    }

    private var timeExpanderEnabledBinding: Binding<Bool> {
        Binding(
            get: { timeExpanderEnabled },
            set: { newValue in
                timeExpanderEnabled = newValue
                onTimeExpanderChange(newValue, timeExpanderFormat)
            }
        )
    }

    private func selectFormat(_ next: TimeExpanderFormat) {
        guard next != timeExpanderFormat else { return }
        timeExpanderFormat = next
        onTimeExpanderChange(timeExpanderEnabled, next)
    }

    private var openAtLoginBinding: Binding<Bool> {
        Binding(
            get: { openAtLogin },
            set: { newValue in
                let previous = openAtLogin
                openAtLogin = newValue
                guard mode == .settings else { return }
                if let message = onApply(hotKey, newValue, false) {
                    openAtLogin = previous
                    errorMessage = message
                } else {
                    errorMessage = nil
                }
            }
        )
    }

    private func select(_ next: LauncherHotKey) {
        guard next != hotKey else { return }
        let previous = hotKey
        hotKey = next
        guard mode == .settings else { return }
        if let message = onApply(next, openAtLogin, false) {
            hotKey = previous
            errorMessage = message
        } else {
            errorMessage = nil
        }
    }

    private func move(_ delta: Int) {
        select(SetupChrome.movedHotKey(hotKey, delta: delta))
    }

    private func finishFromKeyboard() {
        guard SetupChrome.returnFinishes(mode: mode) else { return }
        if mode == .onboarding {
            submit()
        } else {
            onFinished()
        }
    }

    private func submit() {
        if let message = onApply(hotKey, openAtLogin, true) {
            errorMessage = message
            return
        }
        errorMessage = nil
        onFinished()
    }
}

@MainActor
final class SetupWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var hosting: NSHostingController<SetupView>?

    func show(
        mode: SetupMode,
        hotKey: LauncherHotKey,
        openAtLogin: Bool,
        timeExpanderEnabled: Bool,
        timeExpanderFormat: TimeExpanderFormat,
        onApply: @escaping (LauncherHotKey, Bool, Bool) -> String?,
        onTimeExpanderChange: @escaping (Bool, TimeExpanderFormat) -> Void,
        onFinished: @escaping () -> Void
    ) {
        if let existing = window {
            existing.delegate = nil
            self.window = nil
            existing.close()
        }
        let root = SetupView(
            mode: mode,
            hotKey: hotKey,
            openAtLogin: openAtLogin,
            timeExpanderEnabled: timeExpanderEnabled,
            timeExpanderFormat: timeExpanderFormat,
            onApply: onApply,
            onTimeExpanderChange: { [weak self] enabled, format in
                onTimeExpanderChange(enabled, format)
                DispatchQueue.main.async {
                    self?.fitWindow()
                }
            },
            onFinished: { [weak self] in
                self?.close()
                onFinished()
            },
            onCancel: { [weak self] in
                self?.close()
            }
        )
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.title = SetupChrome.windowTitle(for: mode)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        self.hosting = hosting
        self.window = window
        fitWindow()
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        hosting = nil
    }

    private func fitWindow() {
        guard let window, let hosting else { return }
        hosting.view.layoutSubtreeIfNeeded()
        let fitted = hosting.view.fittingSize
        if fitted.height > 1 {
            window.setContentSize(NSSize(width: 420, height: fitted.height))
        }
    }
}
