import AppKit
import Core

/// Manual window snapping, by shortcut, menu or dragging. These are preferences of this
/// Mac, kept in UserDefaults and never part of an exported profile.
///
/// It only ever touches one window at a time, in response to the user, so it runs on the main actor.
@MainActor
final class SnapController: ObservableObject {
    @Published var enabled = defaults.bool(forKey: "snapEnabled") {
        didSet { Self.defaults.set(enabled, forKey: "snapEnabled"); configure() }
    }
    @Published var dragEnabled = defaults.object(forKey: "snapDrag") as? Bool ?? true {
        didSet { Self.defaults.set(dragEnabled, forKey: "snapDrag"); configure() }
    }
    @Published var gap = defaults.integer(forKey: "snapGap") {
        didSet { Self.defaults.set(gap, forKey: "snapGap") }
    }
    @Published private(set) var ignored = Set(defaults.stringArray(forKey: "snapIgnored") ?? []) {
        didSet { Self.defaults.set(ignored.sorted(), forKey: "snapIgnored") }
    }
    @Published private(set) var shortcuts = SnapController.loadShortcuts()
    /// The app a menu action would apply to.
    @Published private(set) var frontApp: NSRunningApplication?

    var shortcutsChanged: (() -> Void)?

    private static let defaults = UserDefaults.standard

    private struct Memory {
        var element: AXUIElement
        var original: CGRect
        var result: CGRect
        var action: SnapAction
        var step: Int
    }
    private var memory: [Memory] = []

    private struct Drag {
        var down: CGPoint
        var since: Date
        var window: AXWindow?
        var pid: pid_t = 0
        var start: CGRect = .zero
        var moving = false
        var zone: SnapAction?
        var target: (action: SnapAction, visible: CGRect)?
    }
    private var drag: Drag?
    private var monitor: Any?
    private let footprint = Footprint()
    private var observer: NSObjectProtocol?

    init() {
        noteFrontApp(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.noteFrontApp(app) }
        }
        configure()
    }

    private func noteFrontApp(_ app: NSRunningApplication?) {
        if let app, app != .current { frontApp = app }
    }

    // MARK: Settings

    func toggleIgnored(_ bundleID: String) {
        if ignored.remove(bundleID) == nil { ignored.insert(bundleID) }
    }

    func setShortcut(_ hotkey: Hotkey?, for action: SnapAction) {
        shortcuts[action] = hotkey
        saveShortcuts()
    }

    func resetShortcuts() {
        shortcuts = Self.defaultShortcuts
        saveShortcuts()
    }

    private func saveShortcuts() {
        let named = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
        Self.defaults.set(try? JSONEncoder().encode(named), forKey: "snapShortcuts")
        shortcutsChanged?()
    }

    private static func loadShortcuts() -> [SnapAction: Hotkey] {
        guard let data = defaults.data(forKey: "snapShortcuts"),
              let named = try? JSONDecoder().decode([String: Hotkey].self, from: data)
        else { return defaultShortcuts }
        return named.reduce(into: [:]) { result, entry in
            if let action = SnapAction(rawValue: entry.key) { result[action] = entry.value }
        }
    }

    /// Virtual key codes on an ANSI keyboard.
    private static let defaultShortcuts: [SnapAction: Hotkey] = {
        func key(_ code: Int, _ extra: [String] = []) -> Hotkey {
            Hotkey(keyCode: code, modifiers: ["control", "option"] + extra)
        }
        return [
            .leftHalf: key(123), .rightHalf: key(124), .bottomHalf: key(125), .topHalf: key(126),
            .topLeft: key(32), .topRight: key(34), .bottomLeft: key(38), .bottomRight: key(40),
            .firstThird: key(2), .centerThird: key(3), .lastThird: key(5),
            .firstTwoThirds: key(14), .centerTwoThirds: key(15), .lastTwoThirds: key(17),
            .maximize: key(36), .maximizeHeight: key(126, ["shift"]), .center: key(8),
            .smaller: key(27), .larger: key(24), .restore: key(51),
            .nextDisplay: key(124, ["command"]), .previousDisplay: key(123, ["command"]),
        ]
    }()

    // MARK: Actions

    func perform(_ action: SnapAction) {
        guard Permission.isTrusted, let (window, pid) = focusedWindow(), let current = window.frame else { return }
        let screens = Screens.visibleFrames()
        guard !screens.isEmpty else { return }
        let index = ScreenGeometry.displayIndex(of: current, among: screens)
        let visible = screens[index]
        let previous = memory.first { CFEqual($0.element, window.element) }
        // Only counts as "still snapped" if the window hasn't been moved by hand since.
        let snapped = previous.flatMap { close($0.result, current) ? $0 : nil }

        let target: CGRect
        var step = 0
        switch action {
        case .restore:
            guard let previous else { return }
            move(window, pid: pid, to: previous.original, in: visible)
            memory.removeAll { CFEqual($0.element, window.element) }
            return
        case .nextDisplay, .previousDisplay:
            guard screens.count > 1 else { return }
            let offset = action == .nextDisplay ? 1 : screens.count - 1
            let other = screens[(index + offset) % screens.count]
            target = ScreenGeometry.rect(for: ScreenGeometry.fraction(of: current, in: visible), in: other)
            apply(action, step: 0, window: window, pid: pid, from: current, snapped: snapped,
                  to: target, in: other)
            return
        default:
            if action.cycles, let snapped, snapped.action == action { step = snapped.step + 1 }
            guard let frame = action.frame(current: current, visible: visible, step: step, gap: CGFloat(gap))
            else { return }
            target = frame
        }
        apply(action, step: step, window: window, pid: pid, from: current, snapped: snapped,
              to: target, in: visible)
    }

    private func apply(_ action: SnapAction, step: Int, window: AXWindow, pid: pid_t, from current: CGRect,
                       snapped: Memory?, to target: CGRect, in visible: CGRect) {
        move(window, pid: pid, to: target, in: visible)
        memory.removeAll { CFEqual($0.element, window.element) }
        memory.append(Memory(element: window.element, original: snapped?.original ?? current,
                             result: window.frame ?? target, action: action, step: step))
        if memory.count > 100 { memory.removeFirst() }
    }

    private func move(_ window: AXWindow, pid: pid_t, to rect: CGRect, in visible: CGRect) {
        window.place(rect, pid: pid, in: visible)
    }

    private func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 3 && abs(a.minY - b.minY) <= 3
            && abs(a.width - b.width) <= 3 && abs(a.height - b.height) <= 3
    }

    private func focusedWindow() -> (AXWindow, pid_t)? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              !ignored.contains(app.bundleIdentifier ?? "") else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let window = AXWindow(element: value as! AXUIElement)
        guard window.isStandard, !window.isFullScreen, window.canMove else { return nil }
        return (window, app.processIdentifier)
    }

    // MARK: Dragging

    private func configure() {
        #if DEBUG
        if Snapshot.active { return }
        #endif
        let wanted = enabled && dragEnabled
        if wanted, monitor == nil {
            // Mouse events from other apps. Keys are not observed.
            monitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            ) { [weak self] event in
                MainActor.assumeIsolated { self?.mouse(event.type) }
            }
        } else if !wanted, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
            drag = nil
            footprint.hide()
        }
    }

    /// The pointer in Accessibility coordinates.
    private var pointer: CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y)
    }

    private func mouse(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            drag = Drag(down: pointer, since: Date())
        case .leftMouseDragged:
            dragged()
        case .leftMouseUp:
            released()
        default:
            break
        }
    }

    /// Tells a window being moved apart from any other drag by watching its position.
    private func dragged() {
        guard var state = drag else { return }
        defer { if drag != nil { drag = state } }
        let now = pointer

        if !state.moving {
            guard hypot(now.x - state.down.x, now.y - state.down.y) > 8 else { return }
            if state.window == nil {
                guard Permission.isTrusted, let (window, pid) = focusedWindow(), let frame = window.frame,
                      frame.insetBy(dx: -20, dy: -20).contains(state.down) else { drag = nil; return }
                state.window = window
                state.pid = pid
                state.start = frame.offsetBy(dx: state.down.x - now.x, dy: state.down.y - now.y)
                state.since = Date()
                return
            }
            guard let frame = state.window?.frame else { drag = nil; return }
            let sameSize = abs(frame.width - state.start.width) < 2 && abs(frame.height - state.start.height) < 2
            let moved = abs(frame.minX - state.start.minX) > 2 || abs(frame.minY - state.start.minY) > 2
            if moved && sameSize {
                state.moving = true
            } else {
                // Resizing, or selecting text. Stop asking.
                if !sameSize || Date().timeIntervalSince(state.since) > 1 { drag = nil }
                return
            }
        }

        let screens = NSScreen.screens
        let visibles = Screens.visibleFrames()
        let primary = screens.first?.frame.height ?? 0
        let index = screens.firstIndex {
            ScreenGeometry.flip($0.frame, primaryHeight: primary).insetBy(dx: -1, dy: -1).contains(now)
        }
        guard let index, index < visibles.count, let current = state.window?.frame else { return }
        let full = ScreenGeometry.flip(screens[index].frame, primaryHeight: primary)
        state.zone = SnapZones.action(at: now, screen: full, previous: state.zone)
        if let zone = state.zone,
           let frame = zone.frame(current: current, visible: visibles[index], gap: CGFloat(gap)) {
            state.target = (zone, visibles[index])
            footprint.show(ScreenGeometry.flip(frame, primaryHeight: primary))
        } else {
            state.target = nil
            footprint.hide()
        }
    }

    private func released() {
        footprint.hide()
        guard let state = drag else { return }
        drag = nil
        guard state.moving, let window = state.window else { return }
        let release = pointer

        // Let the window server finish its own move first.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            guard let self, let current = window.frame else { return }
            let previous = self.memory.first { CFEqual($0.element, window.element) }
            // Still the size it was snapped to. Its position has changed by being dragged.
            let snapped = previous.flatMap {
                abs($0.result.width - state.start.width) <= 3 && abs($0.result.height - state.start.height) <= 3
                    ? $0 : nil
            }

            if let target = state.target,
               let frame = target.action.frame(current: current, visible: target.visible, gap: CGFloat(self.gap)) {
                self.apply(target.action, step: 0, window: window, pid: state.pid, from: state.start,
                           snapped: snapped, to: frame, in: target.visible)
            } else if let snapped {
                // Dragged off a snapped position: give back the old size, under the pointer.
                let size = snapped.original.size
                let grab = (state.down.x - state.start.minX) / max(state.start.width, 1)
                if window.canResize { window.setSize(size) }
                window.setPosition(CGPoint(x: release.x - grab * size.width, y: current.minY))
                self.memory.removeAll { CFEqual($0.element, window.element) }
            }
        }
    }
}

/// The translucent preview of where a dragged window will land.
@MainActor
private final class Footprint {
    private var window: NSWindow?

    func show(_ frame: CGRect) {
        let window = self.window ?? make()
        self.window = window
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
    }

    private func make() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.level = .floating
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 10
        box.borderWidth = 2
        box.borderColor = .controlAccentColor
        box.fillColor = .controlAccentColor.withAlphaComponent(0.2)
        window.contentView = box
        return window
    }
}
