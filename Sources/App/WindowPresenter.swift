import AppKit
import SwiftUI

/// Plain AppKit windows: opening SwiftUI scenes from a menu bar app is unreliable.
@MainActor
final class WindowPresenter: NSObject, NSWindowDelegate {
    private var open: [String: NSWindow] = [:]

    private var onClose: [String: () -> Void] = [:]

    func show<Content: View>(id: String, title: String, resizable: Bool = false, keepExisting: Bool = false,
                             onClose closed: (() -> Void)? = nil,
                             @ViewBuilder content: () -> Content) {
        if keepExisting, let window = open[id] {
            NSApp.activate(ignoringOtherApps: true)
            return window.makeKeyAndOrderFront(nil)
        }
        close(id: id)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content()))
        window.title = title
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        window.isReleasedWhenClosed = false
        if resizable {
            // The content draws its own header, behind a clear title bar.
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.setContentSize(NSSize(width: 920, height: 660))
        }
        window.center()
        window.delegate = self
        open[id] = window
        onClose[id] = closed
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close(id: String) {
        open[id]?.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let id = open.first(where: { $0.value === window })?.key else { return }
        window.contentViewController = nil
        open[id] = nil
        onClose.removeValue(forKey: id)?()
    }
}
