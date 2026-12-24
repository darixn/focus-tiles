import AppKit
import Core

/// One line in the capture checklist. A nil slot means the window can't be saved.
struct CaptureItem: Identifiable, Sendable {
    let id = UUID()
    var appName: String
    var title: String
    var note: String?
    var slot: WindowSlot?
}

enum Capture {
    private struct Target: Sendable {
        var pid: pid_t
        var bundleID: String?
        var name: String
        var isRegular: Bool
    }

    @MainActor
    static func visibleWindows() async -> [CaptureItem] {
        let screens = Screens.visibleFrames()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let targets = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy != .prohibited && !$0.isHidden && $0.processIdentifier != ownPID }
            .map {
                Target(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier,
                       name: $0.localizedName ?? $0.bundleIdentifier ?? "Unknown app",
                       isRegular: $0.activationPolicy == .regular)
            }

        let items = await withTaskGroup(of: [CaptureItem].self) { group in
            for target in targets {
                group.addTask { await AppWorker(label: "capture").capture(target.pid, target.bundleID,
                                                                          target.name, target.isRegular, screens) }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
        return items.sorted {
            ($0.appName.lowercased(), $0.slot?.order ?? 0) < ($1.appName.lowercased(), $1.slot?.order ?? 0)
        }
    }
}

extension AppWorker {
    func capture(_ pid: pid_t, _ bundleID: String?, _ name: String, _ isRegular: Bool,
                 _ screens: [CGRect]) -> [CaptureItem] {
        let windows: [AXWindow]
        do {
            windows = try AXWindow.standardWindows(pid: pid)
        } catch {
            // Background agents often refuse Accessibility requests; only report real apps.
            return isRegular
                ? [CaptureItem(appName: name, title: "", note: "This app's windows can't be read.")]
                : []
        }

        var order = 0
        return windows.compactMap { window in
            if window.isMinimized { return nil }
            let title = window.title
            func unavailable(_ reason: String) -> CaptureItem {
                CaptureItem(appName: name, title: title, note: reason)
            }
            if window.isFullScreen { return unavailable("Full screen, so it has no position to save.") }
            guard let frame = window.frame, !screens.isEmpty else { return unavailable("Position can't be read.") }
            guard window.canMove else { return unavailable("This window can't be moved.") }
            guard let bundleID, ProfileValidator.isValidBundleID(bundleID) else {
                return unavailable("The app has no usable bundle ID.")
            }
            let display = ScreenGeometry.displayIndex(of: frame, among: screens)
            let cleaned = String(String.UnicodeScalarView(
                name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }).prefix(ProfileValidator.maxNameLength))
            let slot = WindowSlot(
                bundleID: bundleID,
                appName: ProfileValidator.isValidName(cleaned) ? cleaned : bundleID.prefix(100).description,
                order: order, display: display,
                frame: ScreenGeometry.fraction(of: frame, in: screens[display]))
            order += 1
            return CaptureItem(appName: name, title: title,
                               note: window.canResize ? nil : "Can't be resized; it will only be moved.",
                               slot: slot)
        }
    }
}
