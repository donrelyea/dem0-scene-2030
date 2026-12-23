import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("usage: generate-icon.swift <output.icns>\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: args[1])
let iconset = output.deletingLastPathComponent().appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func drawIcon(size: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor(calibratedRed: 0.04, green: 0.045, blue: 0.08, alpha: 1).setFill()
    rect.fill()

    let cx = CGFloat(size) / 2
    let cy = CGFloat(size) / 2
    for i in 0..<7 {
        let t = CGFloat(i) / 6
        let radius = CGFloat(size) * (0.12 + 0.32 * t)
        let path = NSBezierPath()
        path.lineWidth = max(1, CGFloat(size) * 0.018)
        let hueShift = t
        NSColor(
            calibratedRed: 0.25 + 0.7 * hueShift,
            green: 0.9 - 0.6 * hueShift,
            blue: 0.95,
            alpha: 0.95
        ).setStroke()
        for step in 0..<180 {
            let a = CGFloat(step) / 180 * .pi * 2
            let wobble = sin(a * 3 + t * 4) * CGFloat(size) * 0.03
            let x = cx + cos(a) * (radius + wobble)
            let y = cy + sin(a * 2) * (radius * 0.55 + wobble * 0.4)
            if step == 0 {
                path.move(to: NSPoint(x: x, y: y))
            } else {
                path.line(to: NSPoint(x: x, y: y))
            }
        }
        path.close()
        path.stroke()
    }

    let inset = CGFloat(size) * 0.08
    NSColor(calibratedRed: 0.25, green: 0.92, blue: 0.95, alpha: 0.9).setStroke()
    let frame = NSBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), xRadius: CGFloat(size) * 0.12, yRadius: CGFloat(size) * 0.12)
    frame.lineWidth = max(1, CGFloat(size) * 0.02)
    frame.stroke()
    image.unlockFocus()
    return image
}

for (name, size) in sizes {
    let image = drawIcon(size: size)
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fputs("failed to encode \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: iconset.appendingPathComponent(name))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed\n", stderr)
    exit(proc.terminationStatus)
}
try? FileManager.default.removeItem(at: iconset)
print("Wrote \(output.path)")
