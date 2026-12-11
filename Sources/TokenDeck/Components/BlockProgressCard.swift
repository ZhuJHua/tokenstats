import SwiftUI
import TokenDeckCore

struct BlockProgressCard: View {
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 56
    let b: BlockSummary, costs: Bool
    private var projection: Double? {
        guard let projected = b.projectedTokens, let limit = b.limit, limit > 0 else { return nil }
        return Double(projected) / Double(limit)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("Current 5h window")
            Text(percent(b.currentPercentOfLimit)).font(.system(size: heroSize, weight: .medium, design: .monospaced)).tracking(-2)
                .foregroundStyle(b.severity == .exceeds ? TDColor.statusExceeds : TDColor.ink)
            Text(
                locale.format("%@ / %@ tokens", TDFormat.tokens(b.totalTokens), b.limit.map(TDFormat.tokens) ?? "—")
                    + (costs ? " · " + locale.money(b.cost) : ""))
            GeometryReader { g in
                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: TDColor.data).overlay(
                    alignment: .leading
                ) {
                    if let projection {
                        Rectangle().fill(TDColor.data).frame(width: 1, height: 10).offset(
                            x: max(0, g.size.width - 1) * min(1, max(0, projection)))
                    }
                }
            }.frame(height: 2).padding(.vertical, 8)
            HStack {
                if let projection {
                    Text(locale.format("Projected %@", percent(projection * 100)))
                } else if let projected = b.projectedTokens {
                    Text(locale.format("Projected %@ tokens", TDFormat.tokens(projected)))
                } else {
                    Text(locale.format("Projected %@", "—"))
                }
                Spacer()
                Text(locale.format("%@ left", TDFormat.duration(minutes: b.remainingMinutes, locale: locale)))
            }
            if costs, let rate = b.costPerHour {
                Text(locale.text("Burn rate") + "  " + locale.format("%@/hr", locale.money(rate)))
            } else if let rate = b.tokensPerMinute {
                Text(
                    locale.text("Token burn rate") + "  " + locale.format("%@ tok/min", TDFormat.tokens(Int(rate))))
            }
        }.font(.caption.monospacedDigit()).foregroundStyle(TDColor.sub).dashboardCard(24)
    }
}
