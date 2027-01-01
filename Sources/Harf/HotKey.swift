import Carbon.HIToolbox

enum Shortcut: String, CaseIterable, Identifiable {
    case controlOptionH, optionSpace, commandShiftD, off

    var id: String { rawValue }

    var symbols: String? {
        switch self {
        case .controlOptionH: "⌃⌥H"
        case .optionSpace: "⌥Space"
        case .commandShiftD: "⇧⌘D"
        case .off: nil
        }
    }

    fileprivate var key: (code: Int, modifiers: Int)? {
        switch self {
        case .controlOptionH: (kVK_ANSI_H, controlKey | optionKey)
        case .optionSpace: (kVK_Space, optionKey)
        case .commandShiftD: (kVK_ANSI_D, cmdKey | shiftKey)
        case .off: nil
        }
    }
}

/// A system-wide shortcut. Carbon hot keys need no permission, unlike event taps.
final class HotKey {
    private var reference: EventHotKeyRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Returns false when another app already owns the shortcut.
    func register(_ shortcut: Shortcut) -> Bool {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        guard let key = shortcut.key else { return true }
        let id = EventHotKeyID(signature: 0x48_41_52_46, id: 1)  // "HARF"
        return RegisterEventHotKey(
            UInt32(key.code), UInt32(key.modifiers), id, GetApplicationEventTarget(), 0, &reference
        ) == noErr
    }
}
