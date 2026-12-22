import Foundation
import CoreGraphics

enum Mode: String, Codable {
    case halves = "Halves", quarters = "Quarters"
    var other: Mode { self == .halves ? .quarters : .halves }
}

struct Display: Equatable {
    let id: String
    let name: String
    let frame: CGRect
    let usable: CGRect

    // AppKit's bottom-left origin is flipped once, relative to the menu-bar display.
    // AX window coordinates and the rest of this module are top-left, in points.
    static func flip(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func containing(_ window: CGRect, in displays: [Display]) -> Display? {
        func score(_ d: Display) -> (CGFloat, CGFloat) {
            let overlap = d.frame.intersection(window)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            let dx = d.frame.midX - window.midX, dy = d.frame.midY - window.midY
            return (area, -(dx*dx + dy*dy))
        }
        return displays.max { score($0) < score($1) }
    }

    func defaultMode(in displays: [Display]) -> Mode {
        // A display with another screen below it uses the grid. Side-by-side and
        // single-screen setups default to halves. Allow for a small alignment offset.
        displays.contains { $0.id != id && $0.frame.minY >= frame.maxY - 2 } ? .quarters : .halves
    }

    // Order by physical centers, independent of which screen owns the menu bar.
    static func ordered(_ displays: [Display]) -> [Display] {
        displays.filter { $0.usable.width >= 2 && $0.usable.height >= 2 }.sorted {
            ($0.frame.midX, $0.frame.midY, $0.id) < ($1.frame.midX, $1.frame.midY, $1.id)
        }
    }

    func destination(_ ticks: Int, in ring: [Display]) -> Display {
        guard ring.count > 1, let i = ring.firstIndex(where: { $0.id == id }) else { return self }
        return ring[(i + (ticks % ring.count) + ring.count) % ring.count]
    }

    func tiles(_ mode: Mode) -> [CGRect] {
        let x = usable.minX, y = usable.minY
        let left = (usable.width / 2).rounded(.down)
        let right = usable.width - left
        let top = mode == .quarters ? (usable.height / 2).rounded(.down) : usable.height
        let bottom = usable.height - top
        var parts = [CGRect(x: x, y: y, width: left, height: top),
                     CGRect(x: x + left, y: y, width: right, height: top)]
        if mode == .quarters {
            parts += [CGRect(x: x + left, y: y + top, width: right, height: bottom),
                      CGRect(x: x, y: y + top, width: left, height: bottom)]
        }
        return parts
    }
}

extension CGRect {
    func near(_ other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance &&
        abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}

enum Tile: String, CaseIterable {
    case left, right, tl, tr, br, bl

    func frame(on display: Display) -> CGRect {
        switch self {
        case .left: return display.tiles(.halves)[0]
        case .right: return display.tiles(.halves)[1]
        case .tl: return display.tiles(.quarters)[0]
        case .tr: return display.tiles(.quarters)[1]
        case .br: return display.tiles(.quarters)[2]
        case .bl: return display.tiles(.quarters)[3]
        }
    }
}

enum Command: Equatable {
    case turn(Int), toggle, maximize, reset, status
    case display(Int), center, fullScreen
    init?(wire: String) {
        switch wire {
        case "switch": self = .toggle
        case "max": self = .maximize
        case "center": self = .center
        case "fullscreen": self = .fullScreen
        case "auto": self = .reset
        case "status": self = .status
        default:
            let parts = wire.split(separator: " ", omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil }
            guard let n = Int(parts[1]), (-65535...65535).contains(n), n != 0 else { return nil }
            switch parts[0] {
            case "turn": self = .turn(n)
            case "display": self = .display(n)
            default: return nil
            }
        }
    }
}

struct Placement: Equatable {
    let rect: CGRect
    let label: String

    static func centered(_ rect: CGRect, on display: Display) -> CGRect {
        let area = display.usable
        let w = min(rect.width, area.width), h = min(rect.height, area.height)
        return CGRect(x: area.minX + floor((area.width-w)/2),
                      y: area.minY + floor((area.height-h)/2), width: w, height: h)
    }

    static func transfer(_ rect: CGRect, from source: Display, to destination: Display) -> CGRect {
        if source.id == destination.id { return rect }
        if rect.near(source.usable) { return destination.usable }
        for tile in Tile.allCases where rect.near(tile.frame(on: source), tolerance: 4) {
            return tile.frame(on: destination)
        }
        // Free windows retain their point size and relative position in the
        // available travel range. Only shrink axes that cannot fit.
        let a = source.usable, b = destination.usable
        func fraction(_ offset: CGFloat, _ travel: CGFloat) -> CGFloat {
            travel > 0 ? min(1, max(0, offset / travel)) : 0.5
        }
        let x = fraction(rect.minX - a.minX, a.width - rect.width)
        let y = fraction(rect.minY - a.minY, a.height - rect.height)
        let w = min(rect.width,b.width), h = min(rect.height,b.height)
        return CGRect(x: b.minX + ((b.width-w)*x).rounded(),
                      y: b.minY + ((b.height-h)*y).rounded(), width: w, height: h)
    }
    static func describe(_ rect: CGRect, on d: Display, mode: Mode) -> String {
        if rect.near(d.usable) { return "Maximized" }
        let labels = mode == .halves ? ["Left", "Right"] :
            ["Top left", "Top right", "Bottom right", "Bottom left"]
        if let i = d.tiles(mode).firstIndex(where: { rect.near($0, tolerance: 8) }) { return labels[i] }
        return "Free"
    }

    static func next(from rect: CGRect, on d: Display, mode: Mode, ticks: Int) -> CGRect {
        precondition(ticks != 0)
        let tiles = d.tiles(mode)
        if mode == .halves { return tiles[ticks > 0 ? 1 : 0] }
        let index: Int
        if let i = tiles.firstIndex(where: { rect.near($0, tolerance: 8) }) {
            index = i
        } else {
            // A freely placed window in a quadrant advances from its center.
            // From a centered, maximized or half window, enter at TL (CW) or BL (CCW).
            let dx = rect.midX - d.usable.midX, dy = rect.midY - d.usable.midY
            if abs(dx) < 8 || abs(dy) < 8 {
                index = ticks > 0 ? 3 : 0
            } else {
                index = dy < 0 ? (dx < 0 ? 0 : 1) : (dx < 0 ? 3 : 2)
            }
        }
        return tiles[(index + (ticks % 4) + 4) % 4]
    }
}

struct Plan {
    let display: Display
    let mode: Mode
    let rect: CGRect
    let shouldWrite: Bool
    let toggleFullScreen: Bool
    var label: String { Placement.describe(rect, on: display, mode: mode) }
}

// Only the main queue owns a live engine. A read burst is reduced in order, then
// committed once. There is no deferred timer, shared counter or per-click process.
struct Engine<Key: Hashable> {
    private struct Pending {
        let area: CGRect
        let displayID: String
        let target: CGRect
        let obsolete: [CGRect]
        let until: TimeInterval
    }
    private var pending: [Key: Pending] = [:]
    private(set) var overrides: [String: Mode] = [:]

    func mode(for display: Display, in displays: [Display]) -> Mode {
        overrides[display.id] ?? display.defaultMode(in: displays)
    }

    mutating func plan(_ commands: [Command], key: Key, observed: CGRect,
                       displays: [Display], time: TimeInterval) -> Plan? {
        guard observed.width > 0, observed.height > 0,
              var d = Display.containing(observed, in: displays),
              d.usable.width >= 2, d.usable.height >= 2 else { return nil }
        pending = pending.filter { $0.value.until > time }
        var rect = observed
        if let p = pending[key],
           let predicted = displays.first(where: { $0.id == p.displayID && $0.usable == p.area }),
           p.obsolete.contains(where: { observed.near($0) }) {
            d = predicted
            rect = p.target
        } else {
            // Acknowledgement or an unrelated drag invalidates prediction immediately.
            pending[key] = nil
        }
        var move = false, fullScreen = false
        let ring = Display.ordered(displays)
        // If a burst crosses a small screen on the way to a large one, map
        // from the original geometry until a different operation intervenes.
        var transferStart: (Display, CGRect)?
        for c in commands {
            switch c {
            case .display, .status: break
            default: transferStart = nil
            }
            switch c {
            case .status: break
            case .reset: overrides[d.id] = nil
            case .toggle: overrides[d.id] = mode(for: d, in: displays).other
            case .maximize: rect = d.usable; move = true
            case .center: rect = Placement.centered(rect, on: d); move = true
            case .fullScreen: fullScreen.toggle()
            case .display(let n):
                let next = d.destination(n, in: ring)
                if next.id != d.id {
                    let start = transferStart ?? (d, rect)
                    transferStart = start
                    rect = Placement.transfer(start.1, from: start.0, to: next)
                    d = next
                    move = true
                }
            case .turn(let n) where n != 0:
                rect = Placement.next(from: rect, on: d, mode: mode(for: d, in: displays), ticks: n)
                move = true
            case .turn: break
            }
        }
        return Plan(display: d, mode: mode(for: d, in: displays), rect: rect,
                    shouldWrite: move && (pending[key] != nil || !observed.near(rect, tolerance: 0.5)),
                    toggleFullScreen: fullScreen)
    }

    mutating func didWrite(_ plan: Plan, key: Key, observed: CGRect, time: TimeInterval) {
        let previous = pending[key]
        var history = previous?.obsolete ?? []
        if let previous { history.append(previous.target) }
        if !history.contains(where: { $0.near(observed) }) { history.append(observed) }
        history.removeAll { $0.near(plan.rect) }
        pending[key] = Pending(area: plan.display.usable, displayID: plan.display.id,
                               target: plan.rect, obsolete: Array(history.suffix(5)), until: time + 0.18)
    }

    mutating func toggle(_ display: Display, in displays: [Display]) {
        overrides[display.id] = mode(for: display, in: displays).other
    }

    mutating func failed(key: Key) { pending[key] = nil }
    mutating func reset() { self = Self() }
}
