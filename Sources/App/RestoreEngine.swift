import AppKit
import Core
import os

/// Owns a private serial queue, so blocking Accessibility calls for one app
/// never hold up another app or the UI.
actor AppWorker {
    private let queue: DispatchSerialQueue
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    init(label: String) {
        queue = DispatchSerialQueue(label: "\(AppInfo.bundleID).\(label)", qos: .userInitiated)
    }
}

enum RestoreEngine {
    /// Restores every app at once and returns the notices to show.
    static func restore(_ layout: Layout) async -> [String] {
        let groups = Dictionary(grouping: layout.windows, by: \.bundleID)
        return await withTaskGroup(of: [String].self) { group in
            for (bundleID, slots) in groups {
                group.addTask { await AppWorker(label: "restore").restore(bundleID, slots) }
            }
            return await group.reduce(into: []) { $0 += $1 }.sorted()
        }
    }
}

private let launchTimeout: Duration = .seconds(20)
/// How long to keep waiting for further windows once at least one has appeared.
private let extraWindowGrace: Duration = .seconds(4)
/// How long before asking a windowless app to reopen.
private let nudgeAfter: Duration = .seconds(5)

extension AppWorker {
    func restore(_ bundleID: String, _ slots: [WindowSlot]) async -> [String] {
        let log = Logger.app("restore")
        let name = slots.first?.appName ?? bundleID
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        guard let url = existing?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else {
            return ["\(name) is not installed."]
        }
        // Opening a running app brings it forward, so restored windows aren't left behind others.
        let app: NSRunningApplication
        do {
            app = try await open(url)
        } catch {
            log.error("Launch failed for \(bundleID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return ["\(name) could not be launched."]
        }
        if app.isHidden { app.unhide() }

        guard let windows = await waitForWindows(app, count: slots.count) else { return [] }
        guard !windows.isEmpty else {
            log.notice("No window for \(bundleID, privacy: .public)")
            return ["\(name): no window appeared. It may be on another Space or full screen."]
        }

        var notices = await place(slots, pid: app.processIdentifier, name: name)

        // A splash or placeholder window can be replaced after it was placed. Watch for a
        // while (longer after a cold launch) and place again if the set of windows changes.
        var seen = windows
        let checks = existing == nil ? 10 : 3
        for _ in 0..<checks {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled || app.isTerminated { return notices }
            let current = (try? AXWindow.standardWindows(pid: app.processIdentifier)) ?? []
            let changed = current.count != seen.count
                || current.contains { window in !seen.contains { CFEqual($0.element, window.element) } }
            if changed, !current.isEmpty {
                seen = current
                notices = await place(slots, pid: app.processIdentifier, name: name)
            }
        }
        return notices
    }

    private func open(_ url: URL) async throws -> NSRunningApplication {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.addsToRecentItems = false
        return try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    /// Returns whatever exists when the app has enough windows, stops producing more,
    /// quits or times out. Returns nil if the restore was cancelled.
    private func waitForWindows(_ app: NSRunningApplication, count: Int) async -> [AXWindow]? {
        let clock = ContinuousClock()
        let start = clock.now
        var firstSeen: ContinuousClock.Instant?
        var nudged = false
        while true {
            if Task.isCancelled { return nil }
            let windows = (try? AXWindow.standardWindows(pid: app.processIdentifier)) ?? []
            if windows.count >= count { return windows }
            if !windows.isEmpty, firstSeen == nil { firstSeen = clock.now }
            if let firstSeen, clock.now - firstSeen > extraWindowGrace { return windows }
            if clock.now - start > launchTimeout || app.isTerminated { return windows }
            // Reopening is what clicking the Dock icon does: most apps then show a window.
            if windows.isEmpty, !nudged, clock.now - start > nudgeAfter, let url = app.bundleURL {
                nudged = true
                _ = try? await open(url)
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    private func place(_ slots: [WindowSlot], pid: pid_t, name: String) async -> [String] {
        let windows = (try? AXWindow.standardWindows(pid: pid)) ?? []
        let screens = await Screens.visibleFrames()
        guard !screens.isEmpty else { return ["No display is available."] }

        let targets = slots.map { slot in
            let visible = screens[slot.display < screens.count ? slot.display : 0]
            return (slot: slot, visible: visible, rect: ScreenGeometry.rect(for: slot.frame, in: visible))
        }
        let candidates = windows.enumerated().map {
            WindowMatcher.Candidate(order: $0.offset, frame: $0.element.frame ?? .zero)
        }
        let matches = WindowMatcher.match(
            targets: targets.map { WindowMatcher.Target(order: $0.slot.order, frame: $0.rect) },
            candidates: candidates)

        var notices: [String] = []
        var placed: [(order: Int, window: AXWindow)] = []
        var stuck = 0
        var closest = 0

        let pause = EnhancedUIPause(pid: pid)
        defer { pause.restore() }

        for (target, match) in zip(targets, matches) {
            guard let match else { continue }
            let window = windows[match]
            if window.isMinimized { window.unminimize() }
            if window.isFullScreen {
                window.exitFullScreen()
                for _ in 0..<20 where window.isFullScreen { try? await Task.sleep(for: .milliseconds(200)) }
                // The exit animation outlives the attribute change.
                try? await Task.sleep(for: .milliseconds(700))
            }
            guard window.canMove else { stuck += 1; continue }
            if await !set(window, to: target.rect, in: target.visible) { closest += 1 }
            placed.append((target.slot.order, window))
        }

        // Back to front, so the window that was frontmost ends up on top.
        for item in placed.sorted(by: { $0.order > $1.order }) { item.window.raise() }

        if windows.count < slots.count {
            notices.append("\(name): only \(windows.count) of \(slots.count) windows are open.")
        }
        if stuck > 0 { notices.append("\(name): \(stuck) window(s) can't be moved.") }
        if closest > 0 { notices.append("\(name): \(closest) window(s) are at the closest size the app allows.") }
        return notices
    }

    /// Sets the frame, reads it back and retries. False means the closest fit was accepted.
    private func set(_ window: AXWindow, to rect: CGRect, in visible: CGRect) async -> Bool {
        func fits() -> Bool {
            guard let now = window.frame else { return false }
            return abs(now.minX - rect.minX) <= 2 && abs(now.minY - rect.minY) <= 2
                && abs(now.width - rect.width) <= 2 && abs(now.height - rect.height) <= 2
        }
        let resizable = window.canResize
        for _ in 0..<3 {
            // Size, position, size: a window near a screen edge may refuse to grow until it has moved.
            if resizable { window.setSize(rect.size) }
            window.setPosition(rect.origin)
            if resizable { window.setSize(rect.size) }
            try? await Task.sleep(for: .milliseconds(150))
            if fits() { return true }
        }
        if let now = window.frame {
            window.setPosition(ScreenGeometry.keepOnScreen(now, in: visible).origin)
        }
        return false
    }
}
