import SwiftUI

/// Stroked paths in the prototype's 24-point coordinate space.
enum ToolIcon: Shape {
    case calendar, refresh, down, close, search, open, check, chevronLeft, chevronRight, copy

    func path(in rect: CGRect) -> Path {
        var p = Path()
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        switch self {
        case .calendar:
            p.addRoundedRect(
                in: CGRect(x: 3, y: 5, width: 18, height: 16), cornerSize: CGSize(width: 2, height: 2))
            move(3, 10)
            line(21, 10)
            move(8, 3)
            line(8, 7)
            move(16, 3)
            line(16, 7)
            for (x, y) in [(8, 14), (12, 14), (16, 14), (8, 17), (12, 17)] {
                move(CGFloat(x), CGFloat(y))
                line(CGFloat(x + 1), CGFloat(y))
            }
        case .refresh:
            // M20 10 a8 8 0 1 0 -.7 6
            let center = CGPoint(x: 12.29, y: 12.14)
            p.addArc(
                center: center, radius: 8, startAngle: .degrees(-15.52), endAngle: .degrees(28.84), clockwise: true
            )
            move(20, 4)
            line(20, 10)
            line(14, 10)
        case .down:
            move(6, 9)
            line(12, 15)
            line(18, 9)
        case .close:
            move(6, 6)
            line(18, 18)
            move(6, 18)
            line(18, 6)
        case .check:
            move(4, 12)
            line(9, 17)
            line(20, 6)
        case .search:
            p.addEllipse(in: CGRect(x: 3, y: 3, width: 14, height: 14))
            move(15, 15)
            line(21, 21)
        case .open:
            p.addRoundedRect(
                in: CGRect(x: 3, y: 5, width: 18, height: 14), cornerSize: CGSize(width: 2, height: 2))
            move(3, 9)
            line(21, 9)
            move(9, 9)
            line(9, 19)
        case .chevronLeft:
            move(15, 6)
            line(9, 12)
            line(15, 18)
        case .chevronRight:
            move(9, 6)
            line(15, 12)
            line(9, 18)
        case .copy:
            p.addRoundedRect(
                in: CGRect(x: 9, y: 9, width: 11, height: 11), cornerSize: CGSize(width: 2, height: 2))
            move(6.5, 15)
            line(6, 15)
            p.addQuadCurve(to: CGPoint(x: 4, y: 13), control: CGPoint(x: 4, y: 15))
            line(4, 6)
            p.addQuadCurve(to: CGPoint(x: 6, y: 4), control: CGPoint(x: 4, y: 4))
            line(13, 4)
            p.addQuadCurve(to: CGPoint(x: 15, y: 6), control: CGPoint(x: 15, y: 4))
            line(15, 6.5)
        }
        return p.strokedPath(.init(lineWidth: 1.55, lineCap: .round, lineJoin: .round))
            .applying(.init(scaleX: rect.width / 24, y: rect.height / 24))
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}
