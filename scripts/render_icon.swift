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
    c.setShadow(
        offset: CGSize(width: 0, height: -CGFloat(size) * 0.01), blur: CGFloat(size) * 0.018,
        color: CGColor(gray: 0, alpha: 0.17))
    c.addPath(tile)
    c.setFillColor(color(0xFFFFFF))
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
    gradient(0xFFFFFF, 0xF1F3F9, CGPoint(x: 512, y: 100), CGPoint(x: 512, y: 924))
    c.addPath(tile)
    c.setLineWidth(5)
    c.setStrokeColor(CGColor(gray: 0.25, alpha: 0.12))
    c.strokePath()
    c.translateBy(x: 212, y: 199.5)
    c.scaleBy(x: 25, y: 25)
    let path = CGMutablePath()
    path.addLines(between: [
        CGPoint(x: 1, y: 6.5), CGPoint(x: 12, y: 1), CGPoint(x: 23, y: 6.5), CGPoint(x: 12, y: 12),
    ])
    path.closeSubpath()
    path.addLines(between: [
        CGPoint(x: 1, y: 10), CGPoint(x: 12, y: 15.5), CGPoint(x: 23, y: 10), CGPoint(x: 23, y: 13.5),
        CGPoint(x: 12, y: 19), CGPoint(x: 1, y: 13.5),
    ])
    path.closeSubpath()
    path.addLines(between: [
        CGPoint(x: 1, y: 16.5), CGPoint(x: 12, y: 22), CGPoint(x: 23, y: 16.5), CGPoint(x: 23, y: 19),
        CGPoint(x: 12, y: 24), CGPoint(x: 1, y: 19),
    ])
    path.closeSubpath()
    c.addPath(path)
    c.setFillColor(color(0x3451D1))
    c.fillPath()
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
