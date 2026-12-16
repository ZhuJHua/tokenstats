import AppKit
import SwiftUI
import TokenStatsCore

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
struct TokenStatsMark: Shape {
    func path(in rect: CGRect) -> Path {
        // Cubic centerline of the 18 pt template, with PH slope parameters 0.11 and 0.205.
        var curve = Path()
        curve.move(to: CGPoint(x: 2.475, y: 6.218569608237196))
        curve.addCurve(
            to: CGPoint(x: 15.525, y: 2),
            control1: CGPoint(x: 6.885079276166694, y: 5.236468747060282),
            control2: CGPoint(x: 11.248508761427484, y: 3.830278877647884))
        var path = curve.strokedPath(StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        let radius = CGSize(width: 1, height: 1)
        path.addRoundedRect(in: CGRect(x: 2, y: 12, width: 3, height: 4), cornerSize: radius)
        path.addRoundedRect(in: CGRect(x: 7.5, y: 9, width: 3, height: 7), cornerSize: radius)
        path.addRoundedRect(in: CGRect(x: 13, y: 6.5, width: 3, height: 9.5), cornerSize: radius)
        return path.applying(.init(scaleX: rect.width / 18, y: rect.height / 18))
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }

    @MainActor static let template: NSImage = {
        let path = TokenStatsMark().path(in: CGRect(x: 0, y: 0, width: 18, height: 18)).cgPath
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
