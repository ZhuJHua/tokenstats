import SwiftUI

struct NavigationIcon: Shape {
    let page: SectionPage
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        switch page {
        case .overview:
            for (x, y, h) in [(3, 4, 7), (14, 4, 5), (3, 15, 6), (14, 13, 8)] {
                p.addRect(CGRect(x: x, y: y, width: 7, height: h))
            }
        case .trends:
            move(3, 4)
            line(3, 20)
            line(21, 20)
            move(6, 15)
            line(11, 9)
            line(15, 12)
            line(21, 4)
        case .models:
            move(12, 3)
            line(2, 8)
            line(12, 13)
            line(22, 8)
            p.closeSubpath()
            move(2, 12)
            line(12, 17)
            line(22, 12)
            move(2, 16)
            line(12, 21)
            line(22, 16)
        case .sessions:
            move(4, 4)
            line(20, 4)
            p.addQuadCurve(to: CGPoint(x: 22, y: 6), control: CGPoint(x: 22, y: 4))
            line(22, 16)
            p.addQuadCurve(to: CGPoint(x: 20, y: 18), control: CGPoint(x: 22, y: 18))
            line(9, 18)
            line(4, 21)
            line(4, 18)
            p.addQuadCurve(to: CGPoint(x: 2, y: 16), control: CGPoint(x: 2, y: 18))
            line(2, 6)
            p.addQuadCurve(to: CGPoint(x: 4, y: 4), control: CGPoint(x: 2, y: 4))
            move(7, 9)
            line(17, 9)
            move(7, 13)
            line(13, 13)
        case .settings:
            move(10, 2)
            line(14, 2)
            line(14.6, 4.5)
            line(16.6, 5.4)
            line(19, 4.2)
            line(21.8, 7.2)
            line(20.4, 9.4)
            line(21.2, 11.4)
            line(21.3, 11.5)
            line(23, 12)
            line(23, 14)
            line(20.6, 14.7)
            line(19.7, 16.7)
            line(20.8, 18.7)
            line(17.9, 21.2)
            line(15.8, 19.9)
            line(14.1, 20.5)
            line(14, 22)
            line(10, 22)
            line(9.4, 20)
            line(7.4, 19.1)
            line(5.4, 20.3)
            line(2.6, 17.3)
            line(3.8, 15.2)
            line(3.1, 13.3)
            line(1, 13)
            line(1, 10)
            line(3.3, 9.4)
            line(4.3, 7.4)
            line(3, 5.7)
            line(6, 3.2)
            line(8.1, 4.7)
            line(9.6, 4.2)
            p.closeSubpath()
            p.addEllipse(in: CGRect(x: 8.4, y: 8.4, width: 7.2, height: 7.2))
        }
        return p.strokedPath(.init(lineWidth: 1.55, lineCap: .round, lineJoin: .round))
            .applying(.init(scaleX: rect.width / 24, y: rect.height / 24))
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}
