import SwiftUI

/// A single baseline of columns sized like the prototype's fixed and fractional grid tracks.
struct EditorialRow: Layout {
    enum Column {
        case fixed(CGFloat)
        case flexible(CGFloat)
    }
    let columns: [Column]
    var spacing: CGFloat = 12
    var centerVertically = true

    private func widths(for width: CGFloat) -> [CGFloat] {
        var remaining = width - spacing * CGFloat(max(0, columns.count - 1))
        var weight: CGFloat = 0
        for column in columns {
            switch column {
            case .fixed(let points): remaining -= points
            case .flexible(let fraction): weight += fraction
            }
        }
        return columns.map { column in
            switch column {
            case .fixed(let points): points
            case .flexible(let fraction): max(0, remaining) * fraction / max(1, weight)
            }
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat
        if let proposed = proposal.width, proposed.isFinite {
            width = proposed
        } else {
            width = subviews.reduce(CGFloat.zero) { $0 + $1.sizeThatFits(.unspecified).width }
                + spacing * CGFloat(max(0, subviews.count - 1))
        }
        let height =
            zip(subviews, widths(for: width)).map { view, width in
                view.sizeThatFits(.init(width: width, height: nil)).height
            }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, width) in zip(subviews, widths(for: bounds.width)) {
            view.place(
                at: CGPoint(x: x, y: centerVertically ? bounds.midY : bounds.minY),
                anchor: centerVertically ? .leading : .topLeading,
                proposal: .init(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}
