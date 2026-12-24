import AppKit
import Combine
import Core
import SwiftUI
import UniformTypeIdentifiers
import os

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var layouts: [Layout] = []
    @Published private(set) var trusted = Permission.isTrusted
    @Published private(set) var notices: [String] = []
    @Published private(set) var restoring: UUID?
    /// State of this Mac, not part of the profile.
    @Published private(set) var active = UserDefaults.standard.string(forKey: "activeLayout").flatMap(UUID.init) {
        didSet { UserDefaults.standard.set(active?.uuidString, forKey: "activeLayout") }
    }

    @Published private(set) var launchesAtLogin = LoginItem.isOn

    /// The layout to restore when the displays change to a given setup. State of this Mac.
    @Published private(set) var displayLayouts =
        UserDefaults.standard.dictionary(forKey: "displayLayouts") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(displayLayouts, forKey: "displayLayouts") }
    }
    @Published private(set) var displaySetup = AppModel.currentDisplaySetup()
    private var displayObserver: NSObjectProtocol?
    private var displayTask: Task<Void, Never>?

    let snap = SnapController()
    let dimmer: FocusDimmer
    let session: FocusSession
    let rules = AppRules()

    private let store = LayoutStore()
    private var canSave = true
    private var snapObserver: AnyCancellable?
    private var restoreTask: Task<Void, Never>?
    private var permissionTimer: Timer?
    private let windows = WindowPresenter()
    private let hotkeys = HotkeyCenter()

    /// `preview` fills the model with sample data and starts nothing, for drawing screenshots.
    init(preview: Bool = false) {
        let dimmer = FocusDimmer()
        self.dimmer = dimmer
        session = FocusSession(dimmer: dimmer)
        #if DEBUG
        if preview {
            layouts = Self.sampleLayouts()
            active = layouts.first?.id
            trusted = true
            return
        }
        #endif
        AXWindow.configureTimeout()
        let loaded = store.load()
        layouts = loaded.profile.layouts
        canSave = loaded.canSave
        if let warning = loaded.warning { notices = [warning] }
        hotkeys.onPress = { [weak self] target in
            guard let self else { return }
            switch target {
            case .layout(let id):
                if let layout = self.layouts.first(where: { $0.id == id }) { self.restore(layout) }
            case .snap(let action):
                self.snap.perform(action)
            }
        }
        snap.shortcutsChanged = { [weak self] in self?.registerHotkeys() }
        // The menu toggle changes which hotkeys should exist. The publisher fires before the
        // value is stored, so act on the next turn of the main queue.
        snapObserver = snap.$enabled.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.registerHotkeys() } }
        registerHotkeys()
        rules.isPaused = { [weak self] in self?.restoring != nil }
        rules.start()
        FocusRequest.handler = { [weak self] id in
            guard let self, let layout = self.layouts.first(where: { $0.id == id }) else { return }
            self.restore(layout)
        }
        // Opening the app again while it runs shows the window.
        AppDelegate.reopen = { [weak self] in self?.showMainWindow() }
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }

        // There is no notification for permission changes, so poll. It also catches revocation.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPermission() }
        }
        if !trusted {
            DispatchQueue.main.async { [weak self] in self?.showPermissionWindow() }
        }
    }

    private func refreshPermission() {
        let now = Permission.isTrusted
        if now != trusted { trusted = now }
        // Picks up apps that weren't ready to be watched.
        rules.refresh()
        // Login Items can also be changed in System Settings.
        let login = LoginItem.isOn
        if login != launchesAtLogin { launchesAtLogin = login }
    }

    /// While the app window is open the app behaves like a normal one, with a Dock icon.
    func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        windows.show(id: "main", title: AppInfo.name, resizable: true, keepExisting: true,
                     onClose: { NSApp.setActivationPolicy(.accessory) }) {
            MainWindowView(model: self)
        }
    }

    func showPermissionWindow() {
        windows.show(id: "permission", title: "Accessibility Permission") {
            PermissionView(model: self)
        }
    }

    // MARK: Restore

    func restore(_ layout: Layout) {
        refreshPermission()
        guard trusted else { return showPermissionWindow() }
        restoreTask?.cancel()
        restoring = layout.id
        active = layout.id
        notices = []
        restoreTask = Task {
            await hideOtherApps()
            var current = layout
            current.windows = layout.windows(for: Self.currentDisplaySetup())
            let result = await RestoreEngine.restore(current)
            // Again, for anything a superseded restore launched late. This uses whichever
            // layout is active now, which may no longer be this one.
            await hideOtherApps()
            guard !Task.isCancelled else { return }
            notices = result
            restoring = nil
        }
    }

    private func hideOtherApps() async {
        guard let active else { return }
        await AppHider.hide(Visibility.bundleIDsToHide(selecting: active, in: layouts,
                                                        setup: Self.currentDisplaySetup()))
    }

    func dismissNotices() { notices = [] }

    // MARK: Capture

    /// Pass an existing layout to overwrite what it uses on the current monitors. With
    /// `separate`, these monitors get their own arrangement and the others keep theirs.
    func capture(replacing existing: Layout?, separate: Bool = false) {
        refreshPermission()
        guard trusted else { return showPermissionWindow() }
        let setup = Self.currentDisplaySetup()
        let own = existing.map { separate || $0.hasArrangement(for: setup) } ?? false
        let title = existing.map {
            own ? "Save \($0.name) for \(DisplaySetup.label(for: setup))" : "Re-capture \($0.name)"
        } ?? "Save Layout"
        Task { [weak self] in
            // Read the windows before showing ours, so it doesn't disturb their order.
            let items = await Capture.visibleWindows()
            self?.windows.show(id: "capture", title: title) {
                CaptureView(
                    items: items,
                    name: existing?.name ?? "",
                    nameProblem: { [weak self] in self?.problem(withName: $0, for: existing?.id) },
                    save: { [weak self] name, slots in
                        self?.save(name: name, slots: slots, replacing: existing, setup: own ? setup : nil)
                        self?.windows.close(id: "capture")
                    },
                    cancel: { [weak self] in self?.windows.close(id: "capture") })
            }
        }
    }

    func removeArrangement(_ layout: Layout) {
        var updated = layouts
        guard let index = updated.firstIndex(where: { $0.id == layout.id }) else { return }
        updated[index].setArrangement(nil, for: Self.currentDisplaySetup())
        commit(updated)
    }

    func problem(withName name: String, for id: UUID?) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ProfileValidator.isValidName(name) { return "Enter a name of up to 100 characters." }
        if layouts.contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return "Another layout has that name."
        }
        return nil
    }

    private func save(name: String, slots: [WindowSlot], replacing existing: Layout?, setup: String?) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = layouts
        if let existing, let index = updated.firstIndex(where: { $0.id == existing.id }) {
            updated[index].name = name
            if let setup {
                updated[index].setArrangement(slots, for: setup)
            } else {
                updated[index].windows = slots
            }
        } else {
            updated.append(Layout(name: name, windows: slots))
        }
        commit(updated)
    }

    // MARK: Manage

    func rename(_ layout: Layout) {
        let alert = NSAlert()
        alert.messageText = "Rename “\(layout.name)”"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = layout.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let problem = problem(withName: field.stringValue, for: layout.id) { return showError(problem) }
        var updated = layouts
        guard let index = updated.firstIndex(where: { $0.id == layout.id }) else { return }
        updated[index].name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        commit(updated)
    }

    func delete(_ layout: Layout) {
        let alert = NSAlert()
        alert.messageText = "Delete “\(layout.name)”?"
        alert.informativeText = "This can't be undone."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        commit(layouts.filter { $0.id != layout.id })
    }

    // MARK: Hotkeys

    private func registerHotkeys() {
        // Layouts first, so they win if a snap shortcut is the same.
        var items = layouts.compactMap { layout in
            layout.hotkey.map { (HotkeyTarget.layout(layout.id), $0) }
        }
        if snap.enabled {
            items += SnapAction.allCases.compactMap { action in
                snap.shortcuts[action].map { (HotkeyTarget.snap(action), $0) }
            }
        }
        for target in hotkeys.register(items) {
            let name: String
            switch target {
            case .layout(let id): name = layouts.first { $0.id == id }?.name ?? "a layout"
            case .snap(let action): name = action.title
            }
            let notice = "The shortcut for \(name) is taken by something else."
            if !notices.contains(notice) { notices.append(notice) }
        }
    }

    // MARK: Displays

    private static func currentDisplaySetup() -> String {
        DisplaySetup.key(for: NSScreen.screens.map(\.frame.size))
    }

    func layoutID(forSetup setup: String) -> UUID? {
        displayLayouts[setup].flatMap(UUID.init)
    }

    func assign(_ id: UUID?, toSetup setup: String) {
        displayLayouts[setup] = id?.uuidString
    }

    /// Plugging in a display sends several notifications, and sleep can drop one briefly,
    /// so wait for things to settle. The same notification also fires when the Dock moves,
    /// which the unchanged setup filters out.
    private func displaysChanged() {
        displayTask?.cancel()
        displayTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            let setup = Self.currentDisplaySetup()
            // No displays at all means asleep, not a new setup.
            guard !setup.isEmpty, setup != self.displaySetup else { return }
            self.displaySetup = setup
            // The layout chosen for these monitors, or else the current one if it has
            // its own arrangement for them.
            let chosen = self.layoutID(forSetup: setup).flatMap { id in self.layouts.first { $0.id == id } }
            let current = self.layouts.first { $0.id == self.active && $0.hasArrangement(for: setup) }
            guard Permission.isTrusted, let layout = chosen ?? current else { return }
            self.restore(layout)
        }
    }

    // MARK: Snapping

    func editShortcut(_ action: SnapAction) {
        windows.show(id: "hotkey", title: "Shortcut for \(action.title)",
                     onClose: { [weak self] in self?.registerHotkeys() }) {
            HotkeyRecorderView(
                current: snap.shortcuts[action],
                choose: { [weak self] in self?.setShortcut($0, for: action) },
                cancel: { [weak self] in self?.windows.close(id: "hotkey") })
        }
        hotkeys.unregisterAll()
    }

    private func setShortcut(_ hotkey: Hotkey?, for action: SnapAction) -> String? {
        if let hotkey {
            if let layout = layouts.first(where: { $0.hotkey?.isSameShortcut(as: hotkey) == true }) {
                return "\(layout.name) already uses \(hotkey.label)."
            }
            if let other = snap.shortcuts.first(where: { $0.key != action && $0.value.isSameShortcut(as: hotkey) }) {
                return "\(other.key.title) already uses \(hotkey.label)."
            }
        }
        snap.setShortcut(hotkey, for: action)
        windows.close(id: "hotkey")
        return nil
    }

    func editHotkey(_ layout: Layout) {
        windows.show(id: "hotkey", title: "Shortcut for \(layout.name)",
                     onClose: { [weak self] in self?.registerHotkeys() }) {
            HotkeyRecorderView(
                current: layout.hotkey,
                choose: { [weak self] in self?.setHotkey($0, for: layout.id) },
                cancel: { [weak self] in self?.windows.close(id: "hotkey") })
        }
        // Unregister while recording, so existing shortcuts can be typed into the recorder.
        hotkeys.unregisterAll()
    }

    private func setHotkey(_ hotkey: Hotkey?, for id: UUID) -> String? {
        var updated = layouts
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return "That layout is gone." }
        if let hotkey {
            if let other = layouts.first(where: { $0.id != id && $0.hotkey?.isSameShortcut(as: hotkey) == true }) {
                return "\(other.name) already uses \(hotkey.label)."
            }
            if snap.enabled, let used = snap.shortcuts.first(where: { $0.value.isSameShortcut(as: hotkey) }) {
                return "Snapping (\(used.key.title)) already uses \(hotkey.label)."
            }
            // Try to take it before saving, then release it again.
            let taken = !hotkeys.register([(.layout(id), hotkey)]).isEmpty
            hotkeys.unregisterAll()
            if taken { return "\(hotkey.label) is in use by something else." }
        }
        updated[index].hotkey = hotkey
        commit(updated)
        // Closing re-registers everything.
        windows.close(id: "hotkey")
        return nil
    }

    // MARK: Editor

    func edit(_ layout: Layout) {
        let screens = Screens.visibleFrames()
        guard !screens.isEmpty else { return }
        let setup = Self.currentDisplaySetup()
        let own = layout.hasArrangement(for: setup)
        let title = own ? "Edit \(layout.name) for \(DisplaySetup.label(for: setup))" : "Edit \(layout.name)"
        windows.show(id: "editor", title: title) {
            EditorView(
                windows: layout.windows(for: setup), screens: screens,
                save: { [weak self] slots in
                    guard let self else { return }
                    var updated = self.layouts
                    if let index = updated.firstIndex(where: { $0.id == layout.id }) {
                        if own {
                            updated[index].setArrangement(slots, for: setup)
                        } else {
                            updated[index].windows = slots
                        }
                        self.commit(updated)
                    }
                    self.windows.close(id: "editor")
                },
                cancel: { [weak self] in self?.windows.close(id: "editor") })
        }
    }

    // MARK: Import and export

    func exportProfile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(AppInfo.name) Layouts.json"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ProfileValidator.encode(Profile(layouts: layouts)).write(to: url, options: .atomic)
        } catch {
            showError("The layouts could not be exported. \(error.localizedDescription)")
        }
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let incoming: [Layout]
        do {
            incoming = try LayoutStore.readUntrusted(url).layouts
        } catch let error as ValidationError {
            return showError("The file was not imported. \(error.description)")
        } catch {
            return showError("The file could not be read.")
        }
        windows.show(id: "import", title: "Import Layouts") {
            ImportPreviewView(
                layouts: incoming,
                add: { [weak self] in self?.finishImport(incoming, replacing: false) },
                replace: { [weak self] in self?.finishImport(incoming, replacing: true) },
                cancel: { [weak self] in self?.windows.close(id: "import") })
        }
    }

    private func finishImport(_ incoming: [Layout], replacing: Bool) {
        windows.close(id: "import")
        if replacing {
            do {
                try store.backUp()
            } catch {
                return showError("Nothing was replaced, because your current layouts could not be backed up.")
            }
            commit(incoming)
        } else {
            let result = ProfileMerge.adding(incoming, to: layouts)
            commit(result.layouts)
            notices += result.droppedHotkeys.map { "\($0): its shortcut was already in use, so it has none." }
        }
    }

    // MARK: Login item

    func setLaunchAtLogin(_ on: Bool) {
        if let notice = LoginItem.set(on) { notices.append(notice) }
        launchesAtLogin = LoginItem.isOn
    }

    private func commit(_ updated: [Layout]) {
        guard canSave else { return showError("Saving is off because the layouts file couldn't be read.") }
        do {
            try store.save(Profile(layouts: updated))
            layouts = updated
            let kept = displayLayouts.filter { entry in updated.contains { $0.id.uuidString == entry.value } }
            if kept != displayLayouts { displayLayouts = kept }
            if !updated.contains(where: { $0.id == active }) { active = nil }
            registerHotkeys()
        } catch {
            Logger.app("store").error("Save failed: \(String(describing: error), privacy: .public)")
            showError("The layout could not be saved. \(error)")
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    #if DEBUG
    /// Built from whatever is running, so that no app is named here.
    private static func sampleLayouts() -> [Layout] {
        let frames = [(0.0, 0.0, 0.314, 1.0), (0.314, 0, 0.438, 1), (0.752, 0, 0.248, 0.56), (0.752, 0.56, 0.248, 0.44)]
        let apps = Snapshot.apps.isEmpty ? AppCatalog.running() : Snapshot.apps
        let slots = zip(apps, frames).map { app, f in
            WindowSlot(bundleID: app.id, appName: app.name, order: 0, display: 0,
                       frame: FractionRect(x: f.0, y: f.1, width: f.2, height: f.3))
        }
        return [Layout(name: "Main", hotkey: Hotkey(keyCode: 18, modifiers: ["control", "command"]), windows: slots),
                Layout(name: "Writing", windows: Array(slots.prefix(2)))]
    }
    #endif
}
