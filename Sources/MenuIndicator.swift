import AppKit

/// A template image lets the menu bar choose the ink for its current background.
struct MenuIndicator: Equatable {
    static let size = CGSize(width: 20, height: 18)
    struct Mark: Equatable {
        let frame: CGRect
        let alpha: CGFloat
        let radius: CGFloat
    }
    let tiles: [Mark]
    let displays: [Mark]

    init(_ status: Feedback, idleMode: Mode = .halves) {
        // A message (including loss of focus) describes no window. Keep the
        // layout visible without claiming an active tile or display.
        let live = Mode(rawValue: status.mode)
        let mode = live ?? idleMode
        let position = live == nil ? nil : status.position
        let count = live == nil ? 0 : status.screenCount ?? 0
        let current = status.screenNumber ?? 0
        let multiple = count > 1 && (1...count).contains(current)
        let area = CGRect(x: 0, y: multiple ? 0 : 1, width: 20, height: multiple ? 14 : 16)
        if position == "Full screen" {
            tiles = [Mark(frame: area.insetBy(dx: 1, dy: 1), alpha: 1, radius: 2)]
        } else {
            let active = position.flatMap { mode.labels.firstIndex(of: $0) }
            tiles = mode.frames(in: area).enumerated().map { index, frame in
                let lit = index == active || position == "Maximized"
                return Mark(frame: frame.insetBy(dx: 0.75, dy: 0.75),
                            alpha: lit ? 1 : active == nil ? 0.60 : 0.33, radius: 1)
            }
        }
        guard multiple else { displays = []; return }
        // Keep the display track within 18 points, even on a large array.
        if count <= 4 {
            var x = (20 - CGFloat(count * 4 + 1)) / 2
            displays = (1...count).map { number in
                let selected = number == current
                let width: CGFloat = selected ? 5 : 2
                defer { x += width + 2 }
                return Mark(frame: CGRect(x: x, y: 15, width: width, height: 2),
                            alpha: selected ? 1 : 0.35, radius: 1)
            }
        } else {
            let x = 1 + (14 * CGFloat(current - 1) / CGFloat(count - 1)).rounded()
            displays = [Mark(frame: CGRect(x: 1, y: 15, width: 18, height: 2), alpha: 0.3, radius: 1),
                        Mark(frame: CGRect(x: x, y: 15, width: 4, height: 2), alpha: 1, radius: 1)]
        }
    }

    func draw(in context: CGContext) {
        for mark in tiles + displays {
            context.setFillColor(gray: 0, alpha: mark.alpha)
            context.addPath(CGPath(roundedRect: mark.frame, cornerWidth: mark.radius,
                                   cornerHeight: mark.radius, transform: nil))
            context.fillPath()
        }
    }

    func image() -> NSImage {
        let image = NSImage(size: Self.size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            self.draw(in: context)
            return true
        }
        image.isTemplate = true
        return image
    }
}

extension Feedback {
    var summary: String {
        guard Mode(rawValue: mode) != nil else { return position }
        var parts = [mode, position]
        if let number = screenNumber, let count = screenCount, count > 1 {
            parts.append("Display \(number) of \(count)")
        }
        if let name = screenName, !name.isEmpty { parts.append(name) }
        return parts.joined(separator: " · ")
    }
}
