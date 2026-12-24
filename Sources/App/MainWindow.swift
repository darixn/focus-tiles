import Core
import SwiftUI

/// The app window, where everything is managed. The menu bar keeps only everyday actions.
struct MainWindowView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case layouts = "Layouts", snapping = "Snapping", dimming = "Dimming"
        case focus = "Focus", rules = "App Rules", displays = "Monitors", general = "General"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .layouts: return "square.grid.2x2.fill"
            case .snapping: return "rectangle.lefthalf.filled"
            case .dimming: return "circle.lefthalf.filled"
            case .focus: return "timer"
            case .rules: return "pin.fill"
            case .displays: return "display.2"
            case .general: return "gearshape.fill"
            }
        }
        var subtitle: String {
            switch self {
            case .layouts: return "Your window arrangements"
            case .snapping: return "Put the current window where you want it"
            case .dimming: return "Fade everything but the window in use"
            case .focus: return "Timed sessions without distractions"
            case .rules: return "Apps that always open in the same place"
            case .displays: return "What happens when monitors change"
            case .general: return "Startup, sharing and permissions"
            }
        }
    }

    @ObservedObject var model: AppModel
    @State private var pane: Pane

    init(model: AppModel, pane: Pane = .layouts) {
        self.model = model
        _pane = State(initialValue: pane)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !model.trusted {
                            banner("Accessibility access is missing.", action: "Grant Access…") {
                                model.showPermissionWindow()
                            }
                        }
                        if !model.notices.isEmpty {
                            banner(model.notices.joined(separator: "\n"), action: "Dismiss") {
                                model.dismissNotices()
                            }
                        }
                        switch pane {
                        case .layouts: LayoutsPane(model: model)
                        case .snapping: SnapPane(snap: model.snap, record: { model.editShortcut($0) })
                        case .dimming: DimPane(dimmer: model.dimmer)
                        case .focus: FocusPane(session: model.session)
                        case .rules: RulesPane(rules: model.rules)
                        case .displays: DisplaysPane(model: model)
                        case .general: GeneralPane(model: model)
                        }
                    }
                    .padding([.horizontal, .bottom], 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background)
        }
        .buttonStyle(.pill)
        .tint(Theme.accent)
        .frame(minWidth: 860, minHeight: 600)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.split.3x1.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.gradient))
                Text(AppInfo.name).font(.system(size: 14, weight: .bold))
            }
            .padding(.horizontal, 8)
            .padding(.top, 44)
            .padding(.bottom, 18)

            ForEach(Pane.allCases) { item in
                Button { pane = item } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon).frame(width: 18)
                        Text(item.rawValue).font(.system(size: 13, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(pane == item ? Color.white : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background {
                        if pane == item {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.gradient)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("Version \(AppInfo.version)")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(8)
        }
        .padding(.horizontal, 10)
        .frame(width: 190)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(pane.rawValue).font(.system(size: 24, weight: .bold))
            Text(pane.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 18)
    }

    private func banner(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.system(size: 12))
            Spacer()
            Button(action, action: perform)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
    }
}

private struct LayoutsPane: View {
    @ObservedObject var model: AppModel
    @State private var selection: UUID?

    private var selected: Layout? {
        model.layouts.first { $0.id == selection }
            ?? model.layouts.first { $0.id == model.active } ?? model.layouts.first
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.layouts) { layout in chip(layout) }
                Button { model.capture(replacing: nil) } label: {
                    Label("Save current windows", systemImage: "plus")
                }
                .disabled(!model.trusted)
            }
            .padding(1)
        }
        if let layout = selected {
            detail(layout)
        } else {
            Card {
                VStack(spacing: 8) {
                    Image(systemName: "rectangle.split.3x1").font(.system(size: 34)).foregroundStyle(Theme.accent)
                    Text("No layouts yet").font(.headline)
                    Text("Arrange your windows, then save them.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            }
        }
    }

    private func chip(_ layout: Layout) -> some View {
        let isSelected = selected?.id == layout.id
        return Button { selection = layout.id } label: {
            HStack(spacing: 6) {
                if model.active == layout.id { Circle().fill(.green).frame(width: 6, height: 6) }
                Text(layout.name).font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(isSelected ? Theme.accent.opacity(0.18) : Theme.card))
            .overlay(Capsule().strokeBorder(isSelected ? Theme.accent : Theme.stroke))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func detail(_ layout: Layout) -> some View {
        let windows = layout.windows(for: model.displaySetup)
        let own = layout.hasArrangement(for: model.displaySetup)

        Card {
            SettingRow(title: layout.name,
                       detail: "\(windows.count) window\(windows.count == 1 ? "" : "s") · "
                           + (own ? "arranged for these monitors" : "shared arrangement")) {
                Button { model.restore(layout) } label: {
                    Label(model.restoring == layout.id ? "Restoring…" : "Apply", systemImage: "play.fill")
                }
                .buttonStyle(.primaryPill)
                .disabled(!model.trusted)
            }
            let displays = Array(Set(windows.map(\.display))).sorted()
            ForEach(displays, id: \.self) { display in
                if displays.count > 1 || display > 0 {
                    Text("Display \(display + 1)").font(.caption).foregroundStyle(.secondary)
                }
                MonitorPreview(windows: windows.filter { $0.display == display }, display: display)
            }
            HStack(spacing: 8) {
                Button { model.edit(layout) } label: { Label("Edit", systemImage: "slider.horizontal.3") }
                Button { model.capture(replacing: layout) } label: {
                    Label("Re-capture", systemImage: "camera.viewfinder")
                }
                .disabled(!model.trusted)
                Button { model.rename(layout) } label: { Label("Rename", systemImage: "pencil") }
                Spacer()
                Button { model.delete(layout) } label: { Label("Delete", systemImage: "trash") }
                    .buttonStyle(.destructivePill)
            }
        }

        Card(title: "Options") {
            SettingRow(title: "Keyboard shortcut", detail: "Applies this layout from any app.") {
                Button(layout.hotkey?.label ?? "Set shortcut") { model.editHotkey(layout) }
            }
            Divider()
            SettingRow(title: "Separate arrangement for these monitors",
                       detail: DisplaySetup.label(for: model.displaySetup)) {
                if own {
                    Button("Remove") { model.removeArrangement(layout) }
                } else {
                    Button("Save current windows") { model.capture(replacing: layout, separate: true) }
                        .disabled(!model.trusted)
                }
            }
        }
    }
}

/// A picture of one monitor with its tiles.
private struct MonitorPreview: View {
    let windows: [WindowSlot]
    let display: Int

    var body: some View {
        let screens = NSScreen.screens
        let size = (display < screens.count ? screens[display] : screens.first)?.visibleFrame.size
            ?? CGSize(width: 16, height: 9)
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Theme.screen)
            .aspectRatio(size.width / max(size.height, 1), contentMode: .fit)
            .overlay {
                GeometryReader { area in
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                        let f = window.frame
                        TileFace(window: window, selected: false)
                            .padding(2)
                            .frame(width: f.width * area.size.width, height: f.height * area.size.height)
                            .position(x: (f.x + f.width / 2) * area.size.width,
                                      y: (f.y + f.height / 2) * area.size.height)
                    }
                }
                .padding(5)
            }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 2))
            .frame(maxWidth: .infinity, maxHeight: 280)
    }
}

/// How one window looks in a preview or the editor.
struct TileFace: View {
    let window: WindowSlot
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            shape.fill(Theme.card)
            shape.fill(Theme.accent.opacity(selected ? 0.35 : 0.12))
            shape.strokeBorder(Theme.accent.opacity(selected ? 1 : 0.55), lineWidth: selected ? 2 : 1)
            VStack(spacing: 4) {
                if let icon = AppCatalog.icon(window.bundleID) {
                    Image(nsImage: icon).resizable().frame(width: 28, height: 28)
                }
                Text(window.appName).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .padding(2)
        }
        .clipShape(shape)
    }
}

private struct SnapPane: View {
    @ObservedObject var snap: SnapController
    let record: (SnapAction) -> Void

    var body: some View {
        Card {
            SwitchRow(title: "Window snapping", detail: "Shortcuts and menu actions for the window in front.",
                      isOn: $snap.enabled)
            Divider()
            SwitchRow(title: "Snap by dragging",
                      detail: "Drag to a screen edge or corner. Turn off macOS edge tiling in Desktop & Dock.",
                      isOn: $snap.dragEnabled)
                .disabled(!snap.enabled)
            Divider()
            SettingRow(title: "Gap between windows") {
                Picker("Gap", selection: $snap.gap) {
                    ForEach([0, 5, 10, 20], id: \.self) { Text($0 == 0 ? "None" : "\($0) pt").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 230)
            }
            ForEach(snap.ignored.sorted(), id: \.self) { id in
                Divider()
                SettingRow(title: AppCatalog.installedName(id) ?? id, detail: "Ignored by snapping") {
                    Button("Stop ignoring") { snap.toggleIgnored(id) }
                }
            }
        }

        ForEach(SnapAction.Group.allCases, id: \.self) { group in
            Card(title: group.rawValue) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 8)], spacing: 8) {
                    ForEach(SnapAction.allCases.filter { $0.group == group }, id: \.self) { action in
                        Button { record(action) } label: { cell(action) }.buttonStyle(.plain)
                    }
                }
            }
        }
        HStack {
            Text("Click a position to change its shortcut.").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Reset shortcuts") { snap.resetShortcuts() }
        }
    }

    private func cell(_ action: SnapAction) -> some View {
        HStack(spacing: 10) {
            SnapGlyph(action: action)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(snap.shortcuts[action]?.label ?? "No shortcut")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(snap.shortcuts[action] == nil ? .tertiary : .secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised.opacity(0.6)))
        .contentShape(Rectangle())
    }
}

/// A tiny screen showing where the action puts a window, computed by the same code that does it.
private struct SnapGlyph: View {
    let action: SnapAction

    private static let symbols: [SnapAction: String] = [
        .smaller: "minus", .larger: "plus", .restore: "arrow.uturn.backward",
        .nextDisplay: "arrow.right.to.line", .previousDisplay: "arrow.left.to.line",
    ]

    var body: some View {
        let screen = CGRect(x: 0, y: 0, width: 36, height: 24)
        let window = CGRect(x: 10, y: 7, width: 16, height: 10)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(Theme.screen)
            if let symbol = Self.symbols[action] {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: screen.width, height: screen.height)
            } else if let target = action.frame(current: window, visible: screen) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.gradient)
                    .frame(width: max(target.width - 2, 2), height: max(target.height - 2, 2))
                    .offset(x: target.minX + 1, y: target.minY + 1)
            }
        }
        .frame(width: screen.width, height: screen.height)
    }
}

private struct DimPane: View {
    @ObservedObject var dimmer: FocusDimmer

    var body: some View {
        Card {
            SwitchRow(title: "Dim other windows", detail: "Everything behind the window you're using fades.",
                      isOn: $dimmer.enabled)
            Divider()
            SwitchRow(title: "Glow around the active window", detail: "A violet edge marks where you are.",
                      isOn: $dimmer.glow)
        }
        Card(title: "Strength") {
            illustration
            HStack(spacing: 12) {
                Image(systemName: "sun.max.fill").foregroundStyle(.secondary)
                Slider(value: $dimmer.strength, in: 0.05...0.9)
                Image(systemName: "moon.fill").foregroundStyle(.secondary)
                Text("\(Int((dimmer.strength * 100).rounded()))%")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
        }
        .disabled(!dimmer.enabled)
        .opacity(dimmer.enabled ? 1 : 0.75)
    }

    /// Three mock windows, dimmed as much as the real ones will be.
    private var illustration: some View {
        ZStack {
            Theme.screen
            HStack(spacing: 10) {
                mockWindow
                Color.clear
                mockWindow
            }
            .padding(20)
            Color.black.opacity(dimmer.strength)
            mockWindow.frame(width: 220).padding(.vertical, 12)
                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var mockWindow: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 7, height: 7) }
            }
            ForEach([0.9, 0.6, 0.75], id: \.self) { width in
                Capsule().fill(Color.primary.opacity(0.14)).frame(height: 6)
                    .scaleEffect(x: width, anchor: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
    }
}

private struct DisplaysPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Card(title: "Connected now") {
            arrangement
            Text(DisplaySetup.label(for: model.displaySetup))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        Card {
            SettingRow(title: "When these monitors connect",
                       detail: "Plug in or unplug a monitor to choose for another setup.") {
                Picker("Layout", selection: Binding(
                    get: { model.layoutID(forSetup: model.displaySetup) },
                    set: { model.assign($0, toSetup: model.displaySetup) })) {
                    Text("Keep the current one").tag(UUID?.none)
                    ForEach(model.layouts) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .labelsHidden()
                .frame(width: 200)
            }
        }
    }

    /// The monitors drawn where macOS has them, to scale.
    private var arrangement: some View {
        let frames = NSScreen.screens.map(\.frame)
        let union = frames.reduce(frames.first ?? .zero) { $0.union($1) }
        return GeometryReader { area in
            let scale = min(area.size.width / max(union.width, 1), area.size.height / max(union.height, 1))
            let left = (area.size.width - union.width * scale) / 2
            ForEach(Array(frames.enumerated()), id: \.offset) { index, frame in
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.accent.opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.accent))
                    .overlay(Text("\(index + 1)").font(.system(size: 18, weight: .bold, design: .rounded)))
                    .padding(2)
                    .frame(width: frame.width * scale, height: frame.height * scale)
                    .position(x: left + (frame.midX - union.minX) * scale, y: (union.maxY - frame.midY) * scale)
            }
        }
        .frame(height: 170)
    }
}

private struct GeneralPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Card(title: "Startup") {
            SwitchRow(title: "Launch at login", isOn: Binding(
                get: { model.launchesAtLogin },
                set: { model.setLaunchAtLogin($0) }))
        }
        Card(title: "Sharing") {
            SettingRow(title: "Layouts file", detail: "Move your layouts to another Mac. You preview before importing.") {
                HStack(spacing: 8) {
                    Button("Import") { model.importProfile() }
                    Button("Export") { model.exportProfile() }.disabled(model.layouts.isEmpty)
                }
            }
        }
        Card(title: "Focus modes") {
            SettingRow(title: "Switch layouts with a Focus",
                       detail: "In System Settings › Focus, choose a Focus, then Add Filter and pick this app.") {
                Button("Open Focus Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        Card(title: "Permissions") {
            SettingRow(title: "Accessibility", detail: "Needed to read, move and resize windows.") {
                if model.trusted {
                    Label("Allowed", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.green)
                } else {
                    Button("Grant Access…") { model.showPermissionWindow() }.buttonStyle(.primaryPill)
                }
            }
        }
    }
}

private struct FocusPane: View {
    @ObservedObject var session: FocusSession

    var body: some View {
        Card {
            VStack(spacing: 14) {
                Text(session.isRunning ? session.clock : "\(session.minutes):00")
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gradient)
                if session.isRunning {
                    Button { session.stop() } label: { Label("End session", systemImage: "stop.fill") }
                } else {
                    Button { session.start() } label: { Label("Start session", systemImage: "play.fill") }
                        .buttonStyle(.primaryPill)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        Card(title: "Session") {
            SettingRow(title: "Length") {
                Picker("Length", selection: $session.minutes) {
                    ForEach(FocusSession.durations, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 330)
            }
            .disabled(session.isRunning)
            Divider()
            SettingRow(title: "Dimming during a session") {
                Slider(value: $session.strength, in: 0.3...0.95).frame(width: 220)
            }
        }
        Card(title: "Hidden during a session") {
            if session.blocked.isEmpty {
                Text("Add the apps that distract you. They stay hidden until the session ends.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            ForEach(session.blocked, id: \.self) { id in
                AppRow(bundleID: id, name: AppCatalog.installedName(id) ?? id, detail: nil) {
                    Button("Remove") { session.unblock(id) }
                }
            }
            AddAppMenu(title: "Add app") { session.block($0.id) }
        }
    }
}

private struct RulesPane: View {
    @ObservedObject var rules: AppRules
    @State private var problem: String?

    var body: some View {
        Card {
            Text("Put an app's window where you want it, then add the app. Each new window it opens goes there.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            ForEach(rules.rules) { rule in
                Divider()
                AppRow(bundleID: rule.bundleID, name: rule.appName, detail: place(rule)) {
                    HStack(spacing: 8) {
                        Button("Use current position") {
                            problem = rules.remember(bundleID: rule.bundleID, name: rule.appName)
                        }
                        Button("Remove") { rules.remove(rule.bundleID) }.buttonStyle(.destructivePill)
                    }
                }
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            AddAppMenu(title: "Add rule") { problem = rules.remember(bundleID: $0.id, name: $0.name) }
        }
    }

    private func place(_ rule: AppRule) -> String {
        let f = rule.frame
        let parts = [f.width, f.height, f.x].map { Int(($0 * 100).rounded()) }
        return "Display \(rule.display + 1) · \(parts[0])% wide, \(parts[1])% tall, \(parts[2])% from the left"
    }
}

private struct AppRow<Control: View>: View {
    let bundleID: String
    let name: String
    let detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 10) {
            if let icon = AppCatalog.icon(bundleID) {
                Image(nsImage: icon).resizable().frame(width: 28, height: 28)
            }
            SettingRow(title: name, detail: detail) { control }
        }
    }
}

private struct AddAppMenu: View {
    let title: String
    let add: (AppCatalog.App) -> Void

    var body: some View {
        Menu(title) {
            ForEach(AppCatalog.running()) { app in
                Button(app.name) { add(app) }
            }
            Divider()
            Button("Other App…") {
                if let app = AppCatalog.choose() { add(app) }
            }
        }
        .fixedSize()
    }
}
