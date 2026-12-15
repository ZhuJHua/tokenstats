import AppKit
import SwiftUI
import TokenDeckCore

enum TDColor {
    private static func pair(_ dark: Int, _ light: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let night = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let n = night ? dark : light
                return NSColor(
                    srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
            })
    }
    static let canvas = pair(0x101523, 0xF1F4FA)
    static let paper = pair(0x1B2234, 0xFFFFFF)
    static let line = pair(0x354057, 0xDBE2EE)
    static let track = pair(0x2C354B, 0xEAF0F8)
    static let sub = pair(0xBBC6DE, 0x52607B)
    static let action = Color(red: 0.34, green: 0.28, blue: 0.80)
    static let iris = pair(0xA7A0FF, 0x5646CD)
    static let jade = pair(0x55DFBF, 0x007C68)
    static let ember = pair(0xFF998A, 0xB83D34)
    static let sky = pair(0x6DC5FF, 0x1972B4)
    static let rail = Color(red: 0.085, green: 0.108, blue: 0.207)
    static let spectrum = [iris, jade, sky, ember, Color.orange, .pink, sub]
    static func model(_ index: Int) -> Color { spectrum[index % spectrum.count] }
}
struct TokenDeckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (i, y) in [12, 3, 8].enumerated() {
            let x = 5 + i * 9
            path.move(to: CGPoint(x: x, y: 26))
            path.addLine(to: CGPoint(x: x + 4, y: y))
        }
        return path.strokedPath(.init(lineWidth: 5.8, lineCap: .round))
            .applying(.init(scaleX: rect.width / 32, y: rect.height / 32))
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }
    @MainActor static let template: NSImage = {
        let path = TokenDeckMark().path(in: CGRect(x: 0, y: 0, width: 18, height: 18)).cgPath
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(path)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
