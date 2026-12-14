import Foundation
import ServiceManagement

/// Open at login via `SMAppService.mainApp`. Status is the source of truth for the switch.
enum LoginItemController {
    static var isOn: Bool {
        switch SMAppService.mainApp.status {
        case .enabled, .requiresApproval:
            return true
        case .notRegistered, .notFound:
            return false
        @unknown default:
            return false
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        let status = SMAppService.mainApp.status
        if enabled {
            switch status {
            case .enabled, .requiresApproval:
                return
            case .notRegistered, .notFound:
                try SMAppService.mainApp.register()
            @unknown default:
                try SMAppService.mainApp.register()
            }
        } else {
            switch status {
            case .notRegistered, .notFound:
                return
            case .enabled, .requiresApproval:
                try SMAppService.mainApp.unregister()
            @unknown default:
                try SMAppService.mainApp.unregister()
            }
        }
    }
}
