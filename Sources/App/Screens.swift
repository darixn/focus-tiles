import AppKit
import Core

/// Visible frames in Accessibility coordinates, primary display first.
/// Read fresh each time, so a display that was unplugged is simply gone.
enum Screens {
    @MainActor
    static func visibleFrames() -> [CGRect] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        return screens.map { ScreenGeometry.flip($0.visibleFrame, primaryHeight: primary.frame.height) }
    }
}
