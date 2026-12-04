import Foundation

/// Which already-running processes to unhide, activate, and unminimize, and
/// whether a Dock-style reopen is still needed.
///
/// Notes, Cursor, and Firefox keep their windows in one regular process, so
/// unhide + activate is enough. WeChat 4's UI is a second regular app nested
/// inside the bundle (`WeChatAppEx`); a prohibited helper must not be the
/// process we activate. `activateAllWindows` does not send the Dock reopen
/// event, so a target whose windows are gone gets one `openApplication`.
enum AppRestorePlan: Equatable {

    struct Process: Equatable {
        var pid: Int32
        var bundleIdentifier: String?
        var bundlePath: String?
        var activationPolicy: Policy
        var isHidden: Bool
        var isTerminated: Bool
    }

    enum Policy: Equatable {
        case regular
        case accessory
        case prohibited

        var logLabel: String {
            switch self {
            case .regular: return "regular"
            case .accessory: return "accessory"
            case .prohibited: return "prohibited"
            }
        }
    }

    /// Accessibility window list for one process, read after unhide has settled.
    struct Census: Equatable {
        var readSucceeded: Bool
        var windowCount: Int
        var minimizedCount: Int
    }

    /// Work that can be decided before the next run-loop turn.
    struct Selection: Equatable {
        /// Hidden regular targets. Unhide these before yielding.
        var unhidePIDs: [Int32]
        /// Regular targets. Activate these on the next main-run-loop turn.
        var activatePIDs: [Int32]
    }

    /// Work that depends on the window census.
    struct FollowUp: Equatable {
        /// Targets with at least one Dock-minimized window.
        var unminimizePIDs: [Int32]
        /// Every target's window list was read, and the total was zero.
        var reopen: Bool
    }

    /// Regular, live processes for `appPath`.
    ///
    /// Exact bundle path matches come first (the app the user chose), then
    /// regular apps nested inside that bundle (WeChatAppEx). Prohibited and
    /// accessory helpers are skipped. When `mainPID` is set, other processes
    /// that share the exact app path are skipped so a Firefox profile pin
    /// does not activate a second profile. Nested regular apps are still included.
    nonisolated static func selection(
        appPath: String,
        processes: [Process],
        mainPID: Int32? = nil
    ) -> Selection {
        let app = stripTrailingSlash(appPath)
        guard !app.isEmpty else {
            return Selection(unhidePIDs: [], activatePIDs: [])
        }

        var exact: [Process] = []
        var nested: [Process] = []
        for process in processes {
            guard !process.isTerminated, process.activationPolicy == .regular else { continue }
            guard let bundlePath = process.bundlePath else { continue }
            let bundle = stripTrailingSlash(bundlePath)
            if bundle == app {
                if let mainPID, process.pid != mainPID { continue }
                exact.append(process)
            } else if bundle.hasPrefix(app + "/") {
                nested.append(process)
            }
        }

        exact.sort { $0.pid < $1.pid }
        nested.sort { $0.pid < $1.pid }
        let ordered = exact + nested
        return Selection(
            unhidePIDs: ordered.filter(\.isHidden).map(\.pid),
            activatePIDs: ordered.map(\.pid)
        )
    }

    /// Unminimize pids that reported minimized windows. Reopen only when every
    /// activate target was readable and none of them had a window. A failed
    /// read does not reopen — that would spawn an extra document for apps
    /// whose windows are merely hidden from Accessibility.
    nonisolated static func followUp(
        activatePIDs: [Int32],
        censusByPID: [Int32: Census]
    ) -> FollowUp {
        guard !activatePIDs.isEmpty else {
            return FollowUp(unminimizePIDs: [], reopen: false)
        }

        var totalWindows = 0
        var unminimizePIDs: [Int32] = []
        var sawFailure = false
        for pid in activatePIDs {
            guard let census = censusByPID[pid], census.readSucceeded else {
                sawFailure = true
                continue
            }
            totalWindows += census.windowCount
            if census.minimizedCount > 0 {
                unminimizePIDs.append(pid)
            }
        }
        return FollowUp(
            unminimizePIDs: unminimizePIDs,
            reopen: !sawFailure && totalWindows == 0
        )
    }

    private nonisolated static func stripTrailingSlash(_ path: String) -> String {
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }
}
