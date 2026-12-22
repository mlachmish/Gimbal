import AppKit
import ApplicationServices

extension Display {
    static var connected: [Display] {
        let screens = NSScreen.screens
        guard let h = screens.first?.frame.height else { return [] }
        return screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let uuid = CGDisplayCreateUUIDFromDisplayID(id.uint32Value)?.takeRetainedValue()
            let identifier = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? id.stringValue
            return Display(id: identifier, name: screen.localizedName,
                           frame: flip(screen.frame, primaryHeight: h),
                           usable: flip(screen.visibleFrame, primaryHeight: h))
        }
    }
}

struct AXKey: Hashable {
    let element: AXUIElement
    static func == (lhs: Self, rhs: Self) -> Bool { CFEqual(lhs.element, rhs.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }
}

enum TargetKey: Hashable {
    case practice
    case external(AXKey)
}

enum WindowError: String, Error {
    case access = "Allow access"
    case missing = "No window"
    case fixed = "Fixed window"
    case full = "Full screen"
    case busy = "App busy"
    case resize = "Size limited"
    case moved = "Focus changed"
    case display = "No display"
    case unsupported = "Unavailable"
}

struct WindowTarget {
    let key: TargetKey
    let frame: CGRect
    let isFullScreen: Bool
    let toggleFullScreen: () throws -> Void
    let apply: (CGRect, CGRect) throws -> CGRect

    static func practice(_ window: NSWindow) throws -> WindowTarget {
        guard let height = NSScreen.screens.first?.frame.height else { throw WindowError.display }
        return WindowTarget(key: .practice, frame: Display.flip(window.frame, primaryHeight: height),
                            isFullScreen: window.styleMask.contains(.fullScreen),
                            toggleFullScreen: { window.toggleFullScreen(nil) }) { r, _ in
            guard !window.styleMask.contains(.fullScreen) else { throw WindowError.full }
            window.setFrame(Display.flip(r, primaryHeight: height), display: true, animate: false)
            return Display.flip(window.frame, primaryHeight: height)
        }
    }

    static func focused() throws -> WindowTarget {
        guard AXIsProcessTrusted() else { throw WindowError.access }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != getpid() else { throw WindowError.missing }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        guard let value = app.attribute(kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { throw WindowError.missing }
        let w = value as! AXUIElement
        AXUIElementSetMessagingTimeout(w, 0.12)
        guard let frame = w.rect else { throw WindowError.busy }
        func verifyFocus() throws {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let current = app.attribute(kAXFocusedWindowAttribute), CFEqual(current, w) else {
                throw WindowError.moved
            }
        }
        let full = w.attribute("AXFullScreen") as? Bool
        return WindowTarget(key: .external(AXKey(element: w)), frame: frame,
                            isFullScreen: full == true, toggleFullScreen: {
            guard let full, w.settable("AXFullScreen") else { throw WindowError.unsupported }
            try verifyFocus()
            let value = NSNumber(value: !full)
            let result = AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, value)
            guard result == .success else {
                throw result == .cannotComplete ? WindowError.busy : WindowError.unsupported
            }
        }) { target, area in
            if w.attribute("AXFullScreen") as? Bool == true { throw WindowError.full }
            if w.attribute(kAXMinimizedAttribute) as? Bool == true { throw WindowError.missing }
            guard w.settable(kAXPositionAttribute),
                  frame.size == target.size || w.settable(kAXSizeAttribute) else { throw WindowError.fixed }
            try verifyFocus()
            // With enhanced UI active AppKit can animate each AX write separately.
            // Preserve the previous value even if the window refuses a write.
            let enhanced = "AXEnhancedUserInterface" as CFString
            let changed = (app.attribute(enhanced as String) as? Bool == true)
                && AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse) == .success
            defer {
                if changed { _ = AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue) }
            }
            return try w.place(target, in: area, from: frame, verifyFocus: verifyFocus)
        }
    }
}

private extension AXUIElement {
    func attribute(_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, key as CFString, &result) == .success ? result : nil
    }

    func settable(_ key: String) -> Bool {
        var answer = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, key as CFString, &answer) == .success && answer.boolValue
    }

    var rect: CGRect? {
        var p = CGPoint.zero, s = CGSize.zero
        guard let position = attribute(kAXPositionAttribute), let size = attribute(kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &p),
              AXValueGetValue(size as! AXValue, .cgSize, &s), s.width > 0, s.height > 0 else { return nil }
        return CGRect(origin: p, size: s)
    }

    func set(_ key: String, _ value: AXValue?) throws {
        guard let value else { throw WindowError.busy }
        let result = AXUIElementSetAttributeValue(self, key as CFString, value)
        guard result == .success else { throw result == .cannotComplete ? WindowError.busy : WindowError.fixed }
    }

    func place(_ target: CGRect, in bounds: CGRect, from old: CGRect,
               verifyFocus: () throws -> Void) throws -> CGRect {
        var s = target.size, p = target.origin
        // Shrink first so macOS won't clamp the destination against the old size.
        // For a larger target move first, leaving room for the growth.
        var smaller = CGSize(width: min(old.width, s.width), height: min(old.height, s.height))
        if smaller != old.size {
            try set(kAXSizeAttribute, AXValueCreate(.cgSize, &smaller))
        }
        // Always write position, even if a slow app returned an old origin.
        try set(kAXPositionAttribute, AXValueCreate(.cgPoint, &p))
        if s != old.size {
            try set(kAXSizeAttribute, AXValueCreate(.cgSize, &s))
        }
        guard var actual = rect else { return target }
        if actual.near(target) || actual.near(old) { return actual }
        // On a transfer AppKit can clamp the first enlargement to the old
        // screen's edge. Once the window has landed, finish the enlargement
        // against the destination. Never retry a minimum-size refusal.
        if !bounds.contains(CGPoint(x: old.midX, y: old.midY)) {
            // AppKit can keep the previous screen's bottom edge through the
            // first retry. Allow one display refresh only for a stuck transfer.
            for attempt in 0..<2 {
                guard bounds.contains(CGPoint(x: actual.midX, y: actual.midY)),
                      actual.width <= s.width + 2, actual.height <= s.height + 2,
                      (s.width > old.width && actual.width < s.width - 2) ||
                      (s.height > old.height && actual.height < s.height - 2) else { break }
                if attempt == 1 {
                    Thread.sleep(forTimeInterval: 0.020)
                    // Never follow a drag or a focus change with a delayed write.
                    guard let settled = rect else { return actual }
                    guard settled.near(actual) else { return settled }
                }
                try verifyFocus()
                try set(kAXSizeAttribute, AXValueCreate(.cgSize, &s))
                actual = rect ?? actual
                if actual.near(target) { return actual }
            }
        }
        // Respect minimum sizes and keep the right and bottom edges on screen.
        p.x = max(bounds.minX, min(p.x, bounds.maxX - actual.width))
        p.y = max(bounds.minY, min(p.y, bounds.maxY - actual.height))
        if p != actual.origin {
            try verifyFocus()
            try set(kAXPositionAttribute, AXValueCreate(.cgPoint, &p))
            return rect ?? actual
        }
        return actual
    }
}

final class Controller {
    var engine = Engine<TargetKey>()
    weak var practiceWindow: NSWindow?
    var onResult: ((Feedback, Plan?) -> Void)?

    func handle(_ commands: [Command], practice: Bool = false) -> Feedback {
        let reply: Feedback
        var plan: Plan?
        do {
            let target: WindowTarget
            if let w = practiceWindow, w.isVisible && (practice || (w.isKeyWindow && NSApp.isActive)) {
                target = try .practice(w)
            } else if practice {
                throw WindowError.missing
            } else {
                target = try .focused()
            }
            let displays = Display.connected
            // An app in a native full-screen Space cannot be tiled or transferred.
            // Keep feedback on its actual display until the user exits that Space.
            if target.isFullScreen { engine.failed(key: target.key) }
            let effective = target.isFullScreen ? commands.filter {
                $0 == .fullScreen || $0 == .toggle || $0 == .reset || $0 == .status
            } : commands
            guard let action = engine.plan(effective, key: target.key, observed: target.frame,
                                           displays: displays, time: ProcessInfo.processInfo.systemUptime)
            else { throw WindowError.display }
            plan = action
            var position = action.label
            if action.toggleFullScreen {
                engine.failed(key: target.key)
                try target.toggleFullScreen()
                position = target.isFullScreen ? "Restoring" : "Full screen"
            } else if target.isFullScreen {
                engine.failed(key: target.key)
                position = "Full screen"
            } else if action.shouldWrite {
                do {
                    let actual = try target.apply(action.rect, action.display.usable)
                    if !actual.near(action.rect) && !actual.near(target.frame) {
                        position = WindowError.resize.rawValue
                        engine.failed(key: target.key)
                    } else {
                        engine.didWrite(action, key: target.key, observed: target.frame,
                                        time: ProcessInfo.processInfo.systemUptime)
                    }
                } catch {
                    engine.failed(key: target.key)
                    throw error
                }
            }
            if effective.contains(where: { if case .display = $0 { return true }; return false }),
               displays.count == 1 { position = "One display" }
            reply = .placement(action, displays: displays, position: position)
        } catch let error as WindowError {
            reply = .message(error.rawValue)
        } catch {
            reply = .message("Unavailable")
        }
        onResult?(reply, plan)
        return reply
    }
}
