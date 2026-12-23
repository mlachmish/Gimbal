// Optional interactive test. Build in a separate process so the real Gimbal
// Accessibility path must move these two NSWindows. Never target user documents.
import AppKit

@main
final class Live: NSObject, NSApplicationDelegate {
    var a = NSWindow(), b = NSWindow()
    let status = NSTextField(labelWithString: "Ready")
    let start = NSButton()
    let transfers = NSButton()
    var screens: [Display] = []
    var jobs = [(NSWindow, Display, CGRect?, String, CGRect, String)]()
    var initial = [CGRect]()
    var results = [String]()
    var defaults = [String]()
    var delays = [Double]()
    var active = false
    var done = 0
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/family.lachmish.Gimbal")
    var writer: Int32 = -1
    var reader: Int32 = -1
    var previousFeedback = ""
    var lastScreen: Int?
    var pending = Data()
    var currentStart: Double = 0
    var h: CGFloat { NSScreen.screens.first!.frame.height }

    static func main() {
        let app = NSApplication.shared
        let delegate = Live()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func window(_ title: String) -> NSWindow {
        let win = NSWindow(contentRect: NSRect(x:0,y:0,width:550,height:190),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
        win.title = title
        win.collectionBehavior.insert(.fullScreenPrimary)
        win.isReleasedWhenClosed = false
        win.center()
        return win
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        a = window("Gimbal Check · A")
        b = window("Gimbal Check · B")
        b.setFrameOrigin(CGPoint(x:a.frame.minX+70,y:a.frame.minY-45))
        b.contentView?.addSubview(NSTextField(labelWithString:"Second test window"))
        status.frame = NSRect(x: 18,y:65,width:512,height:110)
        status.maximumNumberOfLines = 6
        status.font = NSFont.monospacedSystemFont(ofSize: 12,weight:.regular)
        status.stringValue = "Check live window movement on every connected display.\nOnly the two Gimbal Check windows will be used.\nSwitching apps stops this check."
        a.contentView?.addSubview(status)
        start.frame = NSRect(x: 14,y:15,width:170,height:35)
        start.bezelStyle = .rounded
        start.title = "Run live checks"
        start.target = self
        start.action = #selector(run)
        a.contentView?.addSubview(start)
        let quit = NSButton(title:"Quit",target:self,action:#selector(exitApp))
        quit.frame = NSRect(x:200,y:15,width:85,height:35)
        a.contentView?.addSubview(quit)
        transfers.frame = NSRect(x: 310, y: 15, width: 210, height: 35)
        transfers.bezelStyle = .rounded
        transfers.title = "Test display transfers"
        transfers.target = self
        transfers.action = #selector(testTransfers)
        a.contentView?.addSubview(transfers)
        NSApp.activate(ignoringOtherApps:true)
        b.orderFront(nil)
        a.makeKeyAndOrderFront(nil)
        initial = [a.frame,b.frame]
        for window in [a, b] {
            for note in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(updateReadout),
                                                       name: note, object: window)
            }
        }
        updateReadout()
    }

    // Passive readback for keyboard testing. No hotkeys, pipe reads, layout
    // changes or calls into the running app. Observe both actual AppKit frames.
    @objc func updateReadout() {
        let displays = Display.ordered(Display.connected)
        for (window, label) in [(a, "A"), (b, "B")] {
            let frame = Display.flip(window.frame, primaryHeight: h)
            guard let i = displays.firstIndex(where: { $0.id == Display.containing(frame, in: displays)?.id })
            else { continue }
            let size = "\(Int(frame.width))×\(Int(frame.height))"
            let title = "Gimbal Check · " + label + " · \(i + 1)/\(displays.count) " + displays[i].name + " · " + size
            if window.title != title { window.title = title }
        }
        if !active && done == 0 && initial.count == 2 && results.isEmpty {
            let stationary = b.frame == initial[1] ? "unchanged" : "moved"
            status.stringValue = a.title + "\n" + b.title + " · " + stationary
                + "\nTry ⌃⌥⇧⌘ with ← or → to move the focused test window."
                + "\nRun live checks separately to exercise all layouts."
        }
    }
    @objc func exitApp() { NSApp.terminate(nil) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    // Exercise the actual installed app while the plugin is active. Only write
    // transfers, never read the plugin's replies. Verify AppKit frames instead.
    @objc func testTransfers() {
        guard !active, NSApp.isActive, a.isKeyWindow, b.isVisible else { return }
        let ring = Display.ordered(Display.connected)
        guard ring.count > 1 else { status.stringValue = "Connect a second display."; return }
        active = true
        start.isEnabled = false
        transfers.isEnabled = false
        signal(SIGPIPE, SIG_IGN)
        let fd = open(root.appendingPathComponent("input").path, O_WRONLY | O_NONBLOCK | O_NOFOLLOW)
        let before = a.frame, second = b.frame
        let total = ring.count * 2
        func complete(_ message: String) {
            if fd >= 0 { close(fd) }
            a.setFrame(before, display: true)
            active = false
            start.isEnabled = true
            transfers.isEnabled = true
            status.stringValue = message
        }
        guard fd >= 0 else { complete("Start Gimbal first."); return }
        func step(_ index: Int) {
            guard index < total else {
                complete("\(total)/\(total) transfers passed · both directions\nWindow B unchanged · A restored")
                return
            }
            let prior = Display.flip(a.frame, primaryHeight: h)
            guard NSApp.isActive, a.isVisible, a.isKeyWindow, b.frame == second,
                  ring == Display.ordered(Display.connected),
                  let source = Display.containing(prior, in: ring) else {
                complete("Stopped · focus, displays or second window changed.")
                return
            }
            let direction = index < ring.count ? 1 : -1
            let destination = source.destination(direction, in: ring)
            let expected = Placement.transfer(prior, from: source, to: destination)
            status.stringValue = "Transfer \(index + 1)/\(total) · \(destination.name)"
            let data = Data("display \(direction)\n".utf8)
            let written = data.withUnsafeBytes { write(fd, $0.baseAddress, data.count) }
            guard written == data.count else { complete("Gimbal unavailable."); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                let actual = Display.flip(self.a.frame, primaryHeight: self.h)
                guard actual.near(expected), self.b.frame == second else {
                    complete("Failed · \(source.name) to \(destination.name)\nExpected \(expected)\nObserved \(actual)")
                    return
                }
                step(index + 1)
            }
        }
        step(0)
    }

    @objc func run() {
        guard !active else { return }
        active = true
        start.isEnabled = false
        transfers.isEnabled = false
        results = []
        delays = []
        defaults = []
        done = 0
        jobs = []
        pending.removeAll()
        screens = Display.connected
        signal(SIGPIPE,SIG_IGN)
        reader = open(root.appendingPathComponent("reply").path, O_RDWR|O_NONBLOCK|O_NOFOLLOW)
        writer = open(root.appendingPathComponent("input").path, O_WRONLY|O_NONBLOCK|O_NOFOLLOW)
        guard writer >= 0 && reader >= 0 else { finish("Open Gimbal before running."); return }
        for d in screens {
            let q = d.tiles(.quarters), halves = d.tiles(.halves)
            let auto = d.defaultMode(in:screens)
            defaults.append(d.name + " " + auto.rawValue)
            jobs.append((a,d,q[0],"auto",q[0],"Auto"))
            if auto == .ultrawide {
                let zones = d.tiles(.ultrawide)
                jobs.append((a,d,nil,"turn -1",zones[0],"Wide left"))
                jobs.append((a,d,nil,"turn 1",zones[1],"Wide center"))
                jobs.append((a,d,nil,"turn 1",zones[2],"Wide right"))
                jobs.append((a,d,nil,"turn 1",zones[0],"Wide wrap"))
                jobs.append((a,d,nil,"turn -1",zones[2],"Wide reverse"))
                jobs.append((a,d,nil,"turn -4",zones[1],"Wide reverse burst"))
            }
            if auto != .quarters { jobs.append((a,d,q[0],"switch",q[0],"Quarters")) }
            for i in [1,2,3,0] { jobs.append((a,d,nil,"turn 1",q[i],"CW" + String(i))) }
            for i in [3,2,1,0] { jobs.append((a,d,nil,"turn -1",q[i],"CCW" + String(i))) }
            jobs.append((b,d,q[2],"turn 1",q[3],"B independent"))
            jobs.append((a,d,nil,"turn 1",q[1],"A refocus"))
            jobs.append((a,d,q[3],"turn 1",q[0],"A dragged"))
            jobs.append((a,d,nil,String(repeating:"turn 1\n",count:32)+"turn 1",q[1],"33 clicks"))
            jobs.append((a,d,nil,"turn -7",q[2],"7 reverse"))
            jobs.append((a,d,nil,"switch",q[2],"Halves"))
            jobs.append((a,d,nil,"turn -1",halves[0],"Left"))
            jobs.append((a,d,nil,"turn 1",halves[1],"Right"))
            // A window with a binding minimum width must stay inside the usable desktop.
            let margin = min(64, floor(halves[0].width/2))
            var limited = halves[1]
            limited.origin.x -= margin
            limited.size.width += margin
            jobs.append((b,d,d.usable,"turn 1",limited,"Minimum width"))
            jobs.append((a,d,nil,"max",d.usable,"Max"))
            jobs.append((a,d,nil,"auto",d.usable,"Reset"))
            let small = CGRect(x:d.usable.minX+20, y:d.usable.minY+40, width:540, height:270)
            jobs.append((a,d,small,"center",Placement.centered(small,on:d),"Center"))
            jobs.append((a,d,q[2],"status",q[2],"Bottom right before transfer"))
            let ring = Display.ordered(screens)
            if ring.count > 1 {
                let next = d.destination(1,in:ring)
                jobs.append((a,next,nil,"display 1",next.tiles(.quarters)[2],"Next display"))
                jobs.append((a,d,nil,"display -1",q[2],"Previous display"))
                jobs.append((a,next,nil,"display 1\ncenter",Placement.centered(next.tiles(.quarters)[2],on:next),"Move and center"))
                jobs.append((a,next,nil,"max",next.usable,"Max at destination"))
                jobs.append((a,d,nil,"display -1",d.usable,"Return maximized"))
            }
        }
        guard let home = Display.containing(Display.flip(initial[0],primaryHeight:h),in:screens) else {
            finish("No display available."); return
        }
        let startRect = Display.flip(initial[0],primaryHeight:h)
        jobs.append((a,home,startRect,"fullscreen",home.frame,"Enter full screen"))
        jobs.append((a,home,nil,"fullscreen",startRect,"Exit full screen"))
        NSApp.activate(ignoringOtherApps:true)
        a.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { self.next() }
    }
    func next() {
        guard active else { return }
        guard done < jobs.count else { finish(nil); return }
        guard NSApp.isActive else { finish("Stopped · another app has focus."); return }
        let (w,_,setup,cmd,expected,name) = jobs[done]
        if name == "Minimum width" { w.minSize = NSSize(width:expected.width,height:100) }
        if let r = setup { w.setFrame(Display.flip(r,primaryHeight:h), display:true) }
        w.makeKeyAndOrderFront(nil)
        status.stringValue = "Checking \(done+1) of \(jobs.count) · \(name)"
        DispatchQueue.main.asyncAfter(deadline:.now()+0.06) {
            guard w.isKeyWindow && NSApp.isActive && w.isVisible else { self.finish("Stopped · lost focus."); return }
            _ = self.reply()
            let bytes = Data((cmd + "\n").utf8)
            self.currentStart = ProcessInfo.processInfo.systemUptime
            let n = bytes.withUnsafeBytes { write(self.writer,$0.baseAddress,bytes.count) }
            guard n == bytes.count else { self.finish("Pipe unavailable."); return }
            // AX acknowledges the request before the native Space transition finishes.
            if cmd == "fullscreen" {
                DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { self.check() }
            } else { self.check() }
        }
    }
    func reply() -> String? {
        var bytes = [UInt8](repeating:0,count:4096)
        let n = read(reader,&bytes,bytes.count)
        guard n > 0 else { return nil }
        pending.append(contentsOf:bytes.prefix(n))
        var text: String?
        while let end = pending.firstIndex(of:10) {
            if let f = try? JSONDecoder().decode(Feedback.self,from:pending[..<end]) {
                text = f.mode + " " + f.position
                lastScreen = f.screenNumber
            }
            pending = Data(pending.dropFirst(end+1))
        }
        return text
    }
    func check() {
        let (w,display,_,cmd,expected,name) = jobs[done]
        let elapsed = ProcessInfo.processInfo.systemUptime - currentStart
        if let message = reply() { previousFeedback = message }
        else if elapsed < 0.75 {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.004) { self.check() }
            return
        } else { finish("Missing reply at " + name); return }
        let actual = Display.flip(w.frame,primaryHeight:h)
        let expectedMode = (cmd == "auto" ? display.defaultMode(in:screens).rawValue : name == "Quarters" || name == "Halves" ? name : "")
        let screen = Display.ordered(screens).firstIndex { $0.id == display.id }.map { $0+1 }
        let entering = name == "Enter full screen"
        // A native Space can exclude the camera housing. Check the style flag
        // AND the actual destination screen, allowing exactly the safe inset.
        var safe = expected
        let inset = w.screen?.safeAreaInsets.top ?? 0
        safe.origin.y += inset
        safe.size.height -= inset
        let placed = entering ? w.styleMask.contains(.fullScreen) && (actual.near(expected) || actual.near(safe)) :
            !w.styleMask.contains(.fullScreen) && actual.near(expected)
        if !placed || lastScreen != screen || (!expectedMode.isEmpty && !previousFeedback.hasPrefix(expectedMode)) || previousFeedback.hasPrefix("Gimbal") {
            results.append("\(display.name) \(name) · \(previousFeedback) · \(actual) expected \(expected), inset \(inset), screen \(lastScreen ?? -1)/\(screen ?? -1)")
        } else if cmd.hasPrefix("turn") { delays.append(elapsed*1000) }
        if name == "Minimum width" { w.minSize = .zero }
        if entering && !w.styleMask.contains(.fullScreen) { finish("Could not enter full screen."); return }
        done += 1
        next()
    }
    func finish(_ reason: String?) {
        if writer >= 0 { close(writer); writer = -1 }
        if reader >= 0 { close(reader); reader = -1 }
        active = false
        start.isEnabled = true
        transfers.isEnabled = true
        b.minSize = .zero
        if a.styleMask.contains(.fullScreen) { a.toggleFullScreen(nil) }
        else { a.setFrame(initial[0],display:true) }
        b.setFrame(initial[1],display:true)
        if NSApp.isActive { a.makeKeyAndOrderFront(nil) }
        let median = delays.isEmpty ? 0 : delays.sorted()[delays.count/2]
        status.stringValue = [reason ?? "Completed", "\(done-results.count)/\(jobs.count) passed · \(Int(median.rounded())) ms median turn readback",
                              defaults.joined(separator:" · "),results.prefix(2).joined(separator:"\n")].joined(separator:"\n")
    }
}
