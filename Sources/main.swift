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

    private struct LayoutChoice {
        let displayID: String
        let mode: Mode?
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Gimbal")
        item.button?.toolTip = "Gimbal"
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
            let modifiers = event.modifierFlags.intersection([.control, .option, .command, .shift])
            guard let self, self.practice?.isVisible == true, event.window === self.practice,
                  modifiers == [.control, .option, .command],
                  let key = HotKeys.bindings.first(where: { $0.0 == Int(event.keyCode) })
            else { return event }
            if !self.model.running { self.model.command(key.2) }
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
            self.last = result
            self.item.button?.toolTip = "Gimbal · " + result.mode + " · " + result.position
            if let plan, self.practice?.isKeyWindow == true {
                self.model.refresh(result, plan, auto: self.controller.engine.overrides[plan.display.id] == nil)
            }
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
        func add(_ name: String, _ selector: Selector? = nil, tag: Int = 0) {
            let e = NSMenuItem(title: name, action: selector, keyEquivalent: "")
            e.target = self
            e.tag = tag
            menu.addItem(e)
        }
        add("Gimbal    ·    " + (AXIsProcessTrusted() ? "Ready" : "Practice only"))
        if last.mode != "Gimbal" { add(last.mode + "    " + last.position) }
        if !model.warning.isEmpty { add(model.warning) }
        menu.addItem(.separator())
        let screens = Display.connected
        for d in screens.sorted(by: { $0.frame.minY < $1.frame.minY }) {
            let selected = controller.engine.overrides[d.id]
            let automatic = d.defaultMode(in: screens)
            let title = d.name + "    ·    " + (selected ?? automatic).rawValue + (selected == nil ? " (Auto)" : "")
            let row = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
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
        add("Move to Previous Display", #selector(windowAction(_:)), tag: 0)
        add("Move to Next Display", #selector(windowAction(_:)), tag: 1)
        add("Move to Center", #selector(windowAction(_:)), tag: 2)
        add("Toggle Full Screen", #selector(windowAction(_:)), tag: 3)
        menu.addItem(.separator())
        add("Turn left / right      ⌃⌥⌘ ← / →")
        add("Switch layout         ⌃⌥⌘ ↓")
        add("Maximize                 ⌃⌥⌘ ↑")
        menu.addItem(.separator())
        add("Practice Window…", #selector(showPractice))
        if !AXIsProcessTrusted() { add("Allow Accessibility…", #selector(allow)) }
        add("Quit Gimbal", #selector(quit))
    }

    @objc func windowAction(_ sender: NSMenuItem) {
        let commands: [Command] = [.display(-1), .display(1), .center, .fullScreen]
        guard commands.indices.contains(sender.tag) else { return }
        let result = dispatch([commands[sender.tag]])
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
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 435, height: 370),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Gimbal · Practice"
            w.collectionBehavior.insert(.fullScreenPrimary)
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)
            let host = NSHostingView(rootView: PracticeView(model: model))
            host.sizingOptions = []
            w.contentView = host
            w.setContentSize(NSSize(width: 435, height: 370))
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
                if self.model.trusted != allowed { self.model.trusted = allowed }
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
            let mode = tester.engine.mode(for: step.display, in: Display.connected)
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
