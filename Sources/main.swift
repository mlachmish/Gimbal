import AppKit
import SwiftUI

final class Gimbal: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let controller = Controller()
    let model = PracticeModel()
    let menu = NSMenu()
    private var item: NSStatusItem!
    private var keys: HotKeys?
    private var practiceKeys: Any?
    private var bridge: Bridge?
    private var practice: NSWindow?
    private var checks: Timer?
    private var monitor: Timer?
    private var last = Feedback.message("Ready")
    private var indicator: MenuIndicator?
    private var lastDisplayID: String?
    private var focusMonitor: FocusMonitor?

    private struct LayoutChoice {
        let displayID: String
        let mode: Mode?
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateStatus(last)
        menu.delegate = self
        item.menu = menu
        keys = HotKeys { [weak self] cmd in
            guard let self else { return }
            let feedback = self.dispatch([cmd])
            self.bridge?.send(feedback)
        }
        // A directly delivered key event (e.g. an app-scoped keyboard tool)
        // bypasses the global hotkey dispatcher. Handle it inside Practice too.
        practiceKeys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.practice?.isVisible == true, event.window === self.practice,
                  let key = HotKeys.match(keyCode: Int(event.keyCode), modifiers: event.modifierFlags)
            else { return event }
            if !self.model.running { self.model.command(key.command) }
            return nil
        }
        do {
            bridge = try Bridge { [weak self] in self?.dispatch($0) ?? .message("Offline") }
        } catch {
            model.warning = "Dial connection unavailable. Hotkeys still work."
        }
        if let conflicts = keys?.unavailable, !conflicts.isEmpty {
            model.warning += " Hotkeys in use: " + conflicts.joined(separator: " ")
        }
        controller.onResult = { [weak self] result, plan in
            guard let self else { return }
            self.updateStatus(result, display: plan?.display)
            if let plan, self.practice?.isKeyWindow == true {
                self.model.refresh(result, plan, auto: self.controller.engine.overrides[plan.display.id] == nil)
            }
        }
        focusMonitor = FocusMonitor { [weak self] in
            guard let self, !self.model.running else { return }
            _ = self.controller.handle([.status])
        }
        model.command = { [weak self] command in
            guard let self else { return }
            let feedback = self.controller.handle([command], practice: true)
            self.bridge?.send(feedback)
        }
        model.quit = { NSApp.terminate(nil) }
        model.close = { [weak self] in self?.practice?.close() }
        model.runChecks = { [weak self] in self?.runDisplayChecks() }
        if !model.trusted || !UserDefaults.standard.bool(forKey: "opened") || !model.warning.isEmpty {
            showPractice()
            UserDefaults.standard.set(true, forKey: "opened")
        }
    }

    private func updateStatus(_ feedback: Feedback, display: Display? = nil) {
        let next: MenuIndicator
        if let display, Mode(rawValue: feedback.mode) != nil {
            lastDisplayID = display.id
            guard feedback != last || indicator == nil else { return }
            next = MenuIndicator(feedback)
        } else {
            // Re-resolve overrides and topology even for repeated "No window" messages.
            let screens = Display.connected
            let idle = screens.first { $0.id == lastDisplayID } ?? screens.first
            let mode = idle.map { controller.engine.mode(for: $0, in: screens) } ?? .halves
            next = MenuIndicator(feedback, idleMode: mode)
        }
        if next != indicator {
            item.button?.image = next.image()
            indicator = next
        }
        guard feedback != last || item.button?.toolTip == nil else { return }
        last = feedback
        item.button?.toolTip = "Gimbal · " + feedback.summary
        item.button?.setAccessibilityLabel("Gimbal")
        item.button?.setAccessibilityValue(feedback.summary)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPractice()
        return true
    }

    private func dispatch(_ commands: [Command]) -> Feedback {
        guard !model.running else { return .message("Testing…") }
        return controller.handle(commands)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ name: String, _ selector: Selector? = nil) {
            let e = NSMenuItem(title: name, action: selector, keyEquivalent: "")
            e.target = self
            menu.addItem(e)
        }
        func action(_ command: Command, _ title: String) {
            let shortcut = HotKeys.bindings.first { $0.command == command }
            let row = menu.addItem(withTitle: shortcut?.title ?? title, action: #selector(windowAction(_:)),
                                   keyEquivalent: "")
            row.target = self
            row.representedObject = command
            if let shortcut, keys?.unavailable.contains(shortcut.text) != true {
                row.keyEquivalent = shortcut.equivalent
                row.keyEquivalentModifierMask = shortcut.modifiers
            }
        }
        add("Gimbal \(AppVersion.current)    ·    " + (AXIsProcessTrusted() ? "Ready" : "Practice only"))
        add(last.summary)
        if !model.warning.isEmpty { add(model.warning) }
        menu.addItem(.separator())
        let screens = Display.connected
        for (index, d) in Display.ordered(screens).enumerated() {
            let selected = controller.engine.overrides[d.id]
            let automatic = d.defaultMode(in: screens)
            let prefix = screens.count > 1 ? "\(index + 1)   " : ""
            let title = prefix + d.name + "    ·    " + (selected ?? automatic).rawValue + (selected == nil ? " (Auto)" : "")
            let row = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
            if last.screenNumber == index + 1 && screens.count > 1 { row.state = .on }
            let choices = NSMenu(title: d.name)
            func choice(_ title: String, _ mode: Mode?) {
                let entry = choices.addItem(withTitle: title, action: #selector(selectLayout(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = LayoutChoice(displayID: d.id, mode: mode)
                entry.state = selected == mode ? .on : .off
            }
            choice("Auto (" + automatic.rawValue + ")", nil)
            choices.addItem(.separator())
            for mode in Mode.allCases {
                choice(mode == .ultrawide ? "Ultrawide (25% / 50% / 25%)" : mode.rawValue, mode)
            }
            row.submenu = choices
        }
        add("Reset all displays to Auto", #selector(resetModes))
        menu.addItem(.separator())
        for binding in HotKeys.bindings {
            if binding.command == .display(-1) { menu.addItem(.separator()) }
            action(binding.command, binding.title)
        }
        action(.center, "Move to Center")
        action(.fullScreen, "Toggle Full Screen")
        menu.addItem(.separator())
        add("Practice Window…", #selector(showPractice))
        if !AXIsProcessTrusted() { add("Allow Accessibility…", #selector(allow)) }
        add("Quit Gimbal", #selector(quit))
    }

    @objc func windowAction(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? Command else { return }
        let result = dispatch([command])
        bridge?.send(result)
    }

    @objc func selectLayout(_ sender: NSMenuItem) {
        guard !model.running, let choice = sender.representedObject as? LayoutChoice,
              let display = Display.connected.first(where: { $0.id == choice.displayID }) else { return }
        controller.engine.select(choice.mode, for: display)
        bridge?.send(controller.handle([.status]))
    }

    @objc func resetModes() {
        controller.engine.reset()
        bridge?.send(controller.handle([.status]))
    }
    @objc func allow() { model.requestAccess() }
    @objc func quit() { NSApp.terminate(nil) }

    @objc func showPractice() {
        if practice == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 435, height: 402),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Gimbal · Practice"
            w.collectionBehavior.insert(.fullScreenPrimary)
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)
            let host = NSHostingView(rootView: PracticeView(model: model))
            host.sizingOptions = []
            w.contentView = host
            w.setContentSize(NSSize(width: 435, height: 402))
            w.center()
            w.delegate = self
            practice = w
            controller.practiceWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        practice?.makeKeyAndOrderFront(nil)
        refreshPractice()
        if monitor == nil {
            monitor = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                guard let self else { return }
                let allowed = AXIsProcessTrusted()
                if self.model.trusted != allowed {
                    self.model.trusted = allowed
                    self.focusMonitor?.changed()
                }
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        checks?.invalidate()
        checks = nil
        model.running = false
        monitor?.invalidate()
        monitor = nil
        practice = nil
        controller.engine.failed(key: .practice)
        NSApp.hide(nil)
        focusMonitor?.changed()
    }

    func windowDidBecomeKey(_ notification: Notification) { refreshPractice() }
    func windowDidMove(_ notification: Notification) { refreshPractice() }
    func windowDidEndLiveResize(_ notification: Notification) { refreshPractice() }
    func windowDidChangeScreen(_ notification: Notification) { refreshPractice() }

    private func refreshPractice() {
        // Run after AppKit has completed the move, outside the engine's write.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.model.running, self.practice?.isKeyWindow == true else { return }
            _ = self.controller.handle([.status], practice: true)
        }
    }

    // Check actual AppKit frame readback, never another app. A separate engine
    // keeps the user's display overrides intact even if the run is cancelled.
    private func runDisplayChecks() {
        guard let w = practice, !model.running, let h = NSScreen.screens.first?.frame.height else { return }
        let original = w.frame
        let tester = Controller()
        tester.practiceWindow = w
        typealias Step = (display: Display, mode: Mode, command: Command?, expected: CGRect)
        var steps: [Step] = []
        for d in Display.connected {
            let quarters = d.tiles(.quarters), halves = d.tiles(.halves)
            steps.append((d, .quarters, nil, quarters[0]))
            for i in [1, 2, 3, 0] { steps.append((d, .quarters, .turn(1), quarters[i])) }
            for i in [3, 2, 1, 0] { steps.append((d, .quarters, .turn(-1), quarters[i])) }
            steps.append((d, .halves, .toggle, quarters[0]))
            steps.append((d, .halves, .turn(1), halves[1]))
            steps.append((d, .halves, .turn(-1), halves[0]))
            steps.append((d, .halves, .maximize, d.usable))
            if d.isUltrawide {
                let zones = d.tiles(.ultrawide)
                steps.append((d, .ultrawide, .toggle, d.usable))
                steps.append((d, .ultrawide, .turn(-1), zones[0]))
                for i in [1, 2, 0] { steps.append((d, .ultrawide, .turn(1), zones[i])) }
                for i in [2, 1, 0] { steps.append((d, .ultrawide, .turn(-1), zones[i])) }
                steps.append((d, .ultrawide, .maximize, d.usable))
            }
        }
        // Finish each display's tests maximized. A maximized window should
        // land exactly in the next display's usable frame in both directions.
        let ring = Display.ordered(Display.connected)
        if let start = steps.last?.display, ring.count > 1 {
            var current = start
            for direction in [1, -1] {
                for _ in ring {
                    current = current.destination(direction, in: ring)
                    let mode: Mode = current.isUltrawide ? .ultrawide : .halves
                    steps.append((current, mode, .display(direction), current.usable))
                }
            }
        }
        model.running = true
        var count = 0, ok = 0
        checks = Timer.scheduledTimer(withTimeInterval: 0.125, repeats: true) { [weak self, weak w] timer in
            guard let self, let w, w.isVisible else { timer.invalidate(); self?.model.running = false; return }
            guard count < steps.count else {
                timer.invalidate()
                self.model.test = "\(ok) of \(count) window checks passed."
                w.setFrame(original, display: true, animate: false)
                self.model.running = false
                self.refreshPractice()
                return
            }
            let step = steps[count]
            if let cmd = step.command {
                _ = tester.handle([cmd], practice: true)
            } else {
                w.setFrame(Display.flip(step.expected, primaryHeight: h), display: true, animate: false)
                tester.engine.select(step.mode, for: step.display)
            }
            let actual = Display.flip(w.frame, primaryHeight: h)
            let screens = Display.connected
            let mode = tester.engine.mode(for: step.display, in: screens)
            let observed = Plan(display: step.display, mode: mode, rect: actual,
                                shouldWrite: false, toggleFullScreen: false)
            self.updateStatus(.placement(observed, displays: screens), display: step.display)
            if actual.near(step.expected) && mode == step.mode { ok += 1 }
            count += 1
            self.model.screen = step.display.name
            self.model.mode = mode
            self.model.position = Placement.describe(actual, on: step.display, mode: mode)
            self.model.test = "Checking \(count) of \(steps.count)…"
        }
    }
}

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = Gimbal()
application.delegate = delegate
application.run()
