import Foundation

/// `$time` output shapes shown in Settings.
enum TimeExpanderFormat: String, Codable, Equatable, CaseIterable, Sendable {
    case dateTime
    case date
    case time

    var dateFormat: String {
        switch self {
        case .dateTime: "yyyy-MM-dd HH:mm"
        case .date: "yyyy-MM-dd"
        case .time: "HH:mm"
        }
    }

    var title: String {
        switch self {
        case .dateTime: "Date and time"
        case .date: "Date"
        case .time: "Time"
        }
    }

    func example(now: Date = Date(), calendar: Calendar = .current) -> String {
        TextExpanderSnippets.formattedTime(now, calendar: calendar, format: self)
    }
}

/// Pure Settings and runtime rules for the `$time` expander.
enum TimeExpanderSettings {
    static let defaultEnabled = true
    static let defaultFormat: TimeExpanderFormat = .dateTime

    nonisolated static func showsToggle(mode: SetupMode) -> Bool {
        mode == .settings
    }

    nonisolated static func showsFormatPicker(enabled: Bool) -> Bool {
        enabled
    }

    /// Off must stop the listener, not merely ignore the keyword.
    nonisolated static func shouldListen(enabled: Bool) -> Bool {
        enabled
    }

    nonisolated static func expansion(
        enabled: Bool,
        format: TimeExpanderFormat,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String? {
        guard enabled else { return nil }
        return TextExpanderSnippets.formattedTime(now, calendar: calendar, format: format)
    }
}
