import Core
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var reopen: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { Self.reopen?() }
        return false
    }
}

@main
enum Launcher {
    @MainActor
    static func main() {
        #if DEBUG
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot"), flag + 1 < arguments.count {
            return Snapshot.run(into: URL(filePath: arguments[flag + 1]),
                                bundleIDs: Array(arguments.dropFirst(flag + 2)))
        }
        #endif
        MainApp.main()
    }
}

struct MainApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: !model.trusted || !model.notices.isEmpty
                  ? "exclamationmark.triangle" : "rectangle.split.3x1")
        }
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if !model.trusted {
            Text("Accessibility access is missing")
            Button("Grant Access…") { model.showPermissionWindow() }
            Divider()
        }

        if model.layouts.isEmpty {
            Text("No saved layouts")
        }
        ForEach(model.layouts) { layout in
            // A Toggle is how a menu item gets a checkmark. Choosing the active
            // layout again restores it again.
            Toggle(title(layout), isOn: Binding(
                get: { model.active == layout.id },
                set: { _ in model.restore(layout) }))
            .disabled(!model.trusted)
        }

        if !model.notices.isEmpty {
            Divider()
            ForEach(model.notices, id: \.self) { Text($0) }
            Button("Dismiss") { model.dismissNotices() }
        }

        Divider()
        Button("Save Current Windows as Layout…") { model.capture(replacing: nil) }
            .disabled(!model.trusted)
        Button("Open \(AppInfo.name)…") { model.showMainWindow() }
            .keyboardShortcut(",")

        Divider()
        SnapMenu(snap: model.snap)
        DimMenu(dimmer: model.dimmer)
        SessionMenu(session: model.session)

        Divider()
        Button("Quit \(AppInfo.name)") { NSApp.terminate(nil) }
    }

    private func title(_ layout: Layout) -> String {
        var title = layout.name
        if model.restoring == layout.id { title += " (restoring…)" }
        if let hotkey = layout.hotkey { title += "   \(hotkey.label)" }
        return title
    }
}
