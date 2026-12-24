import AppKit
import Carbon.HIToolbox
import Core

/// Global shortcuts through Carbon's RegisterEventHotKey: a public API that needs no extra
/// permission and, unlike an NSEvent global monitor, consumes the keystroke.
enum HotkeyTarget: Hashable {
    case layout(UUID)
    case snap(SnapAction)
}

@MainActor
final class HotkeyCenter {
    var onPress: ((HotkeyTarget) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var ids: [UInt32: HotkeyTarget] = [:]
    private var handlerInstalled = false

    /// Replaces all registrations. Returns the ones that couldn't be taken.
    func register(_ items: [(HotkeyTarget, Hotkey)]) -> [HotkeyTarget] {
        installHandler()
        unregisterAll()
        var failed: [HotkeyTarget] = []
        var next: UInt32 = 1
        for (target, hotkey) in items {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(hotkey.keyCode), Self.carbonFlags(hotkey.modifiers),
                                             EventHotKeyID(signature: 0x544C_4553, id: next),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                ids[next] = target
                next += 1
            } else {
                failed.append(target)
            }
        }
        return failed
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        ids = [:]
    }

    private func pressed(_ number: UInt32) {
        if let target = ids[number] { onPress?(target) }
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // A C callback can't capture, so self travels through userData. This object lives
        // as long as the app does.
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let userData else { return noErr }
            let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
            let number = id.id
            MainActor.assumeIsolated { center.pressed(number) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    private static func carbonFlags(_ names: [String]) -> UInt32 {
        var flags = 0
        if names.contains("command") { flags |= cmdKey }
        if names.contains("control") { flags |= controlKey }
        if names.contains("option") { flags |= optionKey }
        if names.contains("shift") { flags |= shiftKey }
        return UInt32(flags)
    }
}

extension Hotkey {
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var names: [String] = []
        if flags.contains(.control) { names.append("control") }
        if flags.contains(.option) { names.append("option") }
        if flags.contains(.shift) { names.append("shift") }
        if flags.contains(.command) { names.append("command") }
        guard names.contains("command") || names.contains("control") else { return nil }
        self.init(keyCode: Int(event.keyCode), modifiers: names)
    }

    /// For example ⌃⌥1, using the current keyboard layout.
    var label: String {
        let symbols = [("control", "⌃"), ("option", "⌥"), ("shift", "⇧"), ("command", "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + keyName
    }

    private var keyName: String {
        let special: [Int: String] = [
            kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[keyCode] { return name }

        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "Key \(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { raw in
            UCKeyTranslate(raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(keyCode),
                           UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, 4, &length, &characters)
        }
        guard status == noErr, length > 0 else { return "Key \(keyCode)" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
