import CoreGraphics
import Foundation
import ImageIO

// A valid ICNS directory can still decode into noise. Check the rendered
// pixels of every standard and Retina image, including both 32px entries.
func pixels(_ image: CGImage) -> [UInt8] {
    let w = image.width, h = image.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    data.withUnsafeMutableBytes { bytes in
        let ctx = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setBlendMode(.copy)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    return data
}

func read(_ path: String) -> CGImageSource {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
        print("Cannot read \(path)")
        exit(1)
    }
    return source
}

// Use the system icon decoder. Reading individual ICNS payloads directly
// with CGImageSource can accept PNG chunks that fail in System Settings.
func verify(_ path: String) throws -> Bool {
    let output = URL(fileURLWithPath: "work/verify-\(UUID().uuidString).iconset")
    defer { try? FileManager.default.removeItem(at: output) }
    let tool = Process()
    tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    tool.arguments = ["-c", "iconset", "-o", output.path, path]
    try tool.run()
    tool.waitUntilExit()
    guard tool.terminationStatus == 0 else { return false }

    var passed = true
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let suffix = scale == 1 ? "" : "@2x"
            let file = "icon_\(size)x\(size)\(suffix).png"
            let path = output.appendingPathComponent(file).path
            guard let image = CGImageSourceCreateImageAtIndex(read(path), 0, nil),
                  let source = CGImageSourceCreateImageAtIndex(read("work/Gimbal.iconset/" + file), 0, nil),
                  image.width == size * scale, image.height == image.width,
                  image.width == source.width, image.height == source.height else {
                print("Invalid representation: \(file)"); return false
            }
            let actual = pixels(image), expected = pixels(source)
            // Allow rounding when ImageIO converts the RGB and alpha planes.
            if actual != expected && !actual.indices.allSatisfy({ abs(Int(actual[$0]) - Int(expected[$0])) <= 2 }) {
                print("Incorrect decoded artwork: \(file)")
                passed = false
            }
        }
    }
    return passed
}
guard CommandLine.arguments.count == 2, try verify(CommandLine.arguments[1]) else { exit(1) }
print("PASS · 10/10 decoded macOS icons match Gimbal artwork")
