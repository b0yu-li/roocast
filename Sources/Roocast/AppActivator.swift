import AppKit
import ApplicationServices

/// Activates an already-running app and restores its minimized/hidden windows.
///
/// One regular process (Notes, Cursor, Firefox) comes back with unhide +
/// `activateAllWindows`. Apps whose UI lives in a nested regular process
/// (WeChatAppEx inside WeChat.app) need every regular process in that bundle,
/// not `runningApplications.first` for the bundle id. Prohibited helpers cannot
/// be activated.
///
/// `activateAllWindows` does not send the Dock reopen event. When Accessibility
/// can read the targets and every one of them has zero windows, we
/// `openApplication` once so the app gets `kAEReopenApplication`. That call
/// does not unminimize on Sonoma+, so minimized windows are still raised
/// through Accessibility. A failed window read does not reopen.
///
/// Unhide is not visible to the target until the next main run-loop turn, so
/// activate, the window census, and reopen run on that turn.
///
/// Every step is logged to `~/Library/Logs/Roocast/focus.log`.
@MainActor
enum AppActivator {

    /// If a regular process for `appPath` is already running, activate + restore
    /// its windows. Otherwise fire-and-forget `openApplication` (Tinycast-style —
    /// do not wait for launch completion; caller already dismissed the panel).
    static func activateOrLaunch(
        appPath: String,
        allowsRunningApplicationSubstitution: Bool = false
    ) {
        let bundleID = Bundle(url: URL(fileURLWithPath: appPath))?.bundleIdentifier
        log("activateOrLaunch path=\(appPath) bundleID=\(bundleID ?? "nil")")

        let processes = snapshots(of: NSWorkspace.shared.runningApplications)
        let selection = AppRestorePlan.selection(appPath: appPath, processes: processes)
        logCandidates(
            appPath: appPath,
            bundleID: bundleID,
            processes: processes,
            selected: Set(selection.activatePIDs)
        )

        guard !selection.activatePIDs.isEmpty else {
            log("no running instance — fire-and-forget openApplication")
            openApplication(
                appPath: appPath,
                allowsRunningApplicationSubstitution: allowsRunningApplicationSubstitution
            )
            return
        }

        unhide(selection.unhidePIDs)
        let pids = selection.activatePIDs
        // Next main-run-loop turn: unhide is not observable until then.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                finishRestore(
                    appPath: appPath,
                    activatePIDs: pids,
                    allowsRunningApplicationSubstitution: allowsRunningApplicationSubstitution,
                    reopenWhenWindowless: true
                )
            }
        }
    }

    /// Activate a specific running app (Firefox profile pin) plus regular apps
    /// nested inside its bundle. Other main-bundle instances are left alone.
    static func restore(_ app: NSRunningApplication) {
        let path = app.bundleURL?.path ?? ""
        let name = app.localizedName ?? "?"
        log(
            "restore \(name) pid=\(app.processIdentifier) path=\(path.isEmpty ? "nil" : path) hidden=\(app.isHidden) active=\(app.isActive) policy=\(policy(of: app).logLabel)"
        )

        var processes = snapshots(of: NSWorkspace.shared.runningApplications)
        if !processes.contains(where: { $0.pid == app.processIdentifier }) {
            processes.append(snapshot(app))
        }

        let selection = AppRestorePlan.selection(
            appPath: path,
            processes: processes,
            mainPID: app.processIdentifier
        )
        logCandidates(
            appPath: path,
            bundleID: app.bundleIdentifier,
            processes: processes,
            selected: Set(selection.activatePIDs)
        )

        guard !selection.activatePIDs.isEmpty else {
            log("\(name): no regular target — single-process activate")
            if app.isHidden {
                unhide([app.processIdentifier])
            }
            let pid = app.processIdentifier
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    finishRestore(
                        appPath: path,
                        activatePIDs: [pid],
                        allowsRunningApplicationSubstitution: false,
                        reopenWhenWindowless: false
                    )
                }
            }
            return
        }

        unhide(selection.unhidePIDs)
        let pids = selection.activatePIDs
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                finishRestore(
                    appPath: path,
                    activatePIDs: pids,
                    allowsRunningApplicationSubstitution: false,
                    reopenWhenWindowless: false
                )
            }
        }
    }

    /// `reopenWhenWindowless` is for the launcher row. A Firefox profile pin
    /// must not `open` the bundle: that drops `-profile` and can raise the
    /// other instance.
    private static func finishRestore(
        appPath: String,
        activatePIDs: [Int32],
        allowsRunningApplicationSubstitution: Bool,
        reopenWhenWindowless: Bool
    ) {
        for pid in activatePIDs {
            guard let app = NSRunningApplication(processIdentifier: pid) else {
                log("activate pid=\(pid) missing")
                continue
            }
            let name = app.localizedName ?? "?"
            let ok = app.activate(from: .current, options: [.activateAllWindows])
            log(
                "activate \(name) pid=\(pid) ok=\(ok) hidden=\(app.isHidden) active=\(app.isActive) policy=\(policy(of: app).logLabel)"
            )
        }

        var censusByPID: [Int32: AppRestorePlan.Census] = [:]
        for pid in activatePIDs {
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
            censusByPID[pid] = readCensus(pid: pid, name: name)
        }

        let followUp = AppRestorePlan.followUp(
            activatePIDs: activatePIDs,
            censusByPID: censusByPID
        )
        for pid in followUp.unminimizePIDs {
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
            raiseMinimizedWindows(pid: pid, name: name)
        }

        let reopen = followUp.reopen && reopenWhenWindowless && !appPath.isEmpty
        log(
            "followUp unminimize=\(followUp.unminimizePIDs) reopen=\(reopen)"
        )
        guard reopen else { return }
        log("reopen openApplication path=\(appPath)")
        openApplication(
            appPath: appPath,
            allowsRunningApplicationSubstitution: allowsRunningApplicationSubstitution
        )
    }

    private static func unhide(_ pids: [Int32]) {
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid) else {
                log("unhide pid=\(pid) missing")
                continue
            }
            let name = app.localizedName ?? "?"
            let ok = app.unhide()
            log(
                "unhide \(name) pid=\(pid) ok=\(ok) hidden=\(app.isHidden) policy=\(policy(of: app).logLabel)"
            )
        }
    }

    private static func openApplication(
        appPath: String,
        allowsRunningApplicationSubstitution: Bool
    ) {
        let url = URL(fileURLWithPath: appPath)
        let config = NSWorkspace.OpenConfiguration()
        config.allowsRunningApplicationSubstitution = allowsRunningApplicationSubstitution
        // No completion handler: LaunchHandoffPlan.awaitsLaunchCompletion == false.
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    private static func snapshots(of apps: [NSRunningApplication]) -> [AppRestorePlan.Process] {
        apps.map(snapshot)
    }

    private static func snapshot(_ app: NSRunningApplication) -> AppRestorePlan.Process {
        AppRestorePlan.Process(
            pid: app.processIdentifier,
            bundleIdentifier: app.bundleIdentifier,
            bundlePath: app.bundleURL?.path,
            activationPolicy: policy(of: app),
            isHidden: app.isHidden,
            isTerminated: app.isTerminated
        )
    }

    private static func policy(of app: NSRunningApplication) -> AppRestorePlan.Policy {
        switch app.activationPolicy {
        case .regular: return .regular
        case .accessory: return .accessory
        case .prohibited: return .prohibited
        @unknown default: return .prohibited
        }
    }

    /// Log in-bundle processes and same-bundle-id processes so a missed
    /// WeChatAppEx (policy and hidden) is visible in focus.log.
    private static func logCandidates(
        appPath: String,
        bundleID: String?,
        processes: [AppRestorePlan.Process],
        selected: Set<Int32>
    ) {
        let app = appPath.hasSuffix("/") && appPath.count > 1
            ? String(appPath.dropLast())
            : appPath
        guard !app.isEmpty else { return }
        for process in processes where !process.isTerminated {
            let bundle = process.bundlePath.map { path -> String in
                path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
            }
            let inApp = bundle == app || (bundle?.hasPrefix(app + "/") ?? false)
            let sameID = bundleID != nil && process.bundleIdentifier == bundleID
            guard inApp || sameID else { continue }
            log(
                "candidate pid=\(process.pid) bundleID=\(process.bundleIdentifier ?? "nil") path=\(process.bundlePath ?? "nil") policy=\(process.activationPolicy.logLabel) hidden=\(process.isHidden) selected=\(selected.contains(process.pid))"
            )
        }
    }

    /// AX window census. Does not raise; minimized windows are raised only
    /// for pids `AppRestorePlan.followUp` selects.
    private static func readCensus(pid: pid_t, name: String) -> AppRestorePlan.Census {
        guard FocusRestorer.isTrusted() else {
            log("\(name) pid=\(pid): accessibility untrusted — cannot read windows")
            return AppRestorePlan.Census(readSucceeded: false, windowCount: 0, minimizedCount: 0)
        }

        guard let windows = axWindows(pid: pid, name: name) else {
            return AppRestorePlan.Census(readSucceeded: false, windowCount: 0, minimizedCount: 0)
        }

        var minimized = 0
        for window in windows where isMinimized(window) {
            minimized += 1
        }
        log("\(name) pid=\(pid): windows total=\(windows.count) minimized=\(minimized) read=ok")
        return AppRestorePlan.Census(
            readSucceeded: true,
            windowCount: windows.count,
            minimizedCount: minimized
        )
    }

    private static func raiseMinimizedWindows(pid: pid_t, name: String) {
        guard FocusRestorer.isTrusted() else {
            log("\(name) pid=\(pid): accessibility untrusted — cannot unminimize windows")
            return
        }
        guard let windows = axWindows(pid: pid, name: name) else { return }

        var restored = 0
        for window in windows where isMinimized(window) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            restored += 1
        }
        log("\(name) pid=\(pid): unminimized=\(restored)")
    }

    private static func axWindows(pid: pid_t, name: String) -> [AXUIElement]? {
        let appElement = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
                == .success,
              let windows = value as? [AXUIElement]
        else {
            log("\(name) pid=\(pid): could not read AX windows")
            return nil
        }
        return windows
    }

    private static func isMinimized(_ window: AXUIElement) -> Bool {
        var minimizedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            window, kAXMinimizedAttribute as CFString, &minimizedRef
        ) == .success else { return false }
        return (minimizedRef as? Bool) == true
    }

    private static func log(_ message: String) {
        FocusRestorer.log(message)
    }
}
