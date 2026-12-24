import AppKit
import Core
import os

/// "This app's windows always go here." Rules are made in the app window and belong to
/// this Mac, so they are not part of an exported profile.
struct AppRule: Codable, Equatable, Identifiable {
    var bundleID: String
    var appName: String
    var display: Int
    var frame: FractionRect
    var id: String { bundleID }
}

@MainActor
final class AppRules: ObservableObject {
    @Published private(set) var rules: [AppRule] = AppRules.load() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(rules), forKey: "appRules")
            refresh()
        }
    }
    /// Lets a running layout restore take precedence.
    var isPaused: () -> Bool = { false }

    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []
    private let log = Logger.app("rules")

    private static func load() -> [AppRule] {
        guard let data = UserDefaults.standard.data(forKey: "appRules"),
              let rules = try? JSONDecoder().decode([AppRule].self, from: data) else { return [] }
        return rules.filter { ProfileValidator.isValidBundleID($0.bundleID) && (0..<16).contains($0.display) }
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { self?.launched(app) } }
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { self?.forget(app.processIdentifier) } }
        })
        refresh()
    }

    /// Saves where the app's front window is now. Returns why it couldn't.
    func remember(bundleID: String, name: String) -> String? {
        guard Permission.isTrusted else { return "Accessibility access is needed first." }
        let screens = Screens.visibleFrames()
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              let frame = (try? AXWindow.standardWindows(pid: app.processIdentifier))?
                  .first(where: { !$0.isMinimized && !$0.isFullScreen })?.frame,
              !screens.isEmpty
        else { return "\(name) has no window on screen to copy the position from." }
        let display = ScreenGeometry.displayIndex(of: frame, among: screens)
        let rule = AppRule(bundleID: bundleID, appName: name, display: display,
                           frame: ScreenGeometry.fraction(of: frame, in: screens[display]))
        rules = rules.filter { $0.bundleID != bundleID } + [rule]
        return nil
    }

    func remove(_ bundleID: String) {
        rules.removeAll { $0.bundleID == bundleID }
    }

    /// Watches exactly the running apps that have a rule.
    func refresh() {
        guard Permission.isTrusted else { return }
        let wanted = rules.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID) }
        let pids = Set(wanted.map(\.processIdentifier))
        for pid in observers.keys where !pids.contains(pid) { forget(pid) }
        for pid in pids where observers[pid] == nil { watch(pid) }
    }

    private func launched(_ app: NSRunningApplication) {
        guard rules.contains(where: { $0.bundleID == app.bundleIdentifier }) else { return }
        Task { [weak self] in
            // A fresh process may not answer Accessibility requests yet.
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !app.isTerminated else { return }
                if self.observers[app.processIdentifier] == nil { self.watch(app.processIdentifier) }
                let windows = (try? AXWindow.standardWindows(pid: app.processIdentifier)) ?? []
                if !windows.isEmpty {
                    windows.forEach { self.place($0, pid: app.processIdentifier) }
                    return
                }
            }
        }
    }

    private func watch(_ pid: pid_t) {
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, _, context in
            guard let context else { return }
            let rules = Unmanaged<AppRules>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { rules.created(element) }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let added = AXObserverAddNotification(observer, AXUIElementCreateApplication(pid),
                                              kAXWindowCreatedNotification as CFString,
                                              Unmanaged.passUnretained(self).toOpaque())
        guard added == .success else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func forget(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
    }

    private func created(_ element: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return }
        Task { [weak self] in
            // Give the app a moment to give the window its own size first.
            try? await Task.sleep(for: .milliseconds(350))
            self?.place(AXWindow(element: element), pid: pid)
        }
    }

    private func place(_ window: AXWindow, pid: pid_t) {
        guard !isPaused(), window.isStandard, !window.isFullScreen, !window.isMinimized, window.canMove,
              let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let rule = rules.first(where: { $0.bundleID == id }) else { return }
        let screens = Screens.visibleFrames()
        guard !screens.isEmpty else { return }
        let visible = screens[rule.display < screens.count ? rule.display : 0]
        window.place(ScreenGeometry.rect(for: rule.frame, in: visible), pid: pid, in: visible)
        log.info("Placed a window of \(id, privacy: .public)")
    }
}
