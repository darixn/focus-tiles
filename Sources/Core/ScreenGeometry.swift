import CoreGraphics

/// The only place that converts between coordinate systems.
///
/// AppKit (NSScreen): origin at the bottom left of the primary display, y up.
/// Accessibility (AXUIElement): origin at the top left of the primary display, y down.
public enum ScreenGeometry {
    /// Converts in either direction; the flip is its own inverse.
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// `window` and `visible` are both in Accessibility coordinates.
    /// A window that hangs off the screen is pulled back inside it.
    public static func fraction(of window: CGRect, in visible: CGRect) -> FractionRect {
        guard visible.width > 0, visible.height > 0 else {
            return FractionRect(x: 0, y: 0, width: 1, height: 1)
        }
        let width = min(max(window.width / visible.width, 0.01), 1)
        let height = min(max(window.height / visible.height, 0.01), 1)
        let x = min(max((window.minX - visible.minX) / visible.width, 0), 1 - width)
        let y = min(max((window.minY - visible.minY) / visible.height, 0), 1 - height)
        return FractionRect(x: x, y: y, width: width, height: height)
    }

    /// Edges are rounded, not sizes, so that adjacent tiles meet without gaps.
    public static func rect(for fraction: FractionRect, in visible: CGRect) -> CGRect {
        let left = (visible.minX + fraction.x * visible.width).rounded()
        let right = (visible.minX + (fraction.x + fraction.width) * visible.width).rounded()
        let top = (visible.minY + fraction.y * visible.height).rounded()
        let bottom = (visible.minY + (fraction.y + fraction.height) * visible.height).rounded()
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Moves a window (without resizing it) so it is as far inside `visible` as it can be.
    public static func keepOnScreen(_ window: CGRect, in visible: CGRect) -> CGRect {
        var result = window
        result.origin.x = max(visible.minX, min(window.minX, visible.maxX - window.width))
        result.origin.y = max(visible.minY, min(window.minY, visible.maxY - window.height))
        return result
    }

    /// The display holding most of the window, or the primary if it is on none.
    public static func displayIndex(of window: CGRect, among visibleFrames: [CGRect]) -> Int {
        var best = 0
        var bestArea: CGFloat = 0
        for (index, frame) in visibleFrames.enumerated() {
            let overlap = frame.intersection(window)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > bestArea {
                best = index
                bestArea = area
            }
        }
        return best
    }
}
