import AppKit

/// Listen only to the front app. Collapse a drag's move/resize notifications
/// into a single read once the window settles. The dial and keys update directly.
final class FocusMonitor: NSObject {
    private let refresh: () -> Void
    private var observer: AXObserver?
    private var pid: pid_t?
    private var pending: DispatchWorkItem?
    private var fallback: Timer?

    init(refresh: @escaping () -> Void) {
        self.refresh = refresh
        super.init()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(changed),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        changed()
    }

    @objc func changed() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.observeFrontApp()
            self?.refresh()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(90), execute: work)
    }

    private func detach() {
        fallback?.invalidate()
        fallback = nil
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        pid = nil
    }

    private func observeFrontApp() {
        guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != getpid() else { detach(); return }
        let next = front.processIdentifier
        guard next != pid else { return }
        detach()
        pid = next
        var token: AXObserver?
        let result = AXObserverCreate(next, { _, _, _, ref in
            guard let ref else { return }
            Unmanaged<FocusMonitor>.fromOpaque(ref).takeUnretainedValue().changed()
        }, &token)
        var supported = false
        if result == .success, let token {
            observer = token
            let app = AXUIElementCreateApplication(next)
            AXUIElementSetMessagingTimeout(app, 0.05)
            supported = true
            for note in [kAXFocusedWindowChangedNotification, kAXMovedNotification, kAXResizedNotification] {
                if AXObserverAddNotification(token, app, note as CFString,
                                             Unmanaged.passUnretained(self).toOpaque()) != .success {
                    supported = false
                }
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(token), .defaultMode)
        }
        // Some apps expose a frame but do not implement all AX notifications.
        if !supported {
            fallback = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                self?.changed()
            }
            fallback?.tolerance = 0.3
        }
    }

    deinit {
        pending?.cancel()
        detach()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }
}
