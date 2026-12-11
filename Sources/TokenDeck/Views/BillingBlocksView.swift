import SwiftUI
import TokenDeckCore

struct BillingBlocksView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let b = s.activeBlock {
                BlockProgressCard(b: b, costs: s.costVisible)
            } else {
                EmptyState("No active 5-hour block.").dashboardCard()
            }
            LazyVStack(alignment: .leading, spacing: 10) {
                Heading("Historical blocks & gaps", "Completed windows in the selected period")
                if s.historicalBlocks.isEmpty { EmptyState("No completed blocks in this period.") }
                ForEach(s.historicalBlocks, id: \.id) { b in
                    Divider()
                    if b.isGap {
                        Text(
                            locale.format(
                                "Gap · %@ inactive", TDFormat.duration(minutes: b.durationMinutes, locale: locale))
                        ).font(.caption.monospacedDigit())
                            .padding(6).background(
                                TDColor.windowBackground, in: RoundedRectangle(cornerRadius: 4))
                    } else {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(TDFormat.fullDate(b.start, locale: locale)) · \(b.window(locale: locale))")
                                    .font(.body.monospacedDigit())
                                Text(b.models.joined(separator: " · ")).font(.caption).foregroundStyle(
                                    .secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .leading) {
                                Text(
                                    locale.format(
                                        "%@ tokens · %d entries", TDFormat.tokens(b.totalTokens), b.entries)
                                ).font(.caption.monospacedDigit())
                                Rail(
                                    fraction: (b.currentPercentOfLimit ?? 0) / 100,
                                    color: TDColor.tokenCacheRead)
                            }.frame(maxWidth: .infinity)
                            if s.costVisible { Text(locale.money(b.cost)).font(.body.monospacedDigit()) }
                        }
                    }
                }
            }.dashboardCard()
        }
    }
}
