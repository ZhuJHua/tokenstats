import AppKit
import SwiftUI
import TokenDeckCore

enum TDColor {
    private static func pair(_ light: Int, _ dark: Int, _ dayAlpha: CGFloat = 1, _ nightAlpha: CGFloat = 1)
        -> Color
    {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let night = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let n = night ? dark : light
                return NSColor(
                    srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: night ? nightAlpha : dayAlpha)
            })
    }
    static let canvas = pair(0xF7F7F9, 0x111215)
    static let sidebar = pair(0xF1F2F6, 0x16171C, 0.78, 0.80)
    static let surface = pair(0xFFFFFF, 0x181A20)
    static let ink = pair(0x111318, 0xF3F4F6)
    static let secondary = pair(0x646A78, 0x949AA8)
    static let tertiary = pair(0x989EAA, 0x5E6472)
    static let accent = pair(0x3451D1, 0x6E8BFF)
    static let tint = pair(0x3451D1, 0x6E8BFF, 0.09, 0.14)
    static let bar = pair(0xD8DCE6, 0x2D313D)
    static let cache = pair(0xEBEEF5, 0x22252F)
    static let track = pair(0xF1F2F6, 0x22252F)
    static let slate = pair(0xAAB1C0, 0x555E73)
    static let grid = pair(0x0F172A, 0xFFFFFF, 0.06, 0.06)
    static let border = pair(0x0F172A, 0xFFFFFF, 0.06, 0.07)
    static let hover = pair(0x141E3C, 0xFFFFFF, 0.036, 0.045)
    static let glass = pair(0xFFFFFF, 0x1C1E25, 0.84, 0.87)
    static let buttonInk = pair(0xFFFFFF, 0x111215)
    static let warning = pair(0xB84A39, 0xE57368)
    static let shadow = pair(0x0F172A, 0x000000, 0.03, 2 / 15)
    static func agent(_ index: Int) -> Color { [accent, slate, bar, cache][min(index, 3)] }
    static func modelRamp(_ index: Int) -> Color {
        switch index {
        case 0: accent
        case 1: pair(0x697BC9, 0x6380CA)
        case 2: pair(0x899AC5, 0x5C6F9F)
        case 3: slate
        case 4: pair(0xC1C7D3, 0x41485A)
        default: bar
        }
    }
}
struct TokenDeckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: 1, y: 6.5), CGPoint(x: 12, y: 1), CGPoint(x: 23, y: 6.5), CGPoint(x: 12, y: 12)])
        path.closeSubpath()
        path.addLines([
            CGPoint(x: 1, y: 10), CGPoint(x: 12, y: 15.5), CGPoint(x: 23, y: 10), CGPoint(x: 23, y: 13.5),
            CGPoint(x: 12, y: 19), CGPoint(x: 1, y: 13.5),
        ])
        path.closeSubpath()
        path.addLines([
            CGPoint(x: 1, y: 16.5), CGPoint(x: 12, y: 22), CGPoint(x: 23, y: 16.5), CGPoint(x: 23, y: 19),
            CGPoint(x: 12, y: 24), CGPoint(x: 1, y: 19),
        ])
        path.closeSubpath()
        return
            path
            .applying(.init(scaleX: rect.width / 24, y: rect.height / 24))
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
