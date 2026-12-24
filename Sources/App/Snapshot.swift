#if DEBUG
import AppKit
import SwiftUI

/// `swift run App --snapshot <folder> [bundle IDs]` draws each screen to a PNG with sample
/// data, without touching saved layouts, hotkeys or permissions. The sample apps are the ones
/// given, or else whatever is running. Debug builds only.
@MainActor
enum Snapshot {
    /// Set while drawing, so that no overlay or event monitor is started.
    static var active = false
    static var apps: [AppCatalog.App] = []

    static func run(into folder: URL, bundleIDs: [String]) {
        active = true
        apps = bundleIDs.compactMap { id in
            AppCatalog.installedName(id).map { AppCatalog.App(id: id, name: $0.replacingOccurrences(of: ".app", with: "")) }
        }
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
        // Twice the point size, for sharp images.
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
