import AppKit
import Carbon

struct Shortcut {
    let keyCode: Int
    let arrow: String
    let title: String
    let command: Command
    let shifted: Bool

    init(_ keyCode: Int, _ arrow: String, _ title: String, _ command: Command, shifted: Bool = false) {
        self.keyCode = keyCode
        self.arrow = arrow
        self.title = title
        self.command = command
        self.shifted = shifted
    }

    var text: String { (shifted ? "⌃⌥⇧⌘" : "⌃⌥⌘") + arrow }
    var modifiers: NSEvent.ModifierFlags {
        shifted ? [.control, .option, .command, .shift] : [.control, .option, .command]
    }
    var carbonModifiers: UInt32 { UInt32(controlKey | optionKey | cmdKey | (shifted ? shiftKey : 0)) }
    var equivalent: String {
        // NSMenu uses the function-key scalar, not the printed arrow.
        switch keyCode {
        case kVK_LeftArrow: return "\u{F702}"
        case kVK_RightArrow: return "\u{F703}"
        case kVK_DownArrow: return "\u{F701}"
        case kVK_UpArrow: return "\u{F700}"
        default: return ""
        }
    }
}

final class HotKeys {
    static let bindings: [Shortcut] = [
        Shortcut(kVK_LeftArrow, "←", "Previous Tile", .turn(-1)),
        Shortcut(kVK_RightArrow, "→", "Next Tile", .turn(1)),
        Shortcut(kVK_DownArrow, "↓", "Switch Layout", .toggle),
        Shortcut(kVK_UpArrow, "↑", "Maximize", .maximize),
        Shortcut(kVK_LeftArrow, "←", "Move to Previous Display", .display(-1), shifted: true),
        Shortcut(kVK_RightArrow, "→", "Move to Next Display", .display(1), shifted: true)
    ]
    static func match(keyCode: Int, modifiers: NSEvent.ModifierFlags) -> Shortcut? {
        let held = modifiers.intersection([.control, .option, .command, .shift])
        return bindings.first { $0.keyCode == keyCode && $0.modifiers == held }
    }

    private static let tag: OSType = 0x474D424C
    private var handler: EventHandlerRef?
    private var refs: [EventHotKeyRef] = []
    private var action: (Command) -> Void
    private(set) var unavailable: [String] = []

    init(action: @escaping (Command) -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let event, let data else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, identifier.signature == HotKeys.tag,
                  Int(identifier.id) < HotKeys.bindings.count else { return OSStatus(eventNotHandledErr) }
            let keys = Unmanaged<HotKeys>.fromOpaque(data).takeUnretainedValue()
            keys.action(HotKeys.bindings[Int(identifier.id)].command)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        for (i, item) in Self.bindings.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.tag, id: UInt32(i))
            guard result == noErr,
                  RegisterEventHotKey(UInt32(item.keyCode), item.carbonModifiers, id,
                                      GetApplicationEventTarget(), 0, &ref) == noErr, let ref else {
                unavailable.append(item.text)
                continue
            }
            refs.append(ref)
        }
    }

    deinit {
        for item in refs { UnregisterEventHotKey(item) }
        if let handler { RemoveEventHandler(handler) }
    }
}
