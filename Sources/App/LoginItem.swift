import ServiceManagement
import os

/// Launch at login. macOS owns this setting, so it is read from the system, never stored.
enum LoginItem {
    static var isOn: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    /// Returns a notice when something needs the user's attention.
    static func set(_ on: Bool) -> String? {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Logger.app("login").error("\(error.localizedDescription, privacy: .public)")
        }
        if on, SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
            return "Allow \(AppInfo.name) under Login Items to finish."
        }
        return isOn == on ? nil : "Launch at login could not be changed."
    }
}
