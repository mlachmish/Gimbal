import AppKit
import Carbon
import Foundation
import CoreGraphics

let upper = Display(id: "top", name: "Upper", frame: CGRect(x: -550,y: -1440,width: 2560,height: 1440),
                    usable: CGRect(x: -549,y: -1411,width: 2559,height: 1411))
let lower = Display(id: "low", name: "Main", frame: CGRect(x: 0,y: 0,width: 5120,height: 1440),
                    usable: CGRect(x: 82,y: 27,width: 5038,height: 1413))
let side = Display(id: "side", name: "Side", frame: CGRect(x: -1500,y: 0,width: 1500,height: 960),
                   usable: CGRect(x: -1500,y: 30,width: 1500,height: 890))
let screens = [lower, upper, side]
let q = upper.tiles(.quarters), h = lower.tiles(.halves), zones = lower.tiles(.ultrawide)

if CommandLine.arguments.count == 2 {
    // Drive the production protocol and engine with a deterministically simulated window.
    var rect = q[0]
    var engine = Engine<Int>()
    let bridge = try Bridge(at: URL(fileURLWithPath: CommandLine.arguments[1])) { commands in
        let now = ProcessInfo.processInfo.systemUptime
        let p = engine.plan(commands, key: 42, observed: rect, displays: screens, time: now)!
        if p.shouldWrite { engine.didWrite(p, key: 42, observed: rect, time: now); rect = p.rect }
        return .placement(p, displays: screens, position: p.toggleFullScreen ? "Full screen" : nil)
    }
    print("ready")
    fflush(stdout)
    withExtendedLifetime(bridge) { dispatchMain() }
}

var checks = 0
func expect(_ ok: @autoclosure () -> Bool, _ msg: String, _ line: Int = #line) {
    checks += 1
    if !ok() { fatalError("Line \(line) · " + msg) }
}
// Different builds can share a release number. Keep both visible when available.
let versionKey = "CFBundleShortVersionString", buildKey = "CFBundleVersion"
expect(AppVersion.label(from: [versionKey: "1.2.1", buildKey: "4"]) == "1.2.1 (build 4)", "first build")
expect(AppVersion.label(from: [versionKey: "1.2.1", buildKey: "5"]) == "1.2.1 (build 5)", "rebuilt app")
expect(AppVersion.label(from: [versionKey: "2.0", buildKey: " "]) == "2.0", "version only")
expect(AppVersion.label(from: [buildKey: "12"]) == "Build 12", "build only")
expect(AppVersion.label(from: [:]) == "Version unavailable", "missing app metadata")

expect(upper.defaultMode(in:screens) == .quarters, "top")
expect(lower.defaultMode(in:screens) == .ultrawide, "ultrawide uses three columns")
expect(side.defaultMode(in:screens) == .halves, "side")
expect(upper.defaultMode(in:[upper]) == .halves, "unplug")
let wideFrame = CGRect(x: -5120, y: -142, width: 5120, height: 1440)
let wide = Display(id: "wide", name: "Wide", frame: wideFrame, usable: wideFrame)
expect(wide.defaultMode(in: [wide]) == .ultrawide, "ultrawide alone")
expect(wide.tiles(.ultrawide) == [
    CGRect(x: -5120, y: -142, width: 1280, height: 1440),
    CGRect(x: -3840, y: -142, width: 2560, height: 1440),
    CGRect(x: -1280, y: -142, width: 1280, height: 1440)
], "negative screen origin, full height and exact widths")
expect(zones == [CGRect(x: 82, y: 27, width: 1259, height: 1413),
                 CGRect(x: 1341, y: 27, width: 2519, height: 1413),
                 CGRect(x: 3860, y: 27, width: 1260, height: 1413)], "Dock and menu bar excluded")
let border = Display(id: "border", name: "21:9",
                     frame: CGRect(x: 0, y: -900, width: 2100, height: 900),
                     usable: CGRect(x: 80, y: -870, width: 2020, height: 870))
expect(border.defaultMode(in: [border,lower]) == .ultrawide, "frame ratio wins over stack and insets")
let standard = Display(id: "standard", name: "Standard",
                       frame: CGRect(x: 0, y: 0, width: 2099, height: 900),
                       usable: CGRect(x: 0, y: 30, width: 2099, height: 870))
expect(standard.defaultMode(in: [standard]) == .halves, "below threshold despite wide usable area")
let ring = Display.ordered(screens)
expect(ring == [side,upper,lower], "independent of primary display order")
expect(Display.ordered([upper,side,lower]) == ring, "same order after reconnect")
// Exercise the same keyboard table used for Carbon, the menu and Practice.
let standardModifiers: NSEvent.ModifierFlags = [.control, .option, .command]
let displayModifiers = standardModifiers.union(.shift)
let shortcuts: [(Int, NSEvent.ModifierFlags, Command, String)] = [
    (kVK_LeftArrow, standardModifiers, .turn(-1), "←"),
    (kVK_RightArrow, standardModifiers, .turn(1), "→"),
    (kVK_UpArrow, standardModifiers, .maximize, "↑"),
    (kVK_DownArrow, standardModifiers, .toggle, "↓"),
    (kVK_LeftArrow, displayModifiers, .display(-1), "←"),
    (kVK_RightArrow, displayModifiers, .display(1), "→")
]
expect(HotKeys.bindings.count == shortcuts.count, "only the six advertised shortcuts")
for (code, flags, command, arrow) in shortcuts {
    let match = HotKeys.match(keyCode: code, modifiers: flags.union([.numericPad, .function, .capsLock]))
    expect(match?.command == command && match?.arrow == arrow, "physical arrow maps to the correct action")
    let carbon = UInt32(controlKey | optionKey | cmdKey | (flags.contains(.shift) ? shiftKey : 0))
    expect(match?.carbonModifiers == carbon && match?.equivalent.count == 1, "Carbon and menu modifiers agree")
    for key: NSEvent.ModifierFlags in [.control, .option, .command] {
        expect(HotKeys.match(keyCode: code, modifiers: flags.subtracting(key)) == nil, "leave other shortcuts alone")
    }
}
for code in [kVK_UpArrow, kVK_DownArrow, kVK_Space] {
    expect(HotKeys.match(keyCode: code, modifiers: displayModifiers) == nil, "don't steal other shifted shortcuts")
}
let nextDisplay = HotKeys.match(keyCode: kVK_RightArrow, modifiers: displayModifiers)!.command
let previousDisplay = HotKeys.match(keyCode: kVK_LeftArrow, modifiers: displayModifiers)!.command
var keyboardEngine = Engine<Int>()
var windowFrame = side.usable
for (index, dest) in [upper, lower, side, lower, upper, side].enumerated() {
    let plan = keyboardEngine.plan([index < 3 ? nextDisplay : previousDisplay], key: 1, observed: windowFrame,
                                   displays: screens, time: Double(index))!
    expect(plan.display == dest && plan.rect == dest.usable && plan.shouldWrite, "both directions wrap")
    let feedback = Feedback.placement(plan, displays: screens)
    expect(feedback.screenNumber == ring.firstIndex(of: dest)! + 1, "same display order as dial")
    expect(feedback.summary.contains(dest.name), "name in accessible status")
    let image = MenuIndicator(feedback)
    expect(image.tiles.allSatisfy { $0.alpha == 1 }, "maximized lights the layout")
    expect(image.displays.count == 3 && image.displays[feedback.screenNumber! - 1].alpha == 1,
           "highlight destination")
    windowFrame = plan.rect
}
let iconBounds = CGRect(origin: .zero, size: MenuIndicator.size)
for mode in Mode.allCases {
    let tiles = mode.frames(in: iconBounds)
    for i in tiles.indices {
        let glyph = MenuIndicator(Feedback(mode: mode.rawValue, position: mode.labels[i], screenNumber: 2, screenCount: 3))
        expect(glyph.tiles.count == tiles.count, "tile count follows layout")
        expect(glyph.tiles.filter { $0.alpha == 1 } == [glyph.tiles[i]], "only active tile highlighted")
        expect(tiles[i].contains(CGPoint(x: glyph.tiles[i].frame.midX, y: glyph.tiles[i].frame.midY)),
               "physical position follows label, including clockwise bottom row")
        expect((glyph.tiles + glyph.displays).allSatisfy { iconBounds.contains($0.frame) }, "inside menu bar")
        for mark in glyph.displays {
            expect(!glyph.tiles.contains { $0.frame.intersects(mark.frame) }, "display track clears the tiles")
        }
    }
    let free = MenuIndicator(Feedback(mode: mode.rawValue, position: "Free", screenNumber: 1, screenCount: 1))
    expect(free.displays.isEmpty && free.tiles.allSatisfy { $0.alpha < 1 }, "free, no redundant single dot")
    let full = MenuIndicator(Feedback(mode: mode.rawValue, position: "Full screen", screenNumber: 7, screenCount: 7))
    expect(full.tiles.count == 1 && full.displays.last?.frame.maxX == 19, "native full screen and compact track")
}
for mode in Mode.allCases {
    for message in ["Ready", "No window", "Allow access", "Focus changed", "App busy", "Full screen"] {
        let status = Feedback.message(message)
        let idle = MenuIndicator(status, idleMode: mode)
        expect(idle.tiles.count == mode.labels.count, "keep layout while idle")
        expect(idle.tiles.allSatisfy { $0.alpha > 0 && $0.alpha < 1 } &&
               Set(idle.tiles.map(\.alpha)).count == 1 && idle.displays.isEmpty, "clear both highlights")
        expect(idle.image().isTemplate && idle.image().size == MenuIndicator.size, "native template at startup and idle")
        expect(status.summary == message, "tooltip keeps the reason for missing window data")
    }
}
let focused = Feedback(mode: "Ultrawide", position: "Center", screenNumber: 2,
                       screenCount: 3, screenName: "Main")
expect(focused.summary == "Ultrawide · Center · Display 2 of 3 · Main", "accessible window state")
expect(MenuIndicator(focused, idleMode: .halves).tiles[1].alpha == 1, "focused layout takes priority")
expect(MenuIndicator(.message("Ready")).tiles.count == 2, "neutral startup without displays")

expect(upper.destination(1,in:ring) == lower, "next display")
expect(upper.destination(-1,in:ring) == side, "previous display")
expect(side.destination(-1,in:ring) == lower, "negative wrap")
expect(lower.destination(4,in:ring) == side, "large positive wrap")
expect(upper.destination(-7,in:[upper]) == upper, "single display")
expect(Placement.transfer(upper.usable,from:upper,to:lower) == lower.usable,"keep maximized")
for mode in Mode.allCases {
    for (i, tile) in upper.tiles(mode).enumerated() {
        let result = Placement.transfer(tile,from:upper,to:lower)
        expect(result == lower.tiles(mode)[i],"keep tile across different resolutions")
        expect(Placement.transfer(result,from:lower,to:upper) == tile,"preserve tile on return")
    }
}
let loose = CGRect(x: -350,y: -1112,width: 802,height: 416)
let centered = Placement.centered(loose,on:upper)
expect(centered.size == loose.size && abs(centered.midX-upper.usable.midX) <= 0.5 &&
       abs(centered.midY-upper.usable.midY) <= 0.5,"center retains size")
expect(Placement.centered(centered,on:upper) == centered,"center twice")
let moved = Placement.transfer(loose,from:upper,to:side)
expect(side.usable.contains(moved) && moved.size == loose.size, "free frame fits display")
let oversize = CGRect(x: -398,y: -1333,width: 1900,height: 490)
let smaller = Placement.transfer(oversize,from:upper,to:side)
expect(smaller.width == side.usable.width && smaller.height == oversize.height &&
       side.usable.contains(smaller), "shrink only overflowing axis")
expect(Command(wire:"center") == .center && Command(wire:"fullscreen") == .fullScreen, "center and full screen")
expect(Command(wire:"display -2") == .display(-2), "reverse by two")
for invalid in ["display 0","display -65536","display NaN","display 1 more","tile xx","fullscreen 1"] {
    expect(Command(wire:invalid) == nil,"reject malformed display messages")
}
expect(Display.containing(CGRect(x: 50,y: -300,width: 600,height: 460), in:screens) == upper, "largest overlap")
expect(Display.containing(CGRect(x: -5000,y: 600,width: 120,height: 210), in:screens) == side, "offscreen")
expect(Display.containing(.zero, in:[]) == nil, "no displays")
for d in screens {
    expect(Display.flip(Display.flip(d.usable, primaryHeight:1440), primaryHeight:1440) == d.usable, "AX transform")
    for m in Mode.allCases {
        let tiles = d.tiles(m)
        expect(tiles.count == m.labels.count, "one position per frame")
        expect(tiles.allSatisfy { d.usable.contains($0) }, "visible frame")
        expect(tiles.map { $0.width * $0.height }.reduce(0,+) == d.usable.width*d.usable.height, "area")
        for (i, a) in tiles.enumerated() {
            for b in tiles.dropFirst(i+1) { expect(!a.intersects(b), "no overlap") }
        }
    }
}
for width in 5036...5039 {
    let area = CGRect(x: -301, y: -101, width: width, height: 987)
    let pieces = Mode.ultrawide.frames(in: area)
    expect(pieces[0].minX == area.minX && pieces[0].maxX == pieces[1].minX &&
           pieces[1].maxX == pieces[2].minX && pieces[2].maxX == area.maxX, "no gaps or overlap")
    for (piece, fraction) in zip(pieces, [CGFloat(0.25), 0.5, 0.25]) {
        expect(piece.minY == area.minY && piece.height == area.height &&
               abs(piece.width - fraction * area.width) < 1, "full height and width within one point")
    }
}
for (i, label) in ["Left","Center","Right"].enumerated() {
    expect(Placement.describe(zones[i], on: lower, mode: .ultrawide) == label,"zone feedback")
    for ticks in [-65535,-8,-3,-2,-1,1,2,3,8,65535] {
        let next = Placement.next(from:zones[i], on:lower, mode:.ultrawide, ticks:ticks)
        expect(next == zones[(i + ticks + 65535) % 3], "signed turns wrap in three columns")
    }
}
for start in [lower.usable, h[0], CGRect(x:3000,y:170,width:800,height:500)] {
    expect(Placement.next(from:start,on:lower,mode:.ultrawide,ticks:-1) == zones[0],"enter at left")
    expect(Placement.next(from:start,on:lower,mode:.ultrawide,ticks:1) == zones[2],"enter at right")
}
for start in 0..<4 {
    for tick in -128...128 where tick != 0 {
        let next = Placement.next(from:q[start], on:upper, mode:.quarters, ticks:tick)
        expect(next == q[(start + tick + 128)%4], "multi-step rotation")
    }
}
expect(Placement.next(from:upper.usable, on:upper, mode:.quarters,ticks:1) == q[0],"center clockwise")
expect(Placement.next(from:upper.usable, on:upper, mode:.quarters,ticks:-1) == q[3],"center reverse")
expect(Placement.next(from:q[2].insetBy(dx:45,dy:29), on:upper, mode:.quarters,ticks:1) == q[3],"manual position")
for tick in [-23,-1,1,2,100] {
    expect(Placement.next(from:h[0],on:lower,mode:.halves,ticks:tick) == h[tick > 0 ? 1 : 0],"directional halves")
}
var e = Engine<Int>()
func step(_ key: Int, _ obs: CGRect, _ cmds: [Command], _ t: TimeInterval) -> Plan {
    let p = e.plan(cmds,key:key,observed:obs,displays:screens,time:t)!
    if p.shouldWrite { e.didWrite(p,key:key,observed:obs,time:t) }
    return p
}
let jump = step(55,q[1],[.display(1)],0)
expect(jump.display == lower && jump.rect == lower.tiles(.quarters)[1] && jump.mode == .ultrawide,
       "transfer keeps the physical tile, adopts the target display's mode")
expect(step(55,q[1],[.display(1)],0.01).display == side,"old AX display readback")
expect(step(56,q[1],[.display(-1)],0.02).display == side,"another window has independent history")
let mixed = step(57,q[0],[.display(1),.turn(-1),.center],0.03)
expect(mixed.rect == Placement.centered(zones[0],on:lower),"ordered cross-dial commands")
let full = step(58,loose,[.fullScreen],0.04)
expect(full.toggleFullScreen && !full.shouldWrite, "native full screen is not maximize")
expect(step(59,loose,[.maximize],0.05).toggleFullScreen == false,"ordinary maximize")
expect(step(60,q[3],[.display(3)],0.06).shouldWrite == false,"full revolution")
let roundTrip = step(63,oversize,[.display(-1),.status,.display(1)],0.06)
expect(roundTrip.rect == oversize && !roundTrip.shouldWrite, "no downsize on a cancelled burst")
let solo = e.plan([.display(1)],key:62,observed:loose,displays:[upper],time:0.09)!
expect(!solo.shouldWrite && solo.rect == loose, "single screen no write")
let unplug = e.plan([.display(1)],key:55,observed:q[1],displays:[lower,upper],time:0.10)!
expect(unplug.display == lower,"prediction invalidated on unplug")
e.reset()
for mode in [Mode.quarters, .halves, .ultrawide] {
    let change = step(31,zones[1],[.toggle],0)
    expect(change.mode == mode && !change.shouldWrite && change.rect == zones[1], "switch leaves window in place")
}
expect(step(31,zones[1],[.reset],0).mode == .ultrawide && e.overrides.isEmpty, "restore wide auto")
e.select(.halves, for: lower)
e.select(.ultrawide, for: side)
expect(step(32,side.usable,[.turn(-1)],0).rect == side.tiles(.ultrawide)[0], "manual mode on standard display")
expect(step(33,lower.usable,[.turn(1)],0).rect == h[1], "manual override on ultrawide")
expect(step(34,q[0],[.status],0).mode == .quarters, "other screens independent")
e.select(nil, for: side)
expect(e.mode(for:side,in:screens) == .halves && e.mode(for:lower,in:screens) == .halves, "menu resets just one")
expect(step(35,side.usable,[.toggle],0).mode == .quarters &&
       step(35,side.usable,[.toggle],0).mode == .halves, "standard display keeps two-mode switch")
e.reset()
expect(step(36,zones[0],[.turn(1)],0).rect == zones[1], "left to center")
expect(step(36,zones[0],[.turn(1)],0.01).rect == zones[2], "stale left frame advances to right")
expect(step(36,zones[1],[.turn(1)],0.02).rect == zones[0], "stale center frame wraps to left")
expect(step(37,zones[1],[.turn(-1),.turn(2),.turn(1)],0).rect == zones[0], "ordered burst wraps")
expect(!step(38,zones[2],[.turn(3)],0).shouldWrite, "full cycle is a no-op")
let wideTransfer = step(39,zones[1],[.display(-1)],0)
expect(wideTransfer.display == upper && wideTransfer.mode == .quarters &&
       wideTransfer.rect == upper.tiles(.ultrawide)[1], "wide center keeps physical zone on transfer")
expect(step(39,zones[1],[.display(1)],0.01).rect == zones[1], "back to center with stale readback")
e.reset()
expect(step(1,q[0],[.turn(1)],0).rect == q[1],"first step")
expect(step(2,q[0],[.turn(-1)],0.01).rect == q[3],"independent windows")
expect(step(1,q[0],[.turn(1)],0.02).rect == q[2],"stale frame")
expect(step(1,q[1],[.turn(1)],0.03).rect == q[3],"delayed intermediate frame")
expect(step(2,q[3],[.turn(1)],0.04).rect == q[0],"second window acknowledged")
expect(step(1,q[3],[.turn(-1)],0.05).rect == q[2],"reverse after ack")
expect(step(1,q[0],[.turn(1)],0.06).rect == q[1],"manual retile")
expect(step(1,q[0],[.turn(1)],0.45).rect == q[1],"prediction expiry")
e.failed(key:1)
expect(step(1,q[0],[.turn(1)],0.46).rect == q[1],"failed AX clears state")
expect(!step(1,q[1],[.toggle],0.5).shouldWrite,"press does not move")
expect(step(1,q[1],[.turn(-1)],0.55).rect == upper.tiles(.halves)[0],"mode override")
expect(step(3,h[0],[.toggle],0.6).mode == .quarters,"toggle lower")
expect(step(1,q[1],[.status],0.65).mode == .halves,"override per display")
expect(step(1,q[1],[.reset],0.7).mode == .quarters,"restore auto")
expect(step(1,q[1],[.maximize],0.8).rect == upper.usable,"maximize")
expect(step(1,upper.usable,[.turn(-1), .turn(1), .turn(2), .turn(-1)],0.9).rect == q[1],"ordered mixed burst")
expect(step(1,q[1],[.turn(1),.toggle,.turn(-1),.maximize,.toggle,.turn(1)],1).rect == q[0],"mixed modes")
expect(e.plan([.turn(1)],key:1,observed:.zero,displays:screens,time:4) == nil,"invalid window")
for invalid in ["turn 0","turn -65536","turn nan","turn 2.5","turn", "exec anything", ""] {
    expect(Command(wire:invalid) == nil, "invalid wire command")
}
e.reset()
let start = ProcessInfo.processInfo.systemUptime
var observed = q[0], expected = 0
for i in 1...10000 {
    let delta = i % 7 == 0 ? -3 : i % 11 == 0 ? 2 : 1
    expected = (expected + delta + 4) % 4
    let p = step(1,observed,[.turn(delta)],Double(i)*0.001)
    expect(p.rect == q[expected],"fast turns with one stale frame")
    if i % 2 == 0 { observed = p.rect }
}
let elapsed = (ProcessInfo.processInfo.systemUptime - start)*1000
print("PASS · \(checks) assertions · 10,000 simulated turns in \(String(format:"%.2f",elapsed)) ms (engine only)")
