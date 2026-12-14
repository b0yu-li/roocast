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
    /// `(hotKey, openAtLogin, finishOnboarding) -> error message`
    let onApply: (LauncherHotKey, Bool, Bool) -> String?
    let onFinished: () -> Void
    let onCancel: () -> Void

    @State private var errorMessage: String?
    @FocusState private var keyboardActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(mode == .onboarding ? "Set up Roocast" : "Settings")
                    .font(.system(size: 18, weight: .semibold))
                Text(mode == .onboarding
                    ? "Choose a shortcut. ⌘Space turns Spotlight’s shortcut off."
                    : "Changes apply immediately.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 6) {
                ForEach(LauncherHotKey.allCases, id: \.self) { choice in
                    shortcutRow(choice)
                }
            }

            Toggle(isOn: openAtLoginBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open at login")
                        .font(.system(size: 13, weight: .medium))
                    Text("Roocast stays hidden until you press the shortcut.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(mode == .onboarding ? "Continue" : "Done") {
                    if mode == .onboarding {
                        submit()
                    } else {
                        onFinished()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 420)
        .focusable()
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
    }

    private func shortcutRow(_ choice: LauncherHotKey) -> some View {
        let selected = hotKey == choice
        return Button {
            select(choice)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.title)
                        .font(.system(size: 13, weight: .medium))
                    Text(choice.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04))
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
        let all = Array(LauncherHotKey.allCases)
        guard let index = all.firstIndex(of: hotKey) else { return }
        let nextIndex = min(max(0, index + delta), all.count - 1)
        select(all[nextIndex])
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

    func show(
        mode: SetupMode,
        hotKey: LauncherHotKey,
        openAtLogin: Bool,
        onApply: @escaping (LauncherHotKey, Bool, Bool) -> String?,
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
            onApply: onApply,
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
        window.title = mode == .onboarding ? "Set up Roocast" : "Settings"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        hosting.view.layoutSubtreeIfNeeded()
        let fitted = hosting.view.fittingSize
        if fitted.height > 1 {
            window.setContentSize(NSSize(width: 420, height: fitted.height))
        }
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}
