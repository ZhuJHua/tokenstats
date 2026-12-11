import AppKit
import CoreGraphics

// Render at the final pixel size to keep the smaller menu/Finder assets crisp.
func color(_ hex: Int) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func render(_ size: Int) throws -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard
        let c = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.coderInvalidValue) }
    c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    c.translateBy(x: 0, y: 1024)
    c.scaleBy(x: 1, y: -1)
    let tile = CGPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 184.6, cornerHeight: 184.6,
        transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: 10), blur: 18, color: CGColor(gray: 0, alpha: 0.30))
    c.addPath(tile)
    c.setFillColor(color(0x161618))
    c.fillPath()
    c.restoreGState()
    func gradient(_ top: Int, _ bottom: Int, _ a: CGPoint, _ b: CGPoint) {
        let fill = CGGradient(
            colorsSpace: space, colors: [color(top), color(bottom)] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(
            fill, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    c.addPath(tile)
    c.clip()
    gradient(0x1E1E22, 0x161618, CGPoint(x: 512, y: 100), CGPoint(x: 512, y: 924))
    c.translateBy(x: 192, y: 210)
    c.scaleBy(x: 20, y: 20)
    let mark = CGMutablePath()
    mark.move(to: CGPoint(x: 3, y: 10))
    mark.addLine(to: CGPoint(x: 16, y: 3))
    mark.addLine(to: CGPoint(x: 29, y: 10))
    mark.addLine(to: CGPoint(x: 16, y: 17))
    mark.closeSubpath()
    let strokes = CGMutablePath()
    for y in [14, 20] {
        strokes.move(to: CGPoint(x: 3, y: y))
        strokes.addLine(to: CGPoint(x: 16, y: y + 7))
        strokes.addLine(to: CGPoint(x: 29, y: y))
    }
    mark.addPath(strokes.copy(strokingWithWidth: 3.3, lineCap: .round, lineJoin: .round, miterLimit: 1))
    c.addPath(mark)
    c.clip()
    gradient(0x7FE7BA, 0x34D399, CGPoint(x: 16, y: 3), CGPoint(x: 16, y: 27))
    guard let image = c.makeImage(),
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    return png
}
let args = CommandLine.arguments
if args.count == 4, args[1] == "--pack-iconset" {
    // Some managed environments prevent iconutil from starting its compression helper.
    // ICNS supports lossless PNG elements directly, including separate Retina slots.
    func chunk(_ type: String, _ payload: Data) -> Data {
        var length = UInt32(payload.count + 8).bigEndian
        return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + payload
    }
    let entries = [
        ("icp4", 16, 1), ("ic11", 16, 2), ("icp5", 32, 1), ("ic12", 32, 2),
        ("ic07", 128, 1), ("ic13", 128, 2), ("ic08", 256, 1), ("ic14", 256, 2),
        ("ic09", 512, 1), ("ic10", 512, 2),
    ]
    let directory = URL(fileURLWithPath: args[2])
    var contents = Data()
    for (type, size, scale) in entries {
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        contents += chunk(type, try Data(contentsOf: directory.appendingPathComponent(filename)))
    }
    try chunk("icns", contents).write(to: URL(fileURLWithPath: args[3]))
} else if args.count == 3, let size = Int(args[2]), (1...4096).contains(size) {
    try render(size).write(to: URL(fileURLWithPath: args[1]))
} else if args.count == 2 {
    let dir = URL(fileURLWithPath: args[1])
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
            try render(size * scale).write(to: dir.appendingPathComponent(name))
        }
    }
} else {
    fatalError("Usage: swift scripts/render_icon.swift AppIcon.iconset | output.png size")
}
