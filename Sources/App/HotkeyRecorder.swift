import AppKit
import Core
import SwiftUI

struct HotkeyRecorderView: View {
    let current: Hotkey?
    /// Returns why the shortcut can't be used, or nil once it has been saved.
    let choose: (Hotkey?) -> String?
    let cancel: () -> Void
    @State private var problem: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Press the new shortcut. It needs ⌘ or ⌃.")
            Text("Current: \(current?.label ?? "none")").foregroundStyle(.secondary)
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Button("Remove") { problem = choose(nil) }.disabled(current == nil)
                Spacer()
                Button("Cancel", action: cancel)
            }
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .themed()
        .onAppear {
            // A local monitor only sees keys sent to this app.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 {
                    cancel()
                } else if let hotkey = Hotkey(event: event) {
                    problem = choose(hotkey)
                } else {
                    problem = "Include ⌘ or ⌃."
                }
                return nil
            }
        }
        .onDisappear(perform: stopListening)
    }

    private func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
