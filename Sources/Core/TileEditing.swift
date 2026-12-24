/// Editor math, all in fractions of the visible frame.
public enum TileEditing {
    public struct Edges: OptionSet, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let left = Edges(rawValue: 1)
        public static let right = Edges(rawValue: 2)
        public static let top = Edges(rawValue: 4)
        public static let bottom = Edges(rawValue: 8)
    }

    /// Lines that edges catch on. A nil threshold turns snapping off.
    public struct Snap: Sendable {
        public var xLines: [Double]
        public var yLines: [Double]
        public var x: Double?
        public var y: Double?

        public init(others: [FractionRect], x: Double?, y: Double?) {
            let grid = [0, 0.25, 1.0 / 3, 0.5, 2.0 / 3, 0.75, 1]
            // Neighbours first, so that they win over a grid line at the same distance.
            xLines = others.flatMap { [$0.x, $0.x + $0.width] } + grid
            yLines = others.flatMap { [$0.y, $0.y + $0.height] } + grid
            self.x = x
            self.y = y
        }
    }

    public static let minimumSize = 0.05

    /// How far to shift so that one of `edges` lands on a line.
    private static func correction(_ edges: [Double], _ lines: [Double], _ threshold: Double?) -> Double {
        guard let threshold else { return 0 }
        var best: Double?
        for edge in edges {
            for line in lines where abs(line - edge) <= threshold {
                if best == nil || abs(line - edge) < abs(best!) { best = line - edge }
            }
        }
        return best ?? 0
    }

    public static func move(_ rect: FractionRect, dx: Double, dy: Double, snap: Snap) -> FractionRect {
        var x = rect.x + dx
        var y = rect.y + dy
        x += correction([x, x + rect.width], snap.xLines, snap.x)
        y += correction([y, y + rect.height], snap.yLines, snap.y)
        return FractionRect(x: min(max(x, 0), max(0, 1 - rect.width)),
                            y: min(max(y, 0), max(0, 1 - rect.height)),
                            width: rect.width, height: rect.height)
    }

    public static func resize(_ rect: FractionRect, edges: Edges, dx: Double, dy: Double,
                              snap: Snap) -> FractionRect {
        var left = rect.x, right = rect.x + rect.width
        var top = rect.y, bottom = rect.y + rect.height
        let minWidth = min(minimumSize, rect.width), minHeight = min(minimumSize, rect.height)

        func moved(_ edge: Double, _ delta: Double, _ lines: [Double], _ threshold: Double?) -> Double {
            let target = edge + delta
            return target + correction([target], lines, threshold)
        }
        if edges.contains(.left) {
            left = min(max(moved(left, dx, snap.xLines, snap.x), 0), right - minWidth)
        }
        if edges.contains(.right) {
            right = max(min(moved(right, dx, snap.xLines, snap.x), 1), left + minWidth)
        }
        if edges.contains(.top) {
            top = min(max(moved(top, dy, snap.yLines, snap.y), 0), bottom - minHeight)
        }
        if edges.contains(.bottom) {
            bottom = max(min(moved(bottom, dy, snap.yLines, snap.y), 1), top + minHeight)
        }
        return FractionRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Touching edges don't count, nor do slivers under half a percent.
    public static func overlaps(_ a: FractionRect, _ b: FractionRect) -> Bool {
        let width = min(a.x + a.width, b.x + b.width) - max(a.x, b.x)
        let height = min(a.y + a.height, b.y + b.height) - max(a.y, b.y)
        return width > 0.005 && height > 0.005
    }
}

public enum Preset: String, CaseIterable, Sendable {
    case leftThird = "Left Third", centerThird = "Center Third", rightThird = "Right Third"
    case leftHalf = "Left Half", rightHalf = "Right Half", topHalf = "Top Half", bottomHalf = "Bottom Half"
    case topLeft = "Top Left Quarter", topRight = "Top Right Quarter"
    case bottomLeft = "Bottom Left Quarter", bottomRight = "Bottom Right Quarter"
    case fullHeight = "Full Height"

    public func apply(to rect: FractionRect) -> FractionRect {
        let third = 1.0 / 3
        func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> FractionRect {
            FractionRect(x: x, y: y, width: w, height: h)
        }
        switch self {
        case .leftThird: return r(0, 0, third, 1)
        case .centerThird: return r(third, 0, third, 1)
        case .rightThird: return r(2 * third, 0, third, 1)
        case .leftHalf: return r(0, 0, 0.5, 1)
        case .rightHalf: return r(0.5, 0, 0.5, 1)
        case .topHalf: return r(0, 0, 1, 0.5)
        case .bottomHalf: return r(0, 0.5, 1, 0.5)
        case .topLeft: return r(0, 0, 0.5, 0.5)
        case .topRight: return r(0.5, 0, 0.5, 0.5)
        case .bottomLeft: return r(0, 0.5, 0.5, 0.5)
        case .bottomRight: return r(0.5, 0.5, 0.5, 0.5)
        case .fullHeight: return r(rect.x, 0, rect.width, 1)
        }
    }
}
