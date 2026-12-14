import Foundation

/// Reads and writes Spotlight’s symbolic hotkey 64. Other hotkeys in the dictionary stay put.
enum SpotlightShortcutStore {
    private static let domain = "com.apple.symbolichotkeys" as CFString
    private static let hotKeysKey = "AppleSymbolicHotKeys" as CFString
    private static let spotlightKey = "64"

    static func readShowSpotlight() -> SymbolicHotKey? {
        CFPreferencesAppSynchronize(domain)
        guard let root = CFPreferencesCopyAppValue(hotKeysKey, domain) as? NSDictionary,
              let entry = root[spotlightKey]
        else {
            return nil
        }
        return decode(entry)
    }

    static func writeShowSpotlight(_ record: SymbolicHotKey) {
        CFPreferencesAppSynchronize(domain)
        let existing = CFPreferencesCopyAppValue(hotKeysKey, domain) as? NSDictionary
        let root = NSMutableDictionary(dictionary: existing ?? [:])
        root[spotlightKey] = plistEntry(record)
        CFPreferencesSetAppValue(hotKeysKey, root, domain)
        CFPreferencesAppSynchronize(domain)
        notifyChanged()
        FocusRestorer.log("spotlight: key 64 enabled=\(record.enabled)")
    }

    /// Drop key 64 when a failed setup created it and there was nothing to restore.
    static func removeShowSpotlight() {
        CFPreferencesAppSynchronize(domain)
        guard let existing = CFPreferencesCopyAppValue(hotKeysKey, domain) as? NSDictionary else { return }
        let root = NSMutableDictionary(dictionary: existing)
        guard root[spotlightKey] != nil else { return }
        root.removeObject(forKey: spotlightKey)
        CFPreferencesSetAppValue(hotKeysKey, root, domain)
        CFPreferencesAppSynchronize(domain)
        notifyChanged()
        FocusRestorer.log("spotlight: removed key 64")
    }

    private static func notifyChanged() {
        DistributedNotificationCenter.default().post(
            name: Notification.Name("com.apple.HIToolbox.hotkeysChanged"),
            object: nil
        )
    }

    private static func plistEntry(_ record: SymbolicHotKey) -> NSDictionary {
        [
            "enabled": NSNumber(value: record.enabled),
            "value": [
                "type": "standard",
                "parameters": record.parameters.map { NSNumber(value: $0) }
            ] as NSDictionary
        ]
    }

    private static func decode(_ entry: Any) -> SymbolicHotKey? {
        let dict: NSDictionary
        if let typed = entry as? NSDictionary {
            dict = typed
        } else {
            return nil
        }
        let enabled = (dict["enabled"] as? NSNumber)?.boolValue ?? true
        let value = dict["value"] as? NSDictionary
        let parameters = ints(value?["parameters"])
        return SymbolicHotKey(enabled: enabled, parameters: parameters)
    }

    private static func ints(_ value: Any?) -> [Int] {
        let list: [Any]
        if let array = value as? [Any] {
            list = array
        } else if let array = value as? NSArray {
            list = array.compactMap { $0 }
        } else {
            return []
        }
        return list.compactMap { item in
            (item as? NSNumber)?.intValue
        }
    }
}
