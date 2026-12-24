import AppKit
import SwiftUI

/// Marks the window in use: dims everything behind it, and/or draws a glow around it.
/// Public APIs only; no Screen Recording permission, since only window numbers, owners and
/// bounds are read. All overlays ignore the mouse.
@MainActor
final class FocusDimmer: ObservableObject {
    @Published var enabled = UserDefaults.standard.bool(forKey: "dimEnabled") {
        didSet { UserDefaults.standard.set(enabled, forKey: "dimEnabled"); configure() }
    }
    @Published var glow = UserDefaults.standard.bool(forKey: "glowEnabled") {
        didSet { UserDefaults.standard.set(glow, forKey: "glowEnabled"); configure() }
    }
    @Published var strength = UserDefaults.standard.object(forKey: "dimStrength") as? Double ?? 0.45 {
        didSet {
            UserDefaults.standard.set(strength, forKey: "dimStrength")
            applyAlpha()
        }
    }
    /// Set while a focus session runs. It dims regardless of the switch above.
    @Published var sessionStrength: Double? {
        didSet { applyAlpha(); configure() }
    }

    private var dimming: Bool { enabled || sessionStrength != nil }
    private var overlays: [NSWindow] = []
    private var border: NSWindow?
    private var lastBounds: CGRect?
    private var timer: Timer?
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.removeOverlays() }
        }
        configure()
    }

    private func configure() {
        timer?.invalidate()
        timer = nil
        if !dimming { removeOverlays() }
        if !glow { border?.orderOut(nil) }
        guard dimming || glow else { return }
        // Focus can move between windows of one app without any app-level notification.
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    private func applyAlpha() {
        overlays.forEach { $0.alphaValue = sessionStrength ?? strength }
    }

    private func removeOverlays() {
        overlays.forEach { $0.orderOut(nil) }
        overlays = []
    }

    private func update() {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String: Any]] ?? []
        guard let target = targetWindow(in: list) else {
            overlays.forEach { $0.orderOut(nil) }
            border?.orderOut(nil)
            return
        }
        let numbers = list.compactMap { $0[kCGWindowNumber as String] as? Int }
        guard let index = numbers.firstIndex(of: target.number) else { return }

        if dimming {
            if overlays.isEmpty { overlays = NSScreen.screens.map(makeOverlay) }
            // Reorder only when something has come between the window and the overlays.
            let below = Set(numbers.dropFirst(index + 1).prefix(overlays.count))
            if below != Set(overlays.map(\.windowNumber)) {
                overlays.forEach { $0.order(.below, relativeTo: target.number) }
            }
        }

        if glow {
            let window = border ?? makeBorder()
            border = window
            // While the window is being moved or resized the glow would trail it, so hide it.
            let settled = lastBounds == target.bounds
            lastBounds = target.bounds
            guard settled else { return window.orderOut(nil) }
            let primary = NSScreen.screens.first?.frame.height ?? 0
            let frame = CGRect(x: target.bounds.minX, y: primary - target.bounds.maxY,
                               width: target.bounds.width, height: target.bounds.height)
                .insetBy(dx: -GlowView.margin, dy: -GlowView.margin)
            if window.frame != frame { window.setFrame(frame, display: true) }
            if index == 0 || numbers[index - 1] != window.windowNumber {
                window.order(.above, relativeTo: target.number)
            }
        }
    }

    /// The focused window. Nil for the desktop.
    private func targetWindow(in list: [[String: Any]]) -> (number: Int, bounds: CGRect)? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let ours = [border?.windowNumber].compactMap { $0 } + overlays.map(\.windowNumber)
        let windows: [(number: Int, bounds: CGRect)] = list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  info[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                  let number = info[kCGWindowNumber as String] as? Int, !ours.contains(number),
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.width > 100, bounds.height > 80
            else { return nil }
            return (number, bounds)
        }
        // Our own windows count too, so the strength slider shows its effect as it moves.
        if app == .current { return windows.first { $0.number == NSApp.keyWindow?.windowNumber } }
        // Match the focused window by position, so a second window of the same app is dimmed
        // while a dialog above the focused one stays bright.
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.2)
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
           let value, CFGetTypeID(value) == AXUIElementGetTypeID(),
           let frame = AXWindow(element: value as! AXUIElement).frame,
           let match = windows.first(where: {
               abs($0.bounds.minX - frame.minX) < 2 && abs($0.bounds.minY - frame.minY) < 2
                   && abs($0.bounds.width - frame.width) < 2 && abs($0.bounds.height - frame.height) < 2
           }) {
            return match
        }
        return windows.first
    }

    private func makeClickThrough(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        return window
    }

    private func makeOverlay(for screen: NSScreen) -> NSWindow {
        let window = makeClickThrough(screen.frame)
        window.backgroundColor = .black
        window.alphaValue = sessionStrength ?? strength
        window.setFrame(screen.frame, display: false)
        return window
    }

    private func makeBorder() -> NSWindow {
        let window = makeClickThrough(.zero)
        window.backgroundColor = .clear
        window.contentView = GlowView()
        return window
    }
}

private final class GlowView: NSView {
    static let margin: CGFloat = 14

    override func draw(_ dirtyRect: NSRect) {
        let inner = bounds.insetBy(dx: Self.margin - 1.5, dy: Self.margin - 1.5)
        let path = NSBezierPath(roundedRect: inner, xRadius: 13, yRadius: 13)
        path.lineWidth = 3
        let color = NSColor(srgbRed: 0.55, green: 0.5, blue: 0.98, alpha: 1)
        let shadow = NSShadow()
        shadow.shadowColor = color
        shadow.shadowBlurRadius = 11
        shadow.set()
        color.setStroke()
        path.stroke()
        path.stroke()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }
}

struct DimMenu: View {
    @ObservedObject var dimmer: FocusDimmer

    var body: some View {
        Toggle("Dim Other Windows", isOn: $dimmer.enabled)
        Toggle("Glow Around Active Window", isOn: $dimmer.glow)
    }
}
