// Draws the app icon and writes AppIcon.icns next to this file.
//   swift Icon/make-icon.swift
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!

/// Draws in a 1024 point space with the origin at the top left.
func draw(_ c: CGContext, pixels: Int) {
    c.translateBy(x: 0, y: CGFloat(pixels))
    c.scaleBy(x: CGFloat(pixels) / 1024, y: -CGFloat(pixels) / 1024)
    let small = pixels <= 32

    // Standard macOS icon plate: 824 points, centered.
    let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    if !small { c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(pixels) / 1024), blur: 24 * CGFloat(pixels) / 1024, color: color(0x000000, 0.35)) }
    c.addPath(plate); c.setFillColor(color(0x1F2A33)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(plate); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(0x364855), color(0x1A232B)] as CFArray, locations: [0, 1])!,
                         start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    c.restoreGState()

    // Four finger columns, staggered like a hand. Small sizes drop to three for clarity.
    let size: CGFloat = small ? 156 : 132, gap: CGFloat = small ? 30 : 22, radius: CGFloat = small ? 34 : 30
    let offsets: [CGFloat] = small ? [60, 0, 30] : [92, 30, 0, 52]
    let rows = small ? [2, 2, 2] : [3, 3, 3, 2]
    let originX: CGFloat = small ? 186 : 167, originY: CGFloat = small ? 206 : 206
    let lit = small ? (1, 0) : (2, 1)
    for (column, offset) in offsets.enumerated() {
        for row in 0..<rows[column] {
            let rect = CGRect(x: originX + CGFloat(column) * (size + gap), y: originY + offset + CGFloat(row) * (size + gap), width: size, height: size)
            let isLit = (column, row) == lit
            let drop: CGFloat = small ? 0 : 12
            if drop > 0 {
                c.addPath(CGPath(roundedRect: rect.offsetBy(dx: 0, dy: drop), cornerWidth: radius, cornerHeight: radius, transform: nil))
                c.setFillColor(isLit ? color(0xB8472A) : color(0x9FAAAF)); c.fillPath()
            }
            c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.setFillColor(isLit ? color(0xFF7A50) : color(0xEEF1EF)); c.fillPath()
        }
    }

    // Thumb stick, pushed up and to the right.
    let center = CGPoint(x: small ? 722 : 740, y: small ? 722 : 730), outer: CGFloat = small ? 144 : 130
    func disc(_ r: CGFloat, _ fill: CGColor, _ dx: CGFloat = 0, _ dy: CGFloat = 0) {
        c.addEllipse(in: CGRect(x: center.x - r + dx, y: center.y - r + dy, width: 2 * r, height: 2 * r)); c.setFillColor(fill); c.fillPath()
    }
    disc(outer, color(0x0E1519))
    if !small { disc(86, color(0x7E8B92), 20, -8) }
    disc(small ? 90 : 86, color(0xC9D1D3), 20, small ? -20 : -22)
    if !small { disc(58, color(0xB4BEC1), 20, -22) }
}

func png(_ pixels: Int) -> Data {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    draw(c, pixels: pixels)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: set) }
for points in [16, 32, 128, 256, 512] {
    try png(points).write(to: set.appending(path: "icon_\(points)x\(points).png"))
    try png(points * 2).write(to: set.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", here.appending(path: "AppIcon.icns").path])
tool.waitUntilExit()
guard tool.terminationStatus == 0 else { fatalError("iconutil failed") }
if CommandLine.arguments.count > 1 {
    for p in [1024, 128, 64, 32, 16] { try png(p).write(to: URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "icon\(p).png")) }
}
