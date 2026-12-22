import Foundation
import CoreGraphics

let upper = Display(id: "top", name: "Upper", frame: CGRect(x: -550,y: -1440,width: 2560,height: 1440),
                    usable: CGRect(x: -549,y: -1411,width: 2559,height: 1411))
let lower = Display(id: "low", name: "Main", frame: CGRect(x: 0,y: 0,width: 5120,height: 1440),
                    usable: CGRect(x: 82,y: 27,width: 5038,height: 1413))
let side = Display(id: "side", name: "Side", frame: CGRect(x: -1500,y: 0,width: 1500,height: 960),
                   usable: CGRect(x: -1500,y: 30,width: 1500,height: 890))
let screens = [lower, upper, side]
let q = upper.tiles(.quarters), h = lower.tiles(.halves)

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
expect(upper.defaultMode(in:screens) == .quarters, "top")
expect(lower.defaultMode(in:screens) == .halves, "bottom")
expect(side.defaultMode(in:screens) == .halves, "side")
expect(upper.defaultMode(in:[upper]) == .halves, "unplug")
let ring = Display.ordered(screens)
expect(ring == [side,upper,lower], "independent of primary display order")
expect(Display.ordered([upper,side,lower]) == ring, "same order after reconnect")
expect(upper.destination(1,in:ring) == lower, "next display")
expect(upper.destination(-1,in:ring) == side, "previous display")
expect(side.destination(-1,in:ring) == lower, "negative wrap")
expect(lower.destination(4,in:ring) == side, "large positive wrap")
expect(upper.destination(-7,in:[upper]) == upper, "single display")
expect(Placement.transfer(upper.usable,from:upper,to:lower) == lower.usable,"keep maximized")
for tile in Tile.allCases {
    let result = Placement.transfer(tile.frame(on:upper),from:upper,to:lower)
    expect(result == tile.frame(on:lower),"keep tile across different resolutions")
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
    for m in [Mode.halves, .quarters] {
        let tiles = d.tiles(m)
        expect(tiles.allSatisfy { d.usable.contains($0) }, "visible frame")
        expect(tiles.map { $0.width * $0.height }.reduce(0,+) == d.usable.width*d.usable.height, "area")
        for (i, a) in tiles.enumerated() {
            for b in tiles.dropFirst(i+1) { expect(!a.intersects(b), "no overlap") }
        }
    }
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
expect(jump.display == lower && jump.rect == lower.tiles(.quarters)[1] && jump.mode == .halves,
       "transfer keeps the physical tile, adopts the target display's mode")
expect(step(55,q[1],[.display(1)],0.01).display == side,"old AX display readback")
expect(step(56,q[1],[.display(-1)],0.02).display == side,"another window has independent history")
let mixed = step(57,q[0],[.display(1),.turn(-1),.center],0.03)
expect(mixed.rect == Placement.centered(h[0],on:lower),"ordered cross-dial commands")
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
