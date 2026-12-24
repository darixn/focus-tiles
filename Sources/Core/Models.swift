import Foundation

/// A rectangle as fractions of a screen's visible frame, origin at the top left, y down.
public struct FractionRect: Codable, Equatable, Sendable {
    public var x, y, width, height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct WindowSlot: Codable, Equatable, Sendable {
    public var bundleID: String
    /// Only used in notices, e.g. when the app isn't installed.
    public var appName: String
    /// Front-to-back position among this app's captured windows, 0 is frontmost.
    public var order: Int
    /// 0 is the primary display.
    public var display: Int
    public var frame: FractionRect

    public init(bundleID: String, appName: String, order: Int, display: Int, frame: FractionRect) {
        self.bundleID = bundleID
        self.appName = appName
        self.order = order
        self.display = display
        self.frame = frame
    }
}

/// A global shortcut: a virtual key code plus modifier names.
public struct Hotkey: Codable, Equatable, Sendable {
    public var keyCode: Int
    public var modifiers: [String]

    public init(keyCode: Int, modifiers: [String]) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Modifier order doesn't matter.
    public func isSameShortcut(as other: Hotkey) -> Bool {
        keyCode == other.keyCode && Set(modifiers) == Set(other.modifiers)
    }
}

/// Where a layout's windows go on one particular set of monitors.
public struct Arrangement: Codable, Equatable, Sendable {
    /// A `DisplaySetup` key, such as "1512x982".
    public var setup: String
    public var windows: [WindowSlot]

    public init(setup: String, windows: [WindowSlot]) {
        self.setup = setup
        self.windows = windows
    }
}

public struct Layout: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var hotkey: Hotkey?
    /// Used on any monitor setup without its own arrangement.
    public var windows: [WindowSlot]
    /// Absent rather than empty when there are none. New in schema version 2.
    public var arrangements: [Arrangement]?

    public init(id: UUID = UUID(), name: String, hotkey: Hotkey? = nil, windows: [WindowSlot],
                arrangements: [Arrangement]? = nil) {
        self.id = id
        self.name = name
        self.hotkey = hotkey
        self.windows = windows
        self.arrangements = arrangements
    }

    public func hasArrangement(for setup: String) -> Bool {
        arrangements?.contains { $0.setup == setup } == true
    }

    public func windows(for setup: String) -> [WindowSlot] {
        arrangements?.first { $0.setup == setup }?.windows ?? windows
    }

    /// Passing nil removes the setup's own arrangement.
    public mutating func setArrangement(_ windows: [WindowSlot]?, for setup: String) {
        var list = arrangements ?? []
        list.removeAll { $0.setup == setup }
        if let windows { list.append(Arrangement(setup: setup, windows: windows)) }
        arrangements = list.isEmpty ? nil : list
    }

    /// Every window in every arrangement.
    public var allWindows: [WindowSlot] {
        windows + (arrangements ?? []).flatMap(\.windows)
    }
}

public struct Profile: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var layouts: [Layout]

    public init(layouts: [Layout] = []) {
        self.schemaVersion = Self.currentSchemaVersion
        self.layouts = layouts
    }
}
