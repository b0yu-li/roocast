import AppKit
import Carbon

/// Login-item launches should not open a window. The keyword is present on the open-application event.
enum LoginLaunch {
    static func isCurrentProcess() -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let login = isLoginLaunch(event)
        if let event {
            let keyword = event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
            FocusRestorer.log(
                "launch: appleEvent id=\(event.eventID) loginKeyword=\(keyword) treatedAsLogin=\(login)"
            )
        } else {
            FocusRestorer.log("launch: no apple event treatedAsLogin=\(login)")
        }
        return login
    }

    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event else { return false }
        guard event.eventID == AEEventID(kAEOpenApplication) else { return false }
        if event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil {
            return true
        }
        if let prop = event.paramDescriptor(forKeyword: keyAEPropData),
           prop.enumCodeValue == keyAELaunchedAsLogInItem
        {
            return true
        }
        return false
    }
}
