import Core
import SwiftUI

struct CaptureView: View {
    let items: [CaptureItem]
    @State var name: String
    let nameProblem: (String) -> String?
    let save: (String, [WindowSlot]) -> Void
    let cancel: () -> Void
    @State private var excluded: Set<UUID> = []

    private var chosen: [WindowSlot] {
        items.filter { !excluded.contains($0.id) }.compactMap(\.slot)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty {
                Text("No windows found on this Space.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items) { item in
                        Toggle(isOn: Binding(
                            get: { item.slot != nil && !excluded.contains(item.id) },
                            set: { if $0 { excluded.remove(item.id) } else { excluded.insert(item.id) } })
                        ) {
                            VStack(alignment: .leading) {
                                Text(item.title.isEmpty ? item.appName : "\(item.appName) — \(item.title)")
                                    .lineLimit(1)
                                if let note = item.note {
                                    Text(note).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(item.slot == nil)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 280)

            TextField("Layout name", text: $name)
            if !name.isEmpty, let problem = nameProblem(name) {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
            if chosen.count > ProfileValidator.maxWindows {
                Text("A layout holds up to \(ProfileValidator.maxWindows) windows.")
                    .font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Save") { save(name, chosen) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.primaryPill)
                    .disabled(chosen.isEmpty || chosen.count > ProfileValidator.maxWindows
                              || nameProblem(name) != nil)
            }
        }
        .padding(20)
        .frame(width: 480)
        .themed()
    }
}

struct PermissionView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.trusted {
                Label("Accessibility access is on. You can close this window.", systemImage: "checkmark.circle.fill")
            } else {
                Text("\(AppInfo.name) needs Accessibility access to read, move and resize windows.")
                Text("Turn it on under Privacy & Security › Accessibility.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Add to List") { Permission.request() }
                    Button("Open System Settings") { Permission.openSettings() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 440, alignment: .leading)
        .themed()
    }
}
