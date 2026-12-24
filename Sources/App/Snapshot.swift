#if DEBUG
import AppKit
import SwiftUI

/// `swift run App --snapshot <folder>` draws each screen to a PNG with sample data, without
/// touching saved layouts, hotkeys or permissions. Debug builds only.
@MainActor
enum Snapshot {
    static func run(into folder: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let model = AppModel(preview: true)
        for appearance in [NSAppearance.Name.darkAqua, .aqua] {
            let suffix = appearance == .aqua ? "-light" : ""
            for pane in MainWindowView.Pane.allCases {
                draw(MainWindowView(model: model, pane: pane), CGSize(width: 900, height: 640),
                     appearance, folder.appending(path: "\(pane.rawValue.lowercased())\(suffix).png"))
            }
        }
        let windows = model.layouts.first?.windows ?? []
        draw(EditorView(windows: windows, screens: Screens.visibleFrames(), save: { _ in }, cancel: {}),
             CGSize(width: 1000, height: 600), .darkAqua, folder.appending(path: "editor.png"))
    }

    private static func draw(_ view: some View, _ size: CGSize, _ appearance: NSAppearance.Name, _ url: URL) {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: view)
        window.contentView = host
        window.setContentSize(size)
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
