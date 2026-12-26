import AppKit
import Carbon.HIToolbox

@MainActor
protocol GlobalHotkeyServiceDelegate: AnyObject {
    func hotkeyServiceDidTrigger(_ shortcut: GlobalShortcut)
}

// File-scope C-compatible callback for Carbon event handler
private func hotkeyCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, let shortcut = GlobalShortcut(rawValue: id.id) else { return status }
    Task { @MainActor in
        GlobalHotkeyService.shared.delegate?.hotkeyServiceDidTrigger(shortcut)
    }
    return noErr
}

@MainActor
final class GlobalHotkeyService {
    static let shared = GlobalHotkeyService()

    weak var delegate: GlobalHotkeyServiceDelegate?

    private var hotkeys: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?

    // Signature: "ARMK"
    private let hotkeySignature: OSType = 0x41524D4B

    private init() {}

    /// Registers every shortcut as currently set, replacing earlier ones.
    func registerAll() {
        hotkeys.forEach { UnregisterEventHotKey($0) }
        hotkeys = []
        if eventHandlerRef == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), hotkeyCallback, 1, &eventType, nil, &eventHandlerRef)
        }
        for shortcut in GlobalShortcut.allCases {
            guard let keys = shortcut.current else { continue }
            var ref: EventHotKeyRef?
            RegisterEventHotKey(keys.keyCode, keys.modifierFlags, EventHotKeyID(signature: hotkeySignature, id: shortcut.rawValue),
                                GetApplicationEventTarget(), 0, &ref)
            if let ref { hotkeys.append(ref) }
        }
    }
}
