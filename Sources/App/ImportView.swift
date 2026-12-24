import Core
import SwiftUI

/// Shows everything an imported file would add before anything is changed.
struct ImportPreviewView: View {
    let layouts: [Layout]
    let add: () -> Void
    let replace: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This file contains \(layouts.count) layout(s).")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(layouts) { layout in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(layout.hotkey.map { "\(layout.name)   \($0.label)" } ?? layout.name)
                                .font(.headline)
                            ForEach(Array(layout.windows.enumerated()), id: \.offset) { _, window in
                                row(window)
                            }
                            ForEach(layout.arrangements ?? [], id: \.setup) { arrangement in
                                Text("On \(DisplaySetup.label(for: arrangement.setup))")
                                    .font(.subheadline.bold())
                                ForEach(Array(arrangement.windows.enumerated()), id: \.offset) { _, window in
                                    row(window)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 320)
            HStack {
                Button("Replace All Mine", role: .destructive, action: replace)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Add to Mine", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(layouts.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 580)
        .themed()
    }

    /// The name in the file is only a claim, so show the bundle ID and this Mac's own name for it.
    private func row(_ window: WindowSlot) -> some View {
        let installed = AppCatalog.installedName(window.bundleID)
        let f = window.frame
        let place = [f.x, f.y, f.width, f.height].map { "\(Int(($0 * 100).rounded()))%" }
        return VStack(alignment: .leading) {
            Text(installed ?? "\(window.appName) (not installed)")
            Text("\(window.bundleID) · left \(place[0]), top \(place[1]), \(place[2]) × \(place[3])"
                 + (window.display > 0 ? " · display \(window.display + 1)" : ""))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
