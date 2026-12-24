import AppKit
import Core
import UniformTypeIdentifiers

/// Looks apps up by bundle ID. Nothing here knows about any particular app.
@MainActor
enum AppCatalog {
    struct App: Identifiable {
        var id: String
        var name: String
    }

    static func url(_ bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    static func icon(_ bundleID: String) -> NSImage? {
        url(bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// The name this Mac has for the app, or nil if it isn't installed.
    static func installedName(_ bundleID: String) -> String? {
        url(bundleID).map { FileManager.default.displayName(atPath: $0.path) }
    }

    static func running() -> [App] {
        var seen: Set<String> = [AppInfo.bundleID]
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, seen.insert(id).inserted else { return nil }
                return make(id, app.localizedName)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Lets the user pick any app. Only its bundle ID and name are kept.
    static func choose() -> App? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Add"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier
        else { return nil }
        return make(id, url.deletingPathExtension().lastPathComponent)
    }

    private static func make(_ id: String, _ name: String?) -> App? {
        guard ProfileValidator.isValidBundleID(id) else { return nil }
        let name = String((name ?? id).prefix(ProfileValidator.maxNameLength))
        return App(id: id, name: ProfileValidator.isValidName(name) ? name : String(id.prefix(100)))
    }
}
