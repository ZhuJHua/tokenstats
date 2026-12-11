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
    static let windowBackground = pair(0x161618, 0xF5F5F7),
        sidebarBackground = pair(0x1C1C20, 0xECECF0, 0.80, 0.82)
    static let toolbarBackground = pair(0x18181B, 0xF8F8FA), cardSurface = pair(0x1E1E22, 0xFFFFFF)
    static let controlSurface = pair(0x27272C, 0xEFEFF3), activeSurface = pair(0x2E3035, 0xDDDFE3)
    static let popoverSurface = pair(0x1E1F23, 0xF8F8FA, 0.96, 0.98),
        activeBlockInset = pair(0x171C1B, 0xEEF3F2)
    static let hairlineBorder = pair(0xFFFFFF, 0, 0.08, 0.08), elevatedBorder = pair(0xFFFFFF, 0, 0.11, 0.11)
    static let innerHighlight = pair(0xFFFFFF, 0xFFFFFF, 0.04, 0.50),
        shadowPrimary = pair(0, 0x293443, 0.33, 0.11)
    static let primaryText = pair(0xF5F5F7, 0x1D1D1F), secondaryText = pair(0x98989F, 0x6E6E73),
        tertiaryText = pair(0x636369, 0x8E8E93)
    static let brandAccent = pair(0x7FE7BA, 0x12724E), accentSoftFill = pair(0x34D399, 0x10B981, 0.1, 0.1)
    static let tokenInput = pair(0x3B82F6, 0x007AFF), tokenOutput = pair(0xE87954, 0xD95D39),
        tokenCacheRead = pair(0x34D399, 0x10B981)
    static let tokenCacheWrite = pair(0xF59E0B, 0xD97706), modelCodex = pair(0xA58AF2, 0x7C5CE6),
        statusExceeds = pair(0xEF4444, 0xDC2626)
    static let warningSoftFill = pair(0xF59E0B, 0xD97706, 0.1, 0.12),
        dangerSoftFill = pair(0xEF4444, 0xDC2626, 0.1, 0.1)
    static let palette = [
        tokenInput, tokenCacheRead, modelCodex, tokenCacheWrite, tokenOutput, pair(0x06B6D4, 0x06B6D4),
    ]
    static func series(_ name: String) -> Color {
        let id = name.lowercased()
        if id.contains("opus") || id == "claude" { return tokenInput }
        if id.contains("sonnet") || id == "codex" { return tokenCacheRead }
        if id.contains("gpt") || id.contains("codex") { return modelCodex }
        if id.contains("haiku") { return tokenCacheWrite }
        return palette[id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 } % palette.count]
    }
}
enum TDTypography {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced).monospacedDigit()
    }
    static let title = Font.system(size: 26, weight: .semibold),
        card = Font.system(size: 15, weight: .semibold)
}
enum TDRadius { static let card: CGFloat = 10, control: CGFloat = 5, row: CGFloat = 6, tooltip: CGFloat = 7 }
enum TDSpacing { static let content: CGFloat = 18, card: CGFloat = 15, gap: CGFloat = 12 }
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
