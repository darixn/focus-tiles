import CoreGraphics

/// A window action. Rectangles are in Accessibility coordinates (top-left origin, y down).
public enum SnapAction: String, CaseIterable, Sendable, Codable {
    case leftHalf, rightHalf, topHalf, bottomHalf, centerHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, centerTwoThirds, lastTwoThirds
    case firstFourth, secondFourth, thirdFourth, lastFourth, firstThreeFourths, lastThreeFourths
    case topLeftSixth, topCenterSixth, topRightSixth, bottomLeftSixth, bottomCenterSixth, bottomRightSixth
    case eighth1, eighth2, eighth3, eighth4, eighth5, eighth6, eighth7, eighth8
    case ninth1, ninth2, ninth3, ninth4, ninth5, ninth6, ninth7, ninth8, ninth9
    case maximize, almostMaximize, maximizeHeight, smaller, larger, center
    case moveLeft, moveRight, moveUp, moveDown
    case nextDisplay, previousDisplay, restore

    public enum Group: String, CaseIterable, Sendable {
        case halves = "Halves", quarters = "Quarters", thirds = "Thirds", fourths = "Fourths"
        case sixths = "Sixths", eighths = "Eighths", ninths = "Ninths"
        case size = "Size", move = "Move"
    }

    public var group: Group {
        switch self {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf, .centerHalf: return .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .quarters
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .centerTwoThirds, .lastTwoThirds:
            return .thirds
        case .firstFourth, .secondFourth, .thirdFourth, .lastFourth, .firstThreeFourths, .lastThreeFourths:
            return .fourths
        case .topLeftSixth, .topCenterSixth, .topRightSixth,
             .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth: return .sixths
        case .eighth1, .eighth2, .eighth3, .eighth4, .eighth5, .eighth6, .eighth7, .eighth8: return .eighths
        case .ninth1, .ninth2, .ninth3, .ninth4, .ninth5, .ninth6, .ninth7, .ninth8, .ninth9: return .ninths
        case .maximize, .almostMaximize, .maximizeHeight, .smaller, .larger: return .size
        case .center, .moveLeft, .moveRight, .moveUp, .moveDown, .nextDisplay, .previousDisplay, .restore:
            return .move
        }
    }

    public var title: String {
        // "topLeftSixth" -> "Top Left Sixth", "ninth3" -> "Ninth 3"
        var out = ""
        for character in rawValue {
            if out.isEmpty {
                out += character.uppercased()
            } else if character.isUppercase || character.isNumber {
                out += " " + String(character)
            } else {
                out.append(character)
            }
        }
        return out
    }

    /// Position on a grid, as fractions. Nil for actions that depend on the current window.
    private func cell(step: Int, portrait: Bool) -> FractionRect? {
        func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> FractionRect {
            FractionRect(x: x, y: y, width: w, height: h)
        }
        /// A slice along the long side of the screen.
        func slice(_ start: Double, _ length: Double) -> FractionRect {
            portrait ? r(0, start, 1, length) : r(start, 0, length, 1)
        }
        func grid(_ index: Int, columns: Int, rows: Int) -> FractionRect {
            r(Double(index % columns) / Double(columns), Double(index / columns) / Double(rows),
              1 / Double(columns), 1 / Double(rows))
        }
        // Repeating a half or quarter cycles its size: 1/2, 2/3, 1/3.
        let size = [0.5, 2.0 / 3, 1.0 / 3][step % 3]
        let third = 1.0 / 3

        switch self {
        case .leftHalf: return r(0, 0, size, 1)
        case .rightHalf: return r(1 - size, 0, size, 1)
        case .topHalf: return r(0, 0, 1, size)
        case .bottomHalf: return r(0, 1 - size, 1, size)
        case .centerHalf: return r(0.25, 0, 0.5, 1)
        case .topLeft: return r(0, 0, size, 0.5)
        case .topRight: return r(1 - size, 0, size, 0.5)
        case .bottomLeft: return r(0, 0.5, size, 0.5)
        case .bottomRight: return r(1 - size, 0.5, size, 0.5)
        case .firstThird: return slice(0, third)
        case .centerThird: return slice(third, third)
        case .lastThird: return slice(2 * third, third)
        case .firstTwoThirds: return slice(0, 2 * third)
        case .centerTwoThirds: return slice(third / 2, 2 * third)
        case .lastTwoThirds: return slice(third, 2 * third)
        case .firstFourth: return slice(0, 0.25)
        case .secondFourth: return slice(0.25, 0.25)
        case .thirdFourth: return slice(0.5, 0.25)
        case .lastFourth: return slice(0.75, 0.25)
        case .firstThreeFourths: return slice(0, 0.75)
        case .lastThreeFourths: return slice(0.25, 0.75)
        case .topLeftSixth: return grid(0, columns: 3, rows: 2)
        case .topCenterSixth: return grid(1, columns: 3, rows: 2)
        case .topRightSixth: return grid(2, columns: 3, rows: 2)
        case .bottomLeftSixth: return grid(3, columns: 3, rows: 2)
        case .bottomCenterSixth: return grid(4, columns: 3, rows: 2)
        case .bottomRightSixth: return grid(5, columns: 3, rows: 2)
        case .eighth1, .eighth2, .eighth3, .eighth4, .eighth5, .eighth6, .eighth7, .eighth8:
            return grid(Int(rawValue.dropFirst(6))! - 1, columns: 4, rows: 2)
        case .ninth1, .ninth2, .ninth3, .ninth4, .ninth5, .ninth6, .ninth7, .ninth8, .ninth9:
            return grid(Int(rawValue.dropFirst(5))! - 1, columns: 3, rows: 3)
        case .maximize: return r(0, 0, 1, 1)
        case .almostMaximize: return r(0.05, 0.05, 0.9, 0.9)
        default: return nil
        }
    }

    /// Whether pressing again should try the next size.
    public var cycles: Bool {
        [.leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeft, .topRight, .bottomLeft, .bottomRight].contains(self)
    }

    /// The frame this action gives a window. `gap` separates tiles and keeps them off the edges.
    /// Display moves and restore are not geometry on one screen, so they return nil.
    public func frame(current: CGRect, visible: CGRect, step: Int = 0, gap: CGFloat = 0) -> CGRect? {
        if let cell = cell(step: step, portrait: visible.height > visible.width) {
            var rect = ScreenGeometry.rect(for: cell, in: visible)
            guard gap > 0 else { return rect }
            // A full gap at the screen edge, half on each side of a shared edge.
            let left = cell.x < 0.001 ? gap : gap / 2
            let top = cell.y < 0.001 ? gap : gap / 2
            let right = cell.x + cell.width > 0.999 ? gap : gap / 2
            let bottom = cell.y + cell.height > 0.999 ? gap : gap / 2
            rect = CGRect(x: rect.minX + left, y: rect.minY + top,
                          width: rect.width - left - right, height: rect.height - top - bottom)
            return rect
        }

        var rect = current
        switch self {
        case .maximizeHeight:
            rect.origin.y = visible.minY + gap
            rect.size.height = visible.height - 2 * gap
        case .smaller, .larger:
            let delta: CGFloat = self == .larger ? 30 : -30
            // Never shrink past a quarter of the screen, unless it is already smaller.
            let width = max(min(current.width + delta, visible.width), min(current.width, visible.width / 4))
            let height = max(min(current.height + delta, visible.height), min(current.height, visible.height / 4))
            rect = CGRect(x: current.midX - width / 2, y: current.midY - height / 2, width: width, height: height)
        case .center:
            rect.origin = CGPoint(x: visible.midX - current.width / 2, y: visible.midY - current.height / 2)
        case .moveLeft:
            rect.origin = CGPoint(x: visible.minX, y: visible.midY - current.height / 2)
        case .moveRight:
            rect.origin = CGPoint(x: visible.maxX - current.width, y: visible.midY - current.height / 2)
        case .moveUp:
            rect.origin = CGPoint(x: visible.midX - current.width / 2, y: visible.minY)
        case .moveDown:
            rect.origin = CGPoint(x: visible.midX - current.width / 2, y: visible.maxY - current.height)
        default:
            return nil
        }
        return ScreenGeometry.keepOnScreen(rect, in: visible).integral
    }
}

/// Which action a drag to the edge of the screen asks for.
public enum SnapZones {
    static let edge: CGFloat = 6
    /// Along a side edge, this far from a corner gives the top or bottom half.
    static let nearCorner: CGFloat = 150
    static let corner: CGFloat = 24

    /// `screen` is the whole display, `previous` the zone the pointer was in just before.
    public static func action(at p: CGPoint, screen: CGRect, previous: SnapAction?) -> SnapAction? {
        let left = p.x <= screen.minX + edge, right = p.x >= screen.maxX - 1 - edge
        let top = p.y <= screen.minY + edge, bottom = p.y >= screen.maxY - 1 - edge
        let fromTop = p.y - screen.minY, fromBottom = screen.maxY - p.y
        let fromLeft = p.x - screen.minX, fromRight = screen.maxX - p.x

        if (left && fromTop <= corner) || (top && fromLeft <= corner) { return .topLeft }
        if (right && fromTop <= corner) || (top && fromRight <= corner) { return .topRight }
        if (left && fromBottom <= corner) || (bottom && fromLeft <= corner) { return .bottomLeft }
        if (right && fromBottom <= corner) || (bottom && fromRight <= corner) { return .bottomRight }
        if left || right {
            if fromTop <= nearCorner { return .topHalf }
            if fromBottom <= nearCorner { return .bottomHalf }
            return left ? .leftHalf : .rightHalf
        }
        if top { return .maximize }
        if bottom {
            switch Int(fromLeft / screen.width * 3) {
            case 0: return .firstThird
            case 2: return .lastThird
            default:
                // Coming from a side third into the middle widens it to two thirds.
                if previous == .firstThird || previous == .firstTwoThirds { return .firstTwoThirds }
                if previous == .lastThird || previous == .lastTwoThirds { return .lastTwoThirds }
                return .centerThird
            }
        }
        return nil
    }
}
