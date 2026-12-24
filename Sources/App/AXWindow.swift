import AppKit
import ApplicationServices
import Core

/// Thin wrapper over one Accessibility element. AXUIElement is not Sendable, so these
/// values stay inside the AppWorker actor that created them.
struct AXWindow {
    let element: AXUIElement

    enum ReadError: Error { case unreadable(AXError) }

    static func configureTimeout() {
        // Set on the system-wide element, this applies to every request from this process.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.5)
    }

    /// Standard windows of an app, front to back. Only the current Space is visible to this API.
    static func standardWindows(pid: pid_t) throws -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        if error == .noValue { return [] }
        guard error == .success, let elements = value as? [AXUIElement] else {
            throw ReadError.unreadable(error)
        }
        return elements.map(AXWindow.init).filter(\.isStandard)
    }

    var isStandard: Bool {
        guard string(kAXRoleAttribute) == kAXWindowRole else { return false }
        // Some apps report a minimized window with a dialog subrole.
        return string(kAXSubroleAttribute) == kAXStandardWindowSubrole || isMinimized
    }

    /// Only for showing in the capture checklist. Never stored or logged.
    var title: String { string(kAXTitleAttribute) ?? "" }
    var isMinimized: Bool { bool(kAXMinimizedAttribute) }
    // Not in the public headers, but widely used and read through the public API.
    var isFullScreen: Bool { bool("AXFullScreen") }
    var canMove: Bool { isSettable(kAXPositionAttribute) }
    var canResize: Bool { isSettable(kAXSizeAttribute) }

    /// In Accessibility coordinates (top-left origin).
    var frame: CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let p = axValue(kAXPositionAttribute), AXValueGetValue(p, .cgPoint, &origin),
              let s = axValue(kAXSizeAttribute), AXValueGetValue(s, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func setPosition(_ point: CGPoint) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    func setSize(_ size: CGSize) {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
    }

    /// Moves and resizes once, keeping the window on screen if a minimum size gets in the way.
    func place(_ rect: CGRect, pid: pid_t, in visible: CGRect) {
        let pause = EnhancedUIPause(pid: pid)
        defer { pause.restore() }
        let resizable = canResize
        if resizable { setSize(rect.size) }
        setPosition(rect.origin)
        if resizable { setSize(rect.size) }
        if let now = frame, !visible.insetBy(dx: -2, dy: -2).contains(now) {
            setPosition(ScreenGeometry.keepOnScreen(now, in: visible).origin)
        }
    }

    func unminimize() {
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    }

    func exitFullScreen() {
        AXUIElementSetAttributeValue(element, "AXFullScreen" as CFString, kCFBooleanFalse)
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    private func copy(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return error == .success ? value : nil
    }

    private func string(_ attribute: String) -> String? { copy(attribute) as? String }
    private func bool(_ attribute: String) -> Bool { copy(attribute) as? Bool ?? false }

    private func axValue(_ attribute: String) -> AXValue? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }

    private func isSettable(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        let error = AXUIElementIsAttributeSettable(element, attribute as CFString, &settable)
        return error == .success && settable.boolValue
    }
}

/// Some apps animate or ignore resizes while this attribute is on. Switch it off for the
/// duration of a move and put it back afterwards.
struct EnhancedUIPause {
    private let app: AXUIElement
    private let wasOn: Bool
    private static let attribute = "AXEnhancedUserInterface" as CFString

    init(pid: pid_t) {
        app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(app, Self.attribute, &value)
        wasOn = value as? Bool ?? false
        if wasOn { AXUIElementSetAttributeValue(app, Self.attribute, kCFBooleanFalse) }
    }

    func restore() {
        if wasOn { AXUIElementSetAttributeValue(app, Self.attribute, kCFBooleanTrue) }
    }
}
