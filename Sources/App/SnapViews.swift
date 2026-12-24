import Core
import SwiftUI

struct SnapMenu: View {
    @ObservedObject var snap: SnapController

    var body: some View {
        Menu("Window Snapping") {
            Toggle("Enable Snapping", isOn: $snap.enabled)
            Toggle("Snap by Dragging", isOn: $snap.dragEnabled).disabled(!snap.enabled)
            if let app = snap.frontApp, let id = app.bundleIdentifier {
                Toggle("Ignore \(app.localizedName ?? id)", isOn: Binding(
                    get: { snap.ignored.contains(id) },
                    set: { _ in snap.toggleIgnored(id) }))
            }
            Divider()
            ForEach(SnapAction.Group.allCases, id: \.self) { group in
                Menu(group.rawValue) {
                    ForEach(SnapAction.allCases.filter { $0.group == group }, id: \.self) { action in
                        Button(snap.shortcuts[action].map { "\(action.title)   \($0.label)" } ?? action.title) {
                            snap.perform(action)
                        }
                    }
                }
                .disabled(!snap.enabled)
            }
        }
    }
}

