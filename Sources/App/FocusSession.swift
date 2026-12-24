import AppKit
import SwiftUI

/// A timed stretch of extra dimming with chosen apps kept hidden. Which apps is entirely
/// the user's choice; the settings are preferences of this Mac.
@MainActor
final class FocusSession: ObservableObject {
    static let durations = [15, 25, 45, 60, 90]

    @Published var minutes = UserDefaults.standard.object(forKey: "sessionMinutes") as? Int ?? 25 {
        didSet { UserDefaults.standard.set(minutes, forKey: "sessionMinutes") }
    }
    @Published var strength = UserDefaults.standard.object(forKey: "sessionStrength") as? Double ?? 0.75 {
        didSet {
            UserDefaults.standard.set(strength, forKey: "sessionStrength")
            if isRunning { dimmer.sessionStrength = strength }
        }
    }
    @Published private(set) var blocked = UserDefaults.standard.stringArray(forKey: "sessionBlocked") ?? [] {
        didSet { UserDefaults.standard.set(blocked, forKey: "sessionBlocked") }
    }
    /// Seconds left, or nil when no session is running.
    @Published private(set) var remaining: Int?

    var isRunning: Bool { remaining != nil }
    var clock: String { remaining.map { String(format: "%d:%02d", $0 / 60, $0 % 60) } ?? "" }

    private let dimmer: FocusDimmer
    private var end = Date()
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var hidden: Set<String> = []

    init(dimmer: FocusDimmer) {
        self.dimmer = dimmer
        // Never leave apps hidden because we quit.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        })
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated { self?.keepHidden(app) }
            })
        }
    }

    func block(_ bundleID: String) {
        if bundleID != AppInfo.bundleID, !blocked.contains(bundleID) { blocked.append(bundleID) }
    }

    func unblock(_ bundleID: String) {
        blocked.removeAll { $0 == bundleID }
    }

    func start() {
        end = Date().addingTimeInterval(Double(minutes) * 60)
        remaining = minutes * 60
        dimmer.sessionStrength = strength
        hidden = Set(blocked.filter { id in
            NSRunningApplication.runningApplications(withBundleIdentifier: id).contains { !$0.isHidden }
        })
        Task { await AppHider.hide(Set(blocked)) }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        guard isRunning else { return }
        timer?.invalidate()
        remaining = nil
        dimmer.sessionStrength = nil
        // Only bring back what this session hid.
        for id in hidden {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.unhide() }
        }
        hidden = []
    }

    private func tick() {
        let left = Int(end.timeIntervalSinceNow.rounded(.up))
        if left > 0 {
            remaining = left
        } else {
            stop()
            NSSound(named: "Glass")?.play()
        }
    }

    private func keepHidden(_ app: NSRunningApplication?) {
        guard isRunning, let id = app?.bundleIdentifier, blocked.contains(id) else { return }
        hidden.insert(id)
        Task { await AppHider.hide([id]) }
    }
}

struct SessionMenu: View {
    @ObservedObject var session: FocusSession

    var body: some View {
        if session.isRunning {
            Button("End Focus Session (\(session.clock) left)") { session.stop() }
        } else {
            Button("Start \(session.minutes)-Minute Focus Session") { session.start() }
        }
    }
}
