import Foundation

/// Adding imported layouts to the existing ones without overwriting anything.
public enum ProfileMerge {
    public struct Result: Sendable {
        public var layouts: [Layout]
        /// Names of added layouts that lost their hotkey because it was already in use.
        public var droppedHotkeys: [String]
    }

    public static func adding(_ incoming: [Layout], to existing: [Layout]) -> Result {
        var layouts = existing
        var dropped: [String] = []
        for var layout in incoming {
            if layouts.contains(where: { $0.id == layout.id }) { layout.id = UUID() }
            layout.name = uniqueName(layout.name, among: layouts.map(\.name))
            if let hotkey = layout.hotkey,
               layouts.contains(where: { $0.hotkey?.isSameShortcut(as: hotkey) == true }) {
                layout.hotkey = nil
                dropped.append(layout.name)
            }
            layouts.append(layout)
        }
        return Result(layouts: layouts, droppedHotkeys: dropped)
    }

    static func uniqueName(_ name: String, among names: [String]) -> String {
        func taken(_ candidate: String) -> Bool {
            names.contains { $0.localizedCaseInsensitiveCompare(candidate) == .orderedSame }
        }
        var candidate = name
        var number = 1
        while taken(candidate) {
            number += 1
            let suffix = " (\(number))"
            var base = name
            while !base.isEmpty, !ProfileValidator.isValidName(base + suffix) { base.removeLast() }
            candidate = base + suffix
        }
        return candidate
    }
}
