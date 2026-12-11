import AppKit
import SwiftUI
import TokenDeckCore

enum TDColor {
    private static func pair(_ dark: Int, _ light: Int, _ da: CGFloat = 1, _ la: CGFloat = 1) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let night = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let n = night ? dark : light
                return NSColor(
                    srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: night ? da : la)
            })
    }
    static let canvas = pair(0x0A0A0C, 0xFAFAFA)
    static let paper = pair(0x131316, 0xFFFFFF)
    static let line = pair(0xFFFFFF, 0xE4E4E7, 0.09)
    static let ink = pair(0xFAFAFA, 0x09090B)
    static let sub = pair(0xA1A1AA, 0x52525B)
    static let mute = pair(0x63636B, 0xA1A1AA)
    static let axis = pair(0xA1A1AA, 0x77777F)
    static let data = pair(0xF4F4F5, 0x18181B)
    static let mid = pair(0x74747C, 0xA4A4AB)
    static let cache = pair(0x3F3F46, 0xD4D4D8)
    static let track = pair(0x232327, 0xEFEFF1)
    static let active = pair(0x343439, 0xE3E3E6)
    static let sidebarSelected = pair(0xFFFFFF, 0x09090B, 0.16, 0.12)
    static let switchThumb = pair(0xD4D4D8, 0xFFFFFF)
    static let statusExceeds = pair(0xED8888, 0xA33434)
}
enum TDRadius { static let small: CGFloat = 6, card: CGFloat = 10, panel: CGFloat = 16, large: CGFloat = 22 }
enum TDSpacing {
    static let xs: CGFloat = 4, small: CGFloat = 8, gap: CGFloat = 12, card: CGFloat = 16
    static let inset: CGFloat = 20, section: CGFloat = 24, content: CGFloat = 32, large: CGFloat = 40
}
enum TDMotion {
    static func standard(_ reduced: Bool) -> Animation? { reduced ? nil : .easeOut(duration: 0.18) }
}
struct TokenDeckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var diamond = Path()
        var lines = Path()
        diamond.move(to: CGPoint(x: 3, y: 10))
        for p in [CGPoint(x: 16, y: 3), CGPoint(x: 29, y: 10), CGPoint(x: 16, y: 17)] {
            diamond.addLine(to: p)
        }
        diamond.closeSubpath()
        for y in [14, 20] {
            lines.move(to: CGPoint(x: 3, y: y))
            lines.addLine(to: CGPoint(x: 16, y: y + 7))
            lines.addLine(to: CGPoint(x: 29, y: y))
        }
        diamond.addPath(lines.strokedPath(.init(lineWidth: 3.3, lineCap: .round, lineJoin: .round)))
        return diamond.applying(.init(scaleX: rect.width / 32, y: rect.height / 32)).offsetBy(
            dx: rect.minX, dy: rect.minY)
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
