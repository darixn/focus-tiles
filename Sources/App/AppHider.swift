import AppKit

@MainActor
enum AppHider {
    static func hide(_ bundleIDs: Set<String>) async {
        let apps = bundleIDs
            .flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
            .filter { !$0.isHidden && $0 != .current }
        for app in apps { app.hide() }

        // macOS sometimes ignores hide(). Ask again through Accessibility.
        try? await Task.sleep(for: .milliseconds(300))
        for app in apps where !app.isHidden && !app.isTerminated {
            AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                         kAXHiddenAttribute as CFString, kCFBooleanTrue)
        }
    }
}
