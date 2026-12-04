import XCTest
@testable import Roocast

final class AppRestorePlanTests: XCTestCase {

    // MARK: - AC1: hidden app that still has windows

    func testHiddenAppWithWindowsUnhidesAndActivatesWithoutReopen() {
        let notes = process(
            pid: 10,
            bundleID: "com.example.notes",
            path: "/Applications/Notes.app",
            policy: .regular,
            hidden: true
        )
        let selection = AppRestorePlan.selection(
            appPath: "/Applications/Notes.app",
            processes: [notes]
        )
        XCTAssertEqual(selection.unhidePIDs, [10])
        XCTAssertEqual(selection.activatePIDs, [10])

        let followUp = AppRestorePlan.followUp(
            activatePIDs: selection.activatePIDs,
            censusByPID: [10: census(windows: 1, minimized: 0)]
        )
        XCTAssertEqual(followUp.unminimizePIDs, [])
        XCTAssertFalse(followUp.reopen)
    }

    // MARK: - AC2: Dock-minimized windows

    func testMinimizedWindowsUnminimizeWithoutReopen() {
        let notes = process(
            pid: 11,
            bundleID: "com.example.notes",
            path: "/Applications/Notes.app",
            policy: .regular,
            hidden: false
        )
        let selection = AppRestorePlan.selection(
            appPath: "/Applications/Notes.app",
            processes: [notes]
        )
        XCTAssertEqual(selection.unhidePIDs, [])
        XCTAssertEqual(selection.activatePIDs, [11])

        let followUp = AppRestorePlan.followUp(
            activatePIDs: selection.activatePIDs,
            censusByPID: [11: census(windows: 2, minimized: 2)]
        )
        XCTAssertEqual(followUp.unminimizePIDs, [11])
        XCTAssertFalse(followUp.reopen)
    }

    // MARK: - AC3: multi-process app (WeChat-shaped)

    func testWeChatShapedProcessesSkipProhibitedHelper() {
        let helper = process(
            pid: 1,
            bundleID: "com.example.wechat.helper",
            path: "/Applications/WeChat.app/Contents/Frameworks/Helper.app",
            policy: .prohibited,
            hidden: true
        )
        let main = process(
            pid: 20,
            bundleID: "com.example.wechat",
            path: "/Applications/WeChat.app",
            policy: .regular,
            hidden: true
        )
        let appEx = process(
            pid: 21,
            bundleID: "com.example.wechat.appex",
            path: "/Applications/WeChat.app/Contents/MacOS/WeChatAppEx.app",
            policy: .regular,
            hidden: true
        )
        let decoy = process(
            pid: 22,
            bundleID: "com.example.wechat.other",
            path: "/Applications/WeChat.app2",
            policy: .regular,
            hidden: true
        )
        let accessory = process(
            pid: 23,
            bundleID: "com.example.wechat.agent",
            path: "/Applications/WeChat.app/Contents/Library/LoginItems/Agent.app",
            policy: .accessory,
            hidden: true
        )

        // Helper is first on purpose: `.first` must not be the selector.
        let selection = AppRestorePlan.selection(
            appPath: "/Applications/WeChat.app",
            processes: [helper, accessory, decoy, appEx, main]
        )
        XCTAssertEqual(selection.unhidePIDs, [20, 21])
        XCTAssertEqual(selection.activatePIDs, [20, 21])

        let followUp = AppRestorePlan.followUp(
            activatePIDs: selection.activatePIDs,
            censusByPID: [
                20: census(windows: 0, minimized: 0),
                21: census(windows: 1, minimized: 0),
            ]
        )
        XCTAssertFalse(followUp.reopen)
    }

    func testProfilePinSkipsOtherMainInstance() {
        let profileA = process(
            pid: 30,
            bundleID: "com.example.firefox",
            path: "/Applications/Firefox.app",
            policy: .regular,
            hidden: true
        )
        let profileB = process(
            pid: 31,
            bundleID: "com.example.firefox",
            path: "/Applications/Firefox.app",
            policy: .regular,
            hidden: false
        )
        let nested = process(
            pid: 32,
            bundleID: "com.example.firefox.nested",
            path: "/Applications/Firefox.app/Contents/MacOS/Nested.app",
            policy: .regular,
            hidden: true
        )
        let selection = AppRestorePlan.selection(
            appPath: "/Applications/Firefox.app",
            processes: [profileB, profileA, nested],
            mainPID: 30
        )
        XCTAssertEqual(selection.unhidePIDs, [30, 32])
        XCTAssertEqual(selection.activatePIDs, [30, 32])
    }

    // MARK: - AC4: reopen only when every window list is empty

    func testReopenWhenEveryTargetHasZeroWindows() {
        let followUp = AppRestorePlan.followUp(
            activatePIDs: [20, 21],
            censusByPID: [
                20: census(windows: 0, minimized: 0),
                21: census(windows: 0, minimized: 0),
            ]
        )
        XCTAssertEqual(followUp.unminimizePIDs, [])
        XCTAssertTrue(followUp.reopen)
    }

    func testNoReopenWhenWindowListCannotBeRead() {
        let followUp = AppRestorePlan.followUp(
            activatePIDs: [20, 21],
            censusByPID: [
                20: census(windows: 0, minimized: 0),
                21: AppRestorePlan.Census(readSucceeded: false, windowCount: 0, minimizedCount: 0),
            ]
        )
        XCTAssertFalse(followUp.reopen)
    }

    // MARK: - AC5: nothing regular is running

    func testNoRegularProcessSelectsNothing() {
        let helper = process(
            pid: 1,
            bundleID: "com.example.notes.helper",
            path: "/Applications/Notes.app/Contents/Helpers/Helper.app",
            policy: .prohibited,
            hidden: false
        )
        let selection = AppRestorePlan.selection(
            appPath: "/Applications/Notes.app",
            processes: [helper]
        )
        XCTAssertEqual(selection.unhidePIDs, [])
        XCTAssertEqual(selection.activatePIDs, [])

        let followUp = AppRestorePlan.followUp(
            activatePIDs: selection.activatePIDs,
            censusByPID: [:]
        )
        XCTAssertFalse(followUp.reopen)
    }

    // MARK: - Fixtures

    private func process(
        pid: Int32,
        bundleID: String,
        path: String,
        policy: AppRestorePlan.Policy,
        hidden: Bool
    ) -> AppRestorePlan.Process {
        AppRestorePlan.Process(
            pid: pid,
            bundleIdentifier: bundleID,
            bundlePath: path,
            activationPolicy: policy,
            isHidden: hidden,
            isTerminated: false
        )
    }

    private func census(windows: Int, minimized: Int) -> AppRestorePlan.Census {
        AppRestorePlan.Census(
            readSucceeded: true,
            windowCount: windows,
            minimizedCount: minimized
        )
    }
}
