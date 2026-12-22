import Carbon

final class HotKeys {
    static let bindings: [(Int, String, Command)] = [
        (kVK_LeftArrow, "←", .turn(-1)), (kVK_RightArrow, "→", .turn(1)),
        (kVK_DownArrow, "↓", .toggle), (kVK_UpArrow, "↑", .maximize)
    ]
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
            keys.action(HotKeys.bindings[Int(identifier.id)].2)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        for (i, item) in Self.bindings.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.tag, id: UInt32(i))
            guard result == noErr,
                  RegisterEventHotKey(UInt32(item.0), UInt32(controlKey | optionKey | cmdKey), id,
                                      GetApplicationEventTarget(), 0, &ref) == noErr, let ref else {
                unavailable.append(item.1)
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
