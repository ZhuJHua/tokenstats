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
    static let windowBackground = Color(nsColor: .windowBackgroundColor)
    static let cardSurface = Color(nsColor: .controlBackgroundColor)
    static let popoverSurface = Color(nsColor: .windowBackgroundColor)
    static let controlSurface = Color(nsColor: .quaternarySystemFill)
    static let activeBlockInset = controlSurface
    static let hairlineBorder = Color(nsColor: .separatorColor).opacity(0.6)
    static let elevatedBorder = hairlineBorder
    static let primaryText = Color.primary, secondaryText = Color.secondary
    static let tertiaryText = Color(nsColor: .tertiaryLabelColor)
    static let brandAccent = pair(0x7FE7BA, 0x12724E), accentSoftFill = pair(0x34D399, 0x10B981, 0.1, 0.1)
    static let tokenInput = pair(0x3B82F6, 0x007AFF), tokenOutput = pair(0xE87954, 0xD95D39),
        tokenCacheRead = pair(0x34D399, 0x10B981)
    static let tokenCacheWrite = pair(0xF59E0B, 0xD97706), modelCodex = pair(0xA58AF2, 0x7C5CE6),
        statusExceeds = pair(0xEF4444, 0xDC2626)
    static let warningSoftFill = pair(0xF59E0B, 0xD97706, 0.1, 0.12),
        dangerSoftFill = pair(0xEF4444, 0xDC2626, 0.1, 0.1)
    static let modelPalette: [Color] = [
        .blue, .green, .orange, .purple, .pink, .teal, pair(0xFACC15, 0xAC7900), .indigo,
    ]
    static func modelColor(for model: ModelSummary) -> Color {
        model.name == "Other" ? tertiaryText : modelPalette[model.colorIndex % modelPalette.count]
    }
    static func agentColor(_ id: String) -> Color {
        switch id.lowercased() {
        case "claude": .orange
        case "codex": .green
        case "antigravity": .purple
        case "gemini": .blue
        case "opencode": .pink
        case "copilot": .teal
        default: .indigo
        }
    }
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
