import XCTest
@testable import Roocast

/// S003 — `$time` toggle, format list, and listener policy.
final class TimeExpanderSettingsTests: XCTestCase {
    private let sampleDate: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 31
        components.hour = 14
        components.minute = 37
        return calendar.date(from: components)!
    }()

    private var sampleCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }

    /// S003 AC1 — Settings shows the `$time` toggle; onboarding does not.
    func testAC1_SettingsShowsTimeToggle() {
        XCTAssertTrue(TimeExpanderSettings.showsToggle(mode: .settings))
        XCTAssertFalse(TimeExpanderSettings.showsToggle(mode: .onboarding))
    }

    /// S003 AC2 — off leaves `$time` unchanged (no expansion).
    func testAC2_OffMeansNoExpansion() {
        XCTAssertNil(
            TimeExpanderSettings.expansion(
                enabled: false,
                format: .dateTime,
                now: sampleDate,
                calendar: sampleCalendar
            )
        )
    }

    /// S003 AC3 — on expands with the chosen format.
    func testAC3_OnUsesChosenFormat() {
        XCTAssertEqual(
            TimeExpanderSettings.expansion(
                enabled: true,
                format: .dateTime,
                now: sampleDate,
                calendar: sampleCalendar
            ),
            "2026-12-31 14:37"
        )
        XCTAssertEqual(
            TimeExpanderSettings.expansion(
                enabled: true,
                format: .date,
                now: sampleDate,
                calendar: sampleCalendar
            ),
            "2026-12-31"
        )
        XCTAssertEqual(
            TimeExpanderSettings.expansion(
                enabled: true,
                format: .time,
                now: sampleDate,
                calendar: sampleCalendar
            ),
            "14:37"
        )
    }

    /// S003 AC4 — three familiar shapes, each with a live example.
    func testAC4_FormatListHasThreeShapesWithExamples() {
        XCTAssertEqual(TimeExpanderFormat.allCases, [.dateTime, .date, .time])
        XCTAssertEqual(TimeExpanderFormat.dateTime.dateFormat, "yyyy-MM-dd HH:mm")
        XCTAssertEqual(TimeExpanderFormat.date.dateFormat, "yyyy-MM-dd")
        XCTAssertEqual(TimeExpanderFormat.time.dateFormat, "HH:mm")
        XCTAssertEqual(
            TimeExpanderFormat.dateTime.example(now: sampleDate, calendar: sampleCalendar),
            "2026-12-31 14:37"
        )
        XCTAssertEqual(
            TimeExpanderFormat.date.example(now: sampleDate, calendar: sampleCalendar),
            "2026-12-31"
        )
        XCTAssertEqual(
            TimeExpanderFormat.time.example(now: sampleDate, calendar: sampleCalendar),
            "14:37"
        )
        XCTAssertFalse(TimeExpanderFormat.dateTime.title.isEmpty)
        XCTAssertFalse(TimeExpanderFormat.date.title.isEmpty)
        XCTAssertFalse(TimeExpanderFormat.time.title.isEmpty)
    }

    /// S003 AC5 — off means the expander listener should not run.
    func testAC5_OffStopsExpanderWork() {
        XCTAssertTrue(TimeExpanderSettings.shouldListen(enabled: true))
        XCTAssertFalse(TimeExpanderSettings.shouldListen(enabled: false))
    }

    /// S003 AC7 — fresh defaults keep `$time` on with the current date-and-time format.
    func testAC7_DefaultOnWithDateTimeFormat() {
        XCTAssertTrue(TimeExpanderSettings.defaultEnabled)
        XCTAssertEqual(TimeExpanderSettings.defaultFormat, .dateTime)
        XCTAssertTrue(LauncherPreferences.setupDefaults.timeExpanderEnabled)
        XCTAssertEqual(LauncherPreferences.setupDefaults.timeExpanderFormat, .dateTime)
    }

    /// S003 AC8 — hide the format list while `$time` is off.
    func testAC8_FormatPickerHidesWhenOff() {
        XCTAssertFalse(TimeExpanderSettings.showsFormatPicker(enabled: false))
        XCTAssertTrue(TimeExpanderSettings.showsFormatPicker(enabled: true))
    }
}
