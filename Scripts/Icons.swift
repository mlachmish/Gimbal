import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers

// A vector grid is shared by the app and Stream Deck, with one active pane.
func render(_ path: String, pixels: Int, monochrome: Bool = false, inset: CGFloat = 0) {
    let rgb = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 100
    context.scaleBy(x: scale, y: scale)
    func tile(_ box: CGRect, _ corner: CGFloat, _ color: CGColor) {
        context.addPath(CGPath(roundedRect: box, cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.setFillColor(color)
        context.fillPath()
    }
    if !monochrome {
        context.saveGState()
        let rect = CGRect(x: inset, y: inset, width: 100-2*inset, height: 100-2*inset)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 19, cornerHeight: 19, transform: nil))
        context.clip()
        let g = CGGradient(colorsSpace: rgb, colors: [CGColor(red: 0.11,green: 0.22,blue: 0.28,alpha: 1),
            CGColor(red: 0.035,green: 0.055,blue: 0.10,alpha: 1)] as CFArray, locations: nil)!
        context.drawLinearGradient(g, start: CGPoint(x: 10,y: 90), end: CGPoint(x: 84,y: 0), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
        context.restoreGState()
    }
    let colors = [CGColor(red: 0.36, green: 0.99, blue: 0.78, alpha: 1),
                  CGColor(red: 0.27, green: 0.75, blue: 0.78, alpha: 1),
                  CGColor(red: 0.20, green: 0.48, blue: 0.59, alpha: 1),
                  CGColor(red: 0.16, green: 0.33, blue: 0.44, alpha: 1)]
    let side: CGFloat = monochrome ? 37 : 24
    for (index, offset) in [(1,1),(1,-1),(-1,-1),(-1,1)].enumerated() {
        let bump: CGFloat = index == 0 ? 5 : 0
        let x = 50 + CGFloat(offset.0) * (side/2 + 2.2) + bump
        let y = 50 + CGFloat(offset.1) * (side/2 + 2.2) + bump
        context.saveGState()
        context.translateBy(x: x,y: y)
        if index == 0 { context.rotate(by: -.pi / 14) }
        tile(CGRect(x: -side/2, y: -side/2, width: side, height: side), side * 0.22,
             monochrome ? CGColor(gray: 1, alpha: 1) : colors[index])
        context.restoreGState()
    }
    let url = URL(fileURLWithPath: path) as CFURL
    let out = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(out, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(out))
}
for (name, size) in [("action",20),("plugin",256),("key",72)] {
    for factor in [1,2] {
        let suffix = factor == 1 ? "" : "@2x"
        render("work/images/\(name)\(suffix).png", pixels: factor * size, monochrome: name == "action")
    }
}

// Let macOS encode the small RGB + mask pairs used by System Settings.
// A 16pt @2x and a 32pt @1x have identical pixel sizes but different roles.
let sizes = [16, 32, 128, 256, 512]
let output = URL(fileURLWithPath: "work/Gimbal.icns")
guard let writer = CGImageDestinationCreateWithURL(output as CFURL, UTType.icns.identifier as CFString,
                                                   sizes.count * 2, nil) else {
    fatalError("Unable to create the macOS icon file")
}
for size in sizes {
    for factor in [1, 2] {
        let suffix = factor == 1 ? "" : "@2x"
        let url = URL(fileURLWithPath: "work/Gimbal.iconset/icon_\(size)x\(size)\(suffix).png")
        render(url.path, pixels: factor * size, inset: 8)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            fatalError("Unable to decode \(url.lastPathComponent)")
        }
        let dpi = 72 * factor
        CGImageDestinationAddImage(writer, image, [kCGImagePropertyDPIWidth: dpi,
                                                  kCGImagePropertyDPIHeight: dpi] as CFDictionary)
    }
}
precondition(CGImageDestinationFinalize(writer), "Unable to finalize the macOS icon")
