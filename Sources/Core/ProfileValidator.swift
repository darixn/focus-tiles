import Foundation

public struct ValidationError: Error, Equatable, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// Strict reading of profile JSON. Used for the local file now and for import later,
/// so everything here assumes the input is hostile.
public enum ProfileValidator {
    public static let maxBytes = 1_000_000
    public static let maxLayouts = 100
    public static let maxWindows = 50
    public static let maxNameLength = 100
    public static let maxArrangements = 20
    static let modifierNames: Set<String> = ["command", "control", "option", "shift"]

    public static func decode(_ data: Data) throws -> Profile {
        guard data.count <= maxBytes else { throw ValidationError("The file is too large.") }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ValidationError("The file is not a JSON object.")
        }

        // Check the version first, so a newer file is reported as newer rather than malformed.
        guard let version = root["schemaVersion"] as? Int else {
            throw ValidationError("schemaVersion is missing or not a whole number.")
        }
        guard (1...Profile.currentSchemaVersion).contains(version) else {
            throw ValidationError("Schema version \(version) is not supported.")
        }

        try checkKeys(root, version: version)

        var profile: Profile
        do {
            profile = try JSONDecoder().decode(Profile.self, from: data)
        } catch {
            throw ValidationError("A value is missing or has the wrong type.")
        }
        // Version 1 is version 2 without arrangements.
        profile.schemaVersion = Profile.currentSchemaVersion
        try validate(profile)
        return profile
    }

    public static func encode(_ profile: Profile) throws -> Data {
        try validate(profile)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(profile)
        guard data.count <= maxBytes else { throw ValidationError("The profile is too large.") }
        return data
    }

    /// Codable ignores keys it doesn't know, so they are rejected here.
    private static func checkKeys(_ root: [String: Any], version: Int) throws {
        func only(_ object: [String: Any], _ allowed: Set<String>, _ place: String) throws {
            if object.keys.contains(where: { !allowed.contains($0) }) {
                throw ValidationError("Unknown key in \(place).")
            }
        }
        func objects(_ value: Any?, _ place: String) throws -> [[String: Any]] {
            guard let list = value as? [[String: Any]] else {
                throw ValidationError("\(place) must be a list of objects.")
            }
            return list
        }

        func windows(_ value: Any?) throws {
            for window in try objects(value, "windows") {
                try only(window, ["bundleID", "appName", "order", "display", "frame"], "a window")
                if let frame = window["frame"] as? [String: Any] {
                    try only(frame, ["x", "y", "width", "height"], "a frame")
                }
            }
        }

        try only(root, ["schemaVersion", "layouts"], "the profile")
        for layout in try objects(root["layouts"], "layouts") {
            var allowed: Set<String> = ["id", "name", "hotkey", "windows"]
            if version >= 2 { allowed.insert("arrangements") }
            try only(layout, allowed, "a layout")
            if let hotkey = layout["hotkey"] as? [String: Any] {
                try only(hotkey, ["keyCode", "modifiers"], "a hotkey")
            }
            try windows(layout["windows"])
            if let value = layout["arrangements"], !(value is NSNull) {
                for arrangement in try objects(value, "arrangements") {
                    try only(arrangement, ["setup", "windows"], "an arrangement")
                    try windows(arrangement["windows"])
                }
            }
        }
    }

    public static func validate(_ profile: Profile) throws {
        guard profile.schemaVersion == Profile.currentSchemaVersion else {
            throw ValidationError("Unsupported schema version.")
        }
        guard profile.layouts.count <= maxLayouts else { throw ValidationError("Too many layouts.") }
        guard Set(profile.layouts.map(\.id)).count == profile.layouts.count else {
            throw ValidationError("Two layouts have the same id.")
        }
        let hotkeys = profile.layouts.compactMap(\.hotkey)
        for (index, hotkey) in hotkeys.enumerated() {
            guard !hotkeys[..<index].contains(where: { $0.isSameShortcut(as: hotkey) }) else {
                throw ValidationError("Two layouts have the same hotkey.")
            }
        }
        for layout in profile.layouts {
            guard isValidName(layout.name) else { throw ValidationError("A layout name is not valid.") }
            let arrangements = layout.arrangements ?? []
            guard arrangements.count <= maxArrangements else {
                throw ValidationError("A layout has too many monitor arrangements.")
            }
            guard arrangements.allSatisfy({ isValidSetup($0.setup) }),
                  Set(arrangements.map(\.setup)).count == arrangements.count
            else { throw ValidationError("A monitor setup is not valid.") }
            try validate(layout.windows)
            for arrangement in arrangements { try validate(arrangement.windows) }
            if let hotkey = layout.hotkey {
                guard (0...127).contains(hotkey.keyCode),
                      // Shift or Option alone would swallow ordinary typing.
                      hotkey.modifiers.contains("command") || hotkey.modifiers.contains("control"),
                      Set(hotkey.modifiers).count == hotkey.modifiers.count,
                      hotkey.modifiers.allSatisfy(modifierNames.contains)
                else { throw ValidationError("A hotkey is not valid.") }
            }
        }
    }

    private static func validate(_ windows: [WindowSlot]) throws {
        guard windows.count <= maxWindows else { throw ValidationError("A layout has too many windows.") }
        for window in windows {
            guard isValidBundleID(window.bundleID) else {
                throw ValidationError("A bundle ID is not valid.")
            }
            guard isValidName(window.appName) else { throw ValidationError("An app name is not valid.") }
            guard (0..<1000).contains(window.order), (0..<16).contains(window.display) else {
                throw ValidationError("A window order or display is out of range.")
            }
            guard isValidFrame(window.frame) else { throw ValidationError("A frame is out of range.") }
        }
    }

    /// One to sixteen "WIDTHxHEIGHT" sizes joined by "+".
    static func isValidSetup(_ key: String) -> Bool {
        key.utf8.count <= 200
            && key.range(of: "^[0-9]{1,5}x[0-9]{1,5}([+][0-9]{1,5}x[0-9]{1,5}){0,15}$",
                         options: .regularExpression) != nil
    }

    public static func isValidName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && name.count <= maxNameLength
            && name.utf8.count <= maxNameLength * 4
            && !name.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) && $0 != "\u{200D}" }
    }

    public static func isValidBundleID(_ id: String) -> Bool {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        return !id.isEmpty && id.count <= 255
            && !id.hasPrefix(".") && !id.hasSuffix(".") && !id.contains("..")
            && id.unicodeScalars.allSatisfy(allowed.contains)
    }

    static func isValidFrame(_ f: FractionRect) -> Bool {
        let slack = 0.0001
        return [f.x, f.y, f.width, f.height].allSatisfy(\.isFinite)
            && f.x >= 0 && f.y >= 0
            && f.width > 0 && f.height > 0
            && f.x + f.width <= 1 + slack
            && f.y + f.height <= 1 + slack
    }
}
